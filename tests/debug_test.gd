extends TestCase
## Checks the debug tools: teleporting, stored moments, flying, the cheats, stopping the
## game and its speed, and that none of it gets into your saved games. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/debug_test.tscn

const REEF := "res://levels/reef.tscn"
const ARENA := "res://levels/combat_room.tscn"


func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	await get_tree().process_frame
	await _places()
	await _cheats()
	await _flying()
	await _time()
	await _moments()
	await _saves()
	await _everywhere()
	await _turned_off()
	finish()


func _places() -> void:
	get_tree().change_scene_to_file(REEF)
	await get_tree().scene_changed
	await frames(20)
	var about := DebugPlaces.look_into(REEF)
	check("it knows the gates and save holes of a room", about["title"] == _level().title and about["spots"].has("GateToHoops") and about["spots"]["SaveReef"] == "Save hole: Reef")
	press_key(KEY_F2)
	await frames(2)
	check("F2 opens the menu right there, and the game waits", _menu().visible and get_tree().paused and _menu()._tabs.get_tab_title(_menu()._tabs.current_tab) == "Teleport")
	press_key(KEY_ESCAPE)
	await frames(2)
	check("Escape goes back to the game", not _menu().visible and not get_tree().paused and not (Game.get_node("PauseMenu") as PauseMenu).visible)
	press_key(KEY_F2)
	await frames(2)
	var buttons := _menu()._tabs.get_current_tab_control().find_children("*", "Button", true, false)
	var all := 0
	for room in DebugPlaces.rooms():
		all += (DebugPlaces.look_into(room)["spots"] as Dictionary).size()
	check("a button for each of the %d places" % all, buttons.size() == all and all > 20)
	(buttons.filter(func(b: Button) -> bool: return b.text == "Pia's court")[0] as Button).pressed.emit()
	await frames(80)
	check("teleporting works, and closes the menu", _level() is HoopRoom and not _menu().visible and not get_tree().paused
		and _player().global_position.distance_to(_level().get_node("GateToCourt").global_position) < 60.0)


func _cheats() -> void:
	Game.travel(ARENA, "GateToReef", _player())
	await frames(80)
	var before := Debug.opponents().size()
	check("there's somebody here (%d)" % before, before > 0)
	Debug.info = true
	await frames(3)
	check("the numbers are there", _info().visible and "at %d, " % _player().global_position.x in _info()._lines.text)
	Debug.info = false
	await frames(3)
	check("...and gone", not _info().visible)

	Debug.enemies_frozen = true
	await frames(2)
	var at := Debug.opponents().map(func(e: Node2D) -> Vector2: return e.global_position)
	await frames(60)
	check("frozen, nobody moves", at == Debug.opponents().map(func(e: Node2D) -> Vector2: return e.global_position))
	Debug.enemies_frozen = false
	await frames(60)
	check("...and then they do again", at != Debug.opponents().map(func(e: Node2D) -> Vector2: return e.global_position))

	Debug.endless_ink = true
	_player().ink = 20.0
	_player().add_ink(-15.0)
	check("endless ink", _player().ink == _player().max_ink)
	Debug.endless_ink = false
	_player().add_ink(-15.0)
	check("...and not", _player().ink == _player().max_ink - 15.0)
	check("one hit is one hit, unless you're strong", Debug.hit(4) == 4)
	Debug.strong = true
	check("...then it's plenty", Debug.hit(4) >= 100)
	Debug.strong = false

	Game.set_unlocked(Abilities.DOUBLE_JUMP, false)
	Debug.endless_jumps = true
	var floor_y := _player().global_position.y
	for i in 5:
		await hold("jump", 20)
		await frames(3)
	check("endless jumps (%.0f px up)" % (floor_y - _player().global_position.y), floor_y - _player().global_position.y > _player().jump_height * 1.5)
	Debug.endless_jumps = false
	await frames(120)

	_player().health = 1
	Debug.heal()
	check("heal", _player().health == _player().max_health and _player().ink == _player().max_ink)
	Game.pearls = 0
	Debug.pay()
	check("pearls and scrap", Game.pearls == 50 and Game.material(Materials.INFO.keys()[0]) >= 3)
	Debug.kill_all()
	await frames(5)
	check("kill all (%d left)" % Debug.opponents().size(), Debug.opponents().size() < before)
	Debug.hud_hidden = true
	await frames(3)
	check("the HUD can go away", not _level().hud.visible)
	Debug.hud_hidden = false
	await frames(3)
	check("...and come back", _level().hud.visible)
	var zoom := _player().camera.zoom
	press_key(KEY_PAGEUP)
	check("closer", _player().camera.zoom.x > zoom.x)
	press_key(KEY_PAGEDOWN)
	press_key(KEY_PAGEDOWN)
	check("further away", _player().camera.zoom.x < zoom.x)
	press_key(KEY_HOME)
	check("back to normal", _player().camera.zoom == zoom)
	Debug.scope = 10.0
	await frames(3)
	check("ten times as far", is_equal_approx(_player().camera.zoom.x * 10.0, zoom.x))
	Game.restart()
	await frames(60)
	check("...also in the next room", _player().camera.zoom.x < zoom.x * 0.11)
	Debug.scope = 1.0
	await frames(3)
	check("...until it's back to normal", _player().camera.zoom == zoom and not _player().camera.has_meta(&"zoom_was"))


func _flying() -> void:
	_player().global_position = _level().get_node("GateToReef").global_position + Vector2(0, -20.5)
	_player()._invuln_t = 0.0
	await frames(20)
	var from := _player().global_position
	press_key(KEY_F3)
	Input.action_press("move_down")
	await frames(20)
	Input.action_release("move_down")
	check("flying goes through the floor", Debug.flying and _player().global_position.y > from.y + 60.0 and not _player()._free_at(_player().global_position))
	var hearts := _player().health
	_player().take_damage(1, _player().global_position)
	_player().hit_hazard()
	check("nothing can touch you", _player().health == hearts and _player().state == Player.State.NORMAL)
	await frames(30)
	press_key(KEY_F3)
	await frames(5)
	check("stop inside a wall, and you're back where there was room", not Debug.flying and _player()._free_at(_player().global_position))
	_player().take_damage(1, _player().global_position)
	check("...and can be hurt again", _player().health == hearts - 1)
	await frames(60)

	var hole := _level().get_node("GateToReef") as Spot
	_player().global_position = hole.global_position + Vector2(0, -20.5)
	await frames(10)
	Debug.flying = true
	await tap("move_up")
	await frames(40)
	check("flying past a gate doesn't go through it", _level().scene_file_path == ARENA)
	Debug.flying = false
	await frames(60)


func _time() -> void:
	press_key(KEY_F11)
	var at := _player().global_position
	_player().velocity = Vector2(0, -300)
	await frames(20)
	check("F11 stops everything", get_tree().paused and Debug.is_stopped() and _player().global_position == at)
	press_key(KEY_F12)
	await frames(4)
	var one := at.distance_to(_player().global_position)
	check("F12 goes on by one frame (%.1f px)" % one, get_tree().paused and one > 1.0 and one < 8.0)
	press_key(KEY_ESCAPE)
	await frames(2)
	check("no pause menu on top", not (Game.get_node("PauseMenu") as PauseMenu).visible and get_tree().paused)
	press_key(KEY_F11)
	check("F11 again and it runs", not get_tree().paused and not Debug.is_stopped())
	press_key(KEY_COMMA)
	press_key(KEY_COMMA)
	check("slower", Game.speed == 0.5 and Engine.time_scale == 0.5)
	Game.hit_stop(0.05)
	check("a hit freeze still freezes", Engine.time_scale < 0.1)
	await until(func() -> bool: return Engine.time_scale > 0.1, 60)
	check("...and goes back to that speed", Engine.time_scale == 0.5)
	for i in 20:
		press_key(KEY_COMMA)
	check("never down to nothing", Game.speed == Debug.SPEEDS[0])
	Game.speed = 1.0
	check("normal again", Engine.time_scale == 1.0)
	press_key(KEY_F11)
	Debug.teleport(REEF, "GateToHoops")
	await frames(80)
	check("teleporting while it's stopped starts it again", _level().scene_file_path == REEF and not get_tree().paused and not Debug.is_stopped())


# ---------------------------------------------------------------- stored moments

func _moments() -> void:
	Game.pearls = 7
	Game.remember(&"a_test", {"deep": [1, 2]})
	Game.set_unlocked(Abilities.DASH, false)
	_player().health = 2
	_player().ink = 30.0
	_player().global_position += Vector2(90, 0)
	await frames(5)
	await until(func() -> bool: return _player().is_on_floor(), 300)
	await frames(20)
	var at := _player().global_position
	press_key(KEY_F9)
	(Game.recall(&"a_test", {}) as Dictionary)["deep"] = []
	Game.pearls = 99
	Game.set_unlocked(Abilities.DASH, true)
	Debug.teleport(ARENA, "GateToReef")
	await frames(80)
	press_key(KEY_F10)
	await frames(80)
	check("back in the room, at the very spot (%.0f px off)" % at.distance_to(_player().global_position), _level().scene_file_path == REEF and at.distance_to(_player().global_position) < 3.0)
	check("...with what you had", Game.pearls == 7 and not Game.has(Abilities.DASH) and _player().health == 2 and is_equal_approx(_player().ink, 30.0))
	check("...and what had happened", str(Game.recall(&"a_test", {})) == str({"deep": [1, 2]}))
	Game.pearls = 1
	press_key(KEY_F10)
	await frames(80)
	check("as often as you like", Game.pearls == 7)
	Debug.load_state(5)
	await frames(20)
	check("an empty one does nothing", not Game.is_travelling() and _level().scene_file_path == REEF)
	check("you can tell them apart", _level().title in DebugStates.text(1) and DebugStates.text(5) == "–")


## Stored moments and saved games stay out of each other's way.
func _saves() -> void:
	Game.new_game(1)
	await frames(80)
	Debug.teleport(REEF, "SaveReef")
	await frames(80)
	Game.save_at(_level().get_node("SaveReef"))
	var saved := SaveFile.read_slot(1)
	Debug.store(2)
	Game.pearls = 500
	Debug.load_state(2)
	await frames(80)
	check("loading changes nothing on disk", SaveFile.read_slot(1) == saved and Game.pearls == 0)
	check("a moment from this very game: it goes on being saved", Game.save_progress() == OK)
	saved = SaveFile.read_slot(1)
	Debug.load_state(1)
	await frames(80)
	check("one from somewhere else: nothing is saved", Game.pearls == 7 and Game.save_at(_level().get_node("SaveReef")) == ERR_LOCKED and SaveFile.read_slot(1) == saved)
	check("...and the pause menu says so", "Nothing is saved" in Game.last_saved_text())
	Game.continue_game(1)
	await frames(80)
	check("your saved game is as it was", Game.pearls == 0 and Game.save_progress() == OK)


## Every single place on the list. Nobody falls out of the world or starts out in a wall.
func _everywhere() -> void:
	Debug.invulnerable = true
	var wrong: Array[String] = []
	var tried := 0
	for room in DebugPlaces.rooms():
		for spot: String in DebugPlaces.look_into(room)["spots"]:
			Debug.teleport(room, spot)
			await until(func() -> bool: return not Game.is_travelling(), 200)
			await frames(12)
			tried += 1
			if _level().scene_file_path != room or _player().global_position.distance_to((_level().find_child(spot) as Node2D).global_position) > 90.0 \
					or (_player().hole() == null and not _player()._free_at(_player().global_position)):
				wrong.append("%s %s" % [room.get_file(), spot])
	Debug.invulnerable = false
	check("all %d places can be reached %s" % [tried, wrong], wrong.is_empty())


# ---------------------------------------------------------------- helpers

func _level() -> Level:
	return get_tree().current_scene as Level


func _player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


## `enabled` under [debug] in settings.cfg.
func _turned_off() -> void:
	Settings.for_tests = false
	Settings.change("debug", "enabled", false)
	Settings.load_settings()
	var off := (Debug.get_script() as GDScript).new() as CanvasLayer
	add_child(off)
	check("one line in settings.cfg and there's no debug menu, no panel, nothing", off.get("menu") == null and not off.visible and off.get_child_count() == 0
		and not off.is_processing_unhandled_input() and not off.is_physics_processing())
	press_key(KEY_F2)
	await frames(2)
	check("...its keys do nothing", not Debug.menu.visible and Settings.DEBUG_ACTIONS.all(func(a: StringName) -> bool: return InputMap.action_get_events(a).is_empty()))
	check("...and are free for something else", Settings.bind("keyboard", "dash", 0, "F2") == "")
	off.queue_free()
	Settings.reset([["debug", "enabled"], ["keyboard", "dash"]])
	check("it's on unless you turn it off", Settings.is_debug_on())
	Settings.for_tests = true
	Settings.load_settings()


func _menu() -> DebugMenu:
	return Debug.menu


func _info() -> DebugInfo:
	return Debug.find_children("*", "DebugInfo", false, false)[0] as DebugInfo
