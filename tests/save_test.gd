extends TestCase
## Checks the save holes, picking a game up again, and that a save survives being cut off
## or damaged. (tests/crash.sh does the same by really killing the game.) Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/save_test.tscn

const FIRST := "res://levels/mothers_cave.tscn"
const REEF := "res://levels/reef.tscn"
const ARENA := "res://levels/combat_room.tscn"


func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	await get_tree().process_frame
	await _save_holes()
	await _dying()
	await _picking_it_up()
	_cut_off()
	await _slots()
	await _hole_is_gone()
	await _nowhere_to_write()
	_old_name()
	await _materials()
	await _small_hole()
	await _nothing_leaks()
	finish()


func _save_holes() -> void:
	get_tree().change_scene_to_file(REEF)
	await get_tree().scene_changed
	await frames(10)
	await _rest("SaveStart")
	check("a room run on its own leaves your save alone", not SaveFile.is_taken(1))

	Game.new_game()
	await frames(60)
	check("a new game starts in the first room", _path() == FIRST and _player() != null and not get_tree().paused)
	check("...and says it isn't saved", Game.last_saved_text() == "Not saved yet.")
	Game.unlock_everything()
	Game.travel(REEF, "GateToArena", _player())
	await frames(60)
	Game.unlock(Abilities.PEARL)
	Game.set_unlocked(Abilities.DASH, false)
	Game.equip(0, Tools.SLASH)  # swaps with the shield
	Game.set_fate(Eel.KRESNEK, Eel.Fate.ROBBED)
	check("gaining something doesn't save by itself", not SaveFile.is_taken(1))
	_player().health = 2
	_player().ink = 5.0
	var spot := _spot("SaveStart")
	check("a save hole you haven't used is dim", not spot.is_yours())
	_player().global_position = spot.arrival_position(_player().body_size.y)
	await frames(10)
	check("standing at it shows the prompt (%s)" % spot._prompt.text, spot._prompt.visible)
	await tap("move_up")
	await frames(5)
	check("resting heals and fills up your ink", _player().health == _player().max_health and _player().ink == _player().max_ink)
	check("...saves", not SaveFile.read().is_empty() and spot.is_yours())
	check("...and says so", _note() == "Saved")
	var inside := _player().hole()
	check("you're in the hole, out of sight", inside == spot.get_node("Hole") and not _player().visual.visible and not spot._pearl.visible)
	await tap("jump")
	await frames(200)
	check("...for as long as you like", _player().hole() == inside)
	Input.action_press("move_right")
	await frames(3)
	check("...until you move", _player().hole() == null and _player().visual.visible and spot._pearl.visible)
	Input.action_release("move_right")
	await frames(60)
	_player()._invuln_t = 0.0
	_player().global_position = Vector2(500, 600)
	_player().take_damage(99, Vector2.ZERO)
	await frames(90)
	check("dying in this room brings you back to it", _player().global_position.distance_to(_spot("SaveStart").global_position) < 40.0)


## Wherever it happens, dying puts you back at the save hole you last rested at.
func _dying() -> void:
	Game.travel(ARENA, "GateToReef", _player())
	await frames(60)
	Game.unlock(Abilities.DASH)
	_player().ink = 3.0
	await _perish()
	check("dying in another room brings you back to it", _path() == REEF and _at("SaveStart"))
	check("...healed and with full ink", _player().health == _player().max_health and _player().ink > 90.0)
	check("...and you keep what you found", Game.has(Abilities.DASH))
	check("...but it isn't saved", &"dash" not in SaveFile.read()["owned"])
	Game.set_unlocked(Abilities.DASH, false)
	Game.travel(ARENA, "GateToReef", _player())
	await frames(60)
	Game.restart()
	await frames(20)
	check("restarting the room stays in it", _path() == ARENA)
	Game.travel(REEF, "GateToArena", _player())
	await frames(60)


func _perish() -> void:
	_player()._invuln_t = 0.0
	_player().take_damage(99, Vector2.ZERO)
	await frames(90)


func _at(spot: String) -> bool:
	return _player().global_position.distance_to(_spot(spot).global_position) < 40.0


func _picking_it_up() -> void:
	Game.unlock(Abilities.DASH)  # not saved
	Game.to_title()
	await frames(60)
	check("quitting goes to the title screen", _path() == Game.TITLE)
	Game.reset_unlocks()
	Game.forget_fates()
	check("it continues", Game.continue_game())
	await frames(60)
	check("...at the save hole", _path() == REEF and _player().global_position.distance_to(_spot("SaveStart").global_position) < 40.0)
	check("...with what you had when you saved", Game.has(Abilities.PEARL) and not Game.has(Abilities.DASH) and _player().max_health == 4)
	await _perish()
	check("...and dying brings you back there too", _path() == REEF and _at("SaveStart"))
	check("...in the same arms", Game.loadout[0] == Tools.SLASH and Game.loadout[1] == Tools.SHIELD)
	check("...and what you did stays done", Game.fate(Eel.KRESNEK) == Eel.Fate.ROBBED)

	Game.travel(ARENA, "GateToReef", _player())
	await frames(60)
	Game.to_title()
	await frames(60)
	Game.continue_game()
	await frames(60)
	check("going through a hole doesn't save: you're back at the save hole", _path() == REEF)
	Game.travel(ARENA, "GateToReef", _player())
	await frames(60)
	await _rest("SaveEel")
	var data := SaveFile.read()
	check("the other save hole works too (%s)" % data.get("room"), data["level"] == ARENA and data["gate"] == "SaveEel" and data["room"] == "The arena")

	Game.new_game()
	await frames(60)
	Game.travel(ARENA, "GateToReef", _player())
	await frames(60)
	await _perish()
	check("never rested: dying brings you back to the very start", _path() == FIRST and _player().hole() != null)
	check("a new game goes in the next arm and leaves the others alone", SaveFile.slot == 2 and SaveFile.read_slot(1)["level"] == ARENA and not Game.has(Abilities.PEARL))
	SaveFile.use(1)
	var gone := data.duplicate()
	gone["level"] = "res://levels/gone.tscn"
	SaveFile.write(gone)
	Game.to_title()
	await frames(60)
	Game.continue_game()
	await frames(60)
	check("saved in a room that's gone since: starts in the first one", _path() == FIRST and Game.has(Abilities.PEARL))


## Every way a file can be cut short or damaged.
func _cut_off() -> void:
	SaveFile.use(1)
	SaveFile.erase(1)
	SaveFile.write({"number": 1, "owned": [&"tentacle"]})
	SaveFile.write({"number": 2, "owned": [&"tentacle", &"dash"]})
	var whole := FileAccess.get_file_as_bytes(SaveFile.path)
	var wrong := 0
	for length in whole.size():
		_put(SaveFile.path, whole.slice(0, length))
		if SaveFile.read().get("number") not in ([1] if length < whole.size() - 1 else [1, 2]):
			wrong += 1
	check("cut off after any of its %d bytes, the save before it is used" % whole.size(), wrong == 0)
	seed(4)
	for i in 300:
		var bad := whole.duplicate()
		var at := randi() % bad.size()
		bad[at] = randi() % 256
		_put(SaveFile.path, bad)
		var data := SaveFile.read()
		if data.get("number") not in [1, 2] or (data["number"] == 2 and data["owned"] != [&"tentacle", &"dash"]):
			wrong += 1
	check("a wrong byte anywhere never gets through", wrong == 0)
	var lost := 0
	var time := 0.0
	for i in 500:
		time += 0.7 + 1.0 / 60.0
		SaveFile.write({"number": i, "facts": {&"since": time}})
		lost += int(SaveFile.read().get("number") != i)
	check("whatever the time is, what's written can be read again (%d of 500 lost)" % lost, lost == 0)
	SaveFile.write({"number": 1, "owned": [&"tentacle"]})
	SaveFile.write({"number": 2, "owned": [&"tentacle", &"dash"]})
	# Closed between putting the old one aside and the new one in place
	_put(SaveFile.path + ".new", whole)
	DirAccess.remove_absolute(SaveFile.path)
	check("closed right between the two, the new one is used", SaveFile.read().get("number") == 2)
	# Closed while writing the new one
	_put(SaveFile.path, whole)
	_put(SaveFile.path + ".new", whole.slice(0, 40))
	check("closed while writing, the one before counts", SaveFile.read().get("number") == 2)
	check("...and the next save works as always", SaveFile.write({"number": 3}) == OK and SaveFile.read().get("number") == 3)
	# A damaged save doesn't push out the good spare
	_put(SaveFile.path, "garbage".to_utf8_buffer())
	_put(SaveFile.path + ".old", whole)
	SaveFile.write({"number": 4})
	DirAccess.remove_absolute(SaveFile.path)
	check("a damaged save never replaces the good spare", SaveFile.read().get("number") == 2)
	for file in SaveFile._files(1):
		_put(file, "garbage".to_utf8_buffer())
	check("nothing left to use: it says so and doesn't continue", SaveFile.is_taken(1) and SaveFile.read().is_empty() and not Game.continue_game())
	SaveFile.erase(1)
	check("no save at all isn't a damaged one", not SaveFile.is_taken(1) and SaveFile.read().is_empty())


## Eight of them, and the one from before there were any.
func _slots() -> void:
	SaveFile.write({"owned": [&"tentacle", &"dash"], "level": ARENA, "gate": "SaveEel", "room": "The arena", "played": 60})
	DirAccess.rename_absolute(SaveFile.path, SaveFile.old_path)
	SaveFile.adopt_old()
	check("the save from before there were eight goes in the first arm", SaveFile.read_slot(1).get("room") == "The arena" and not FileAccess.file_exists(SaveFile.old_path))
	SaveFile.use(2)
	SaveFile.write({"room": "newer"})
	DirAccess.rename_absolute(SaveFile.path, SaveFile.old_path)
	SaveFile.adopt_old()
	check("...unless something's there already", SaveFile.read_slot(1).get("room") == "The arena")
	check("...and then you can go on with it", Game.continue_game())
	await frames(60)
	check("...with the four arms you had", _path() == ARENA and Game.arm_count() == 4 and Game.has(Abilities.DASH) and not Game.has(Abilities.FLOAT))
	for i in range(2, 9):
		SaveFile.use(i)
		SaveFile.write({"room": "room %d" % i, "saved_at": 100.0 - absf(i - 5.0)})
	check("eight saves side by side", range(2, 9).all(func(i: int) -> bool: return SaveFile.read_slot(i)["room"] == "room %d" % i) and SaveFile.first_free() == 0)
	check("Continue takes the newest", SaveFile.latest() == 5)
	SaveFile.erase(3)
	check("one can go without the others", SaveFile.first_free() == 3 and SaveFile.read_slot(2)["room"] == "room 2" and SaveFile.read_slot(4)["room"] == "room 4")
	for i in range(1, 9):
		SaveFile.erase(i)
	Game.to_title()
	await frames(60)


## A save hole that isn't there any more, like the ones Mother's Cave once had.
func _hole_is_gone() -> void:
	SaveFile.use(1)
	SaveFile.write({"format": 2, "owned": [&"tentacle"], "level": FIRST, "gate": "SaveTop", "room": "Mother's Cave", "played": 60})
	Engine.print_error_messages = false
	Game.continue_game()
	await frames(60)
	Engine.print_error_messages = true
	check("its save hole is gone: you start at the beginning of that room", _path() == FIRST and _player().hole() == (_level() as Level).starts_in)
	check("...healed, like after any rest", _player().health == _player().max_health)
	SaveFile.erase(1)
	Game.to_title()
	await frames(60)


## The game was called something else once, with its saves in another folder.
func _old_name() -> void:
	var from := ProjectSettings.globalize_path("user://old_name")
	var to := ProjectSettings.globalize_path("user://new_name")
	for dir: String in [from, to]:
		DirAccess.make_dir_recursive_absolute(dir)
	_put(from.path_join("save_1.cfg"), "one".to_utf8_buffer())
	_put(from.path_join("save_1.cfg.old"), "before".to_utf8_buffer())
	_put(from.path_join("save_2.cfg"), "two".to_utf8_buffer())
	_put(from.path_join("settings.cfg"), "loud".to_utf8_buffer())
	_put(from.path_join("something.txt"), "no".to_utf8_buffer())
	_put(to.path_join("save_2.cfg"), "newer".to_utf8_buffer())
	SafeFile.bring_along(from, to)
	var read := func(file: String) -> String: return FileAccess.get_file_as_string(to.path_join(file))
	check("saves and settings come along from the old name", read.call("save_1.cfg") == "one" and read.call("save_1.cfg.old") == "before" and read.call("settings.cfg") == "loud")
	check("...but nothing that's there already is touched", read.call("save_2.cfg") == "newer" and not FileAccess.file_exists(to.path_join("something.txt")))
	check("...and the old ones stay", FileAccess.get_file_as_string(from.path_join("save_1.cfg")) == "one")
	DirAccess.remove_absolute(to.path_join("save_1.cfg"))
	SafeFile.bring_along(from, to)
	check("only once: a save you delete stays gone", not FileAccess.file_exists(to.path_join("save_1.cfg")))
	SafeFile.bring_along(from.path_join("nope"), to.path_join("nope"))
	check("...and without an old folder nothing happens", not DirAccess.dir_exists_absolute(to.path_join("nope")))


func _materials() -> void:
	Game.new_game()
	await frames(60)
	Game.gain_material(Materials.SCRAP, 2)
	Game.travel(REEF, "GateToCave", _player())
	await frames(60)
	check("scrap metal comes along to the next room", Game.material(Materials.SCRAP) == 2)
	await _rest("SaveStart")
	Game.gain_material(Materials.SCRAP, 5)
	Game.continue_game()
	await frames(60)
	check("...and is saved", Game.material(Materials.SCRAP) == 2)
	Game.new_game()
	await frames(60)
	check("a new game starts without any", Game.material(Materials.SCRAP) == 0)


## The violet ones are only for who can squeeze.
func _small_hole() -> void:
	Game.travel(REEF, "GateToCave", _player())
	await frames(60)
	await _rest("SaveStart")
	var small := _spot("SaveDeep")
	_player().global_position = small.arrival_position(40.0)
	await frames(10)
	await tap("move_up")
	await frames(10)
	check("a small save hole is too tight at first (%s)" % _note(), _player().hole() == null and Game.rest_gate == "SaveStart" and _note() == "Too tight for you")
	Game.unlock(Abilities.SQUEEZE)
	await tap("move_up")
	await frames(20)
	check("...until you can squeeze", _player().hole() != null and Game.rest_gate == "SaveDeep" and SaveFile.read()["gate"] == "SaveDeep")
	await tap("move_left")
	await frames(20)
	check("...and you come out on your feet", _player().hole() == null and _player().is_on_floor())


func _nowhere_to_write() -> void:
	Game.new_game()
	await frames(60)
	Game.travel(REEF, "GateToCave", _player())
	await frames(60)
	var usual := SaveFile.path
	SaveFile.path = "user://no_such_folder/save.cfg"
	Engine.print_error_messages = false
	await _rest("SaveStart")
	Engine.print_error_messages = true
	check("if it can't be written you're told (%s)" % _note(), _note().begins_with("Couldn't save"))
	check("...and it doesn't count as saved", Game.last_saved_text() == "Not saved yet.")
	Game.said.emit("")
	Engine.print_error_messages = false
	Game.set_fate(Eel.KRESNEK, Eel.Fate.BEATEN)
	Engine.print_error_messages = true
	check("...nor when the game saves by itself", _note().begins_with("Couldn't save"))
	SaveFile.path = usual


## Each saved game only knows its own story.
func _nothing_leaks() -> void:
	for slot in range(1, SaveFile.SLOTS + 1):
		SaveFile.erase(slot)
	Game.new_game(1)
	await frames(60)
	await _fill_up()
	Game.travel(REEF, "GateToCave", _player())
	await frames(60)
	_player().health = 1
	await _rest("SaveStart")
	var first := _everything()
	Game.slow_motion(0.2, 0.1)
	Game.to_title()
	await frames(90)
	Game.new_game(2)
	await frames(60)
	check("a new game after another knows nothing of it", Game.pearls == 0 and Game.materials.is_empty() and Game._facts.keys() == [WorldMap.FACT] and WorldMap.rooms().size() == 1 and Game._fates.is_empty()
		and Game._owned == [Abilities.TENTACLE] and Game.loadout.all(func(t: StringName) -> bool: return t == Tools.NONE))
	check("...isn't slowed down or paused, and starts at the very start", Engine.time_scale == 1.0 and not get_tree().paused and Game.played() < 2.0
		and Game.rest_level == "" and Game.arrival_gate == "" and _path() == FIRST and _player().health == 1)
	var scrap := _level().find_children("*", "Scrap", true, false)
	check("...and what the other one took is there again (%d)" % scrap.size(), scrap.any(func(s: Scrap) -> bool: return s.reachable))
	Game.travel(REEF, "GateToCave", _player())
	await frames(60)
	Game.earn_pearls(3)
	await _rest("SaveStart")
	var second := _everything()
	for slot: int in [1, 2, 1]:
		Game.to_title()
		await frames(60)
		Game.continue_game(slot)
		await frames(60)
		check("on to save %d: exactly what was in it" % slot, _everything() == (first if slot == 1 else second))


func _fill_up() -> void:
	for scrap: Scrap in _level().find_children("*", "Scrap", true, false):
		scrap.take(_player())
	Game.unlock_everything()
	Game.earn_pearls(50)
	Game.remember(&"something", 5)
	Trinkets.find(Trinkets.SHELL)
	Game.set_fate(Radula.RADULA, Radula.Fate.GRUDGE)


func _everything() -> Dictionary:
	var owned := Game._owned.duplicate()
	owned.sort()
	# (What you've seen goes on all the time, so only the map as it was drawn is the same)
	var facts := Game._facts.duplicate(true)
	for room: Dictionary in (facts.get(WorldMap.FACT, {}) as Dictionary).values():
		room.erase("seen")
		room.erase("spots")
	return {"owned": owned, "arms": Game.loadout.duplicate(), "fates": Game._fates.duplicate(), "facts": facts,
		"materials": Game.materials.duplicate(), "pearls": Game.pearls, "at": Game.rest_level + Game.rest_gate}


func _rest(spot: String) -> void:
	_player().global_position = _spot(spot).arrival_position(_player().body_size.y)
	await frames(10)
	await tap("move_up")
	await frames(5)
	await tap("move_left")
	await frames(40)


func _put(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _note() -> String:
	return (_level() as Level).hud._note.text


func _spot(spot: String) -> SavePoint:
	return _level().get_node(spot)


func _level() -> Node:
	return get_tree().current_scene


func _path() -> String:
	return _level().scene_file_path


func _player() -> Player:
	return _level().get_node_or_null("Player")
