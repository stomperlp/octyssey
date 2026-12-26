extends TestCase
## Checks the achievements: that every goal can be reached, that they come by themselves
## when what they count changes, and what the HUD and the menu say. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/achievements_test.tscn

const REEF := "res://levels/reef.tscn"


func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	await get_tree().process_frame
	_goals()
	await _not_for_tests()
	await _by_themselves()
	await _the_list()
	await _old_saves()
	finish()


func _goals() -> void:
	var before: Array[StringName] = []
	for what: StringName in Achievements.INFO:
		var info: Dictionary = Achievements.INFO[what]
		check_quietly("%s has a name and a text" % what, info.get("name", "") != "" and info.get("text", "") != "")
		check_quietly("%s has a goal" % what, Achievements.progress(what).y >= 1)
		check_quietly("what %s comes after is listed before it" % what, not info.has("after") or info["after"] in before)
		before.append(what)
	var notes := 0
	var walls := 0
	for room: String in WorldMap.ROOMS:
		var parts := (load("res://levels/" + room) as PackedScene).get_state()
		for i in parts.get_node_count():
			var scene := parts.get_node_instance(i)
			notes += int(scene != null and scene.resource_path == "res://world/lore_note.tscn")
			walls += int(scene != null and scene.resource_path == "res://world/breakable.tscn")
	check("the goal is as many notes as there are (%d)" % notes, Achievements.progress(Achievements.READER).y == notes)
	check("there are enough walls to break (%d)" % walls, Achievements.progress(Achievements.BREAKER).y <= walls)


func _not_for_tests() -> void:
	get_tree().change_scene_to_file(REEF)
	await get_tree().scene_changed
	await frames(20)
	Game.remember(&"hoops_won", true)
	await frames(3)
	check("a room run on its own gives none, though you own everything", Game.has(Tools.SLASH) and Achievements.count() == 0)


func _by_themselves() -> void:
	Game.new_game()
	await frames(80)
	check("a new game has none", Achievements.count() == 0)
	check("one that builds on another isn't listed yet", Achievements.SHARPER not in Achievements.listed())
	Game.unlock(Tools.SLASH)
	await frames(3)
	check("get what it's about, and it's yours", Achievements.has(Achievements.ARMED) and Achievements.count() == 1)
	check("...in a wordless room the HUD only says its name (%s)" % [_notices()], _notices() == ["Achievement: Something sharp"])
	check("...and the next one is listed", Achievements.SHARPER in Achievements.listed())
	Game.remember(&"hoops_won", true)
	await frames(2)
	Game.set_fate(Radula.RADULA, Radula.Fate.LET_GO)
	Game.unlock(Abilities.WALL_CLING)
	await frames(3)
	check("more of them wait for their turn", _notices().size() == 1 and Achievements.count() == 4)
	var together := await until(func() -> bool: return _notices().size() == 1 and _notices()[0].begins_with("3 achievements"))
	check("...and then come together (%s)" % [_notices()], together)
	check("...once", await until(func() -> bool: return _notices().is_empty()))
	Game.travel(REEF, "GateToCave", _player())
	await frames(80)
	for i in 5:
		check_quietly("%d walls aren't enough" % i, not Achievements.has(Achievements.BREAKER))
		Game.remember(StringName("broken somewhere.tscn Wall%d" % i), true)
		Game.remember(StringName("broken somewhere.tscn Wall%d" % i), true)
		await frames(2)
	check("five walls, and it counted them", Achievements.has(Achievements.BREAKER))
	check("elsewhere the HUD says what it was for (%s)" % [_notices()], "Break through walls." in _notices()[0])
	Game.saving_off = true
	Game.remember(Court.WINS, 1)
	await frames(3)
	check("in a moment of another saved game nothing counts", not Achievements.has(Achievements.COURT))
	Game.saving_off = false


func _the_list() -> void:
	var menu := Game.get_node("GameMenu") as GameMenu
	press_key(KEY_N)
	await frames(3)
	var page := menu.achievements
	check("N opens the list, and the game waits", menu.page_open() == page and get_tree().paused)
	check("everything that isn't kept back is on it", page.rows.size() == Achievements.listed().size() and page.rows[0].has_focus())
	check("one you have says so (%s)" % [_words(page, Achievements.ARMED)], "Yours" in _words(page, Achievements.ARMED))
	check("one you're working on says how far you are (%s)" % [_words(page, Achievements.EXPLORER)], "2 of 9" in _words(page, Achievements.EXPLORER))
	check("a hidden one gives nothing away (%s)" % [_words(page, Achievements.HUNDRED_HOOPS)], _words(page, Achievements.HUNDRED_HOOPS)[0] == "Hidden")
	var cut := []
	for label: Label in page.find_children("*", "Label", true, false):
		if label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x > AchievementsPage.ROW.x - 36.0:
			cut.append(label.text)
	check("no text is too long %s" % [cut], cut.is_empty())
	page.rows[-1].grab_focus()
	await frames(3)
	check("the last one can be scrolled to", page._scroll.get_global_rect().grow(1.0).encloses(page.rows[-1].get_global_rect()))
	press_key(KEY_N)
	await frames(3)
	check("N closes it again", menu.page_open() == null and not get_tree().paused)


## Whatever a saved game has done already counts, also for goals that came later.
func _old_saves() -> void:
	var had := Achievements.count()
	Game.new_game()
	await frames(80)
	check("a new game keeps them", Achievements.count() == had and had >= 5)
	check("...but starts counting anew", Achievements.progress(Achievements.BREAKER).x == 0)
	Achievements.forget()
	check("they're in their file", Achievements.count() == had)
	DirAccess.remove_absolute(Achievements.path)
	Achievements.forget()
	SaveFile.write({"format": 2, "owned": [&"tentacle", &"slash"], "arms": [], "fates": {&"kresnek": Eel.Fate.SPARED}, "facts": {&"pia_wins": 2},
		"level": REEF, "gate": "SaveStart", "room": "The reef"})
	Game.continue_game(SaveFile.slot)
	await frames(80)
	check("continue an old save, and what it has done counts", [Achievements.ARMED, Achievements.DEVOURER, Achievements.COURT].all(Achievements.has) and Achievements.count() == 3)
	check("...in one go (%s)" % [_notices()], _notices().size() == 1 and _notices()[0].begins_with("3 achievements"))


# ---------------------------------------------------------------- helpers

func check_quietly(what: String, ok: bool) -> void:
	if not ok:
		check(what, ok)


func _player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


func _notices() -> Array[String]:
	var out: Array[String] = []
	for panel in (get_tree().current_scene as Level).hud.find_children("Achievement*", "PanelContainer", true, false):
		out.append((panel.get_child(0) as Label).text)
	return out


func _words(page: AchievementsPage, what: StringName) -> Array:
	return page.rows[Achievements.listed().find(what)].find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
