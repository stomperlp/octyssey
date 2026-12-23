extends Node
## Plays the real game from the title screen, saves again and again, and is killed at
## some moment. Then it's started once more to look at what's left. tests/crash.sh runs
## it, in a user:// folder of its own. After "--": what to do, and a number.
##   play <event> <seed>   check <event> <seed>

## Written after every save that said it worked, so we know what has to be there.
const CONFIRMED := "user://confirmed.txt"

var event := ""
var _count := 0
var _halfway := false  # was it killed in the middle of writing a file?


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3 or OS.get_environment("CRASH_TEST") == "":
		push_error("Only tests/crash.sh should run this")
		get_tree().quit(1)
		return
	event = args[1]
	seed(int(args[2]) * 7919 + event.hash())
	_halfway = [SaveFile.path, Settings.user_path].any(func(p: String) -> bool: return FileAccess.file_exists(p + ".new"))
	get_tree().current_scene = null
	await get_tree().process_frame
	get_tree().change_scene_to_file(Game.TITLE)
	await get_tree().scene_changed
	await _frames(5)
	if args[0] == "check":
		await _check()
	else:
		await _play()


func _play() -> void:
	(get_tree().current_scene.get_node("Buttons/NewGame") as Button).pressed.emit()
	(get_tree().current_scene.get_node("Slots/Slot1") as Button).pressed.emit()
	await _frames(50)
	Game.travel("res://levels/reef.tscn", "GateToCave", _player())  # the first room with a save hole
	await _frames(60)
	Game.unlock(Tools.SLASH)
	Game.unlock(Abilities.DASH)
	for i in randi_range(1, 4):
		await _save()
	match event:
		"saving":  # another thread pulls the plug while this one keeps saving
			var killer := Thread.new()
			var wait := randi_range(0, 60000)
			killer.start(func() -> void:
				OS.delay_usec(wait)
				_die())
			while true:
				_save_now()
		"settings":
			var killer := Thread.new()
			var wait := randi_range(0, 60000)
			killer.start(func() -> void:
				OS.delay_usec(wait)
				_die())
			while true:
				Settings.change("audio", "music", snappedf(randf(), 0.01))
				Settings._write()
		"right_after":
			await _save()
			_die()
		"travelling":
			Game.travel("res://levels/combat_room.tscn", "GateToEel", _player())
			await _frames(randi_range(1, 40))
			_die()
		"boss":
			Game.travel("res://levels/eel_den.tscn", "GateToArena", _player())
			await _frames(50)
			_player().global_position.x += 200.0
			await _frames(randi_range(10, 300))
			_die()
		"dying":
			_player()._invuln_t = 0.0
			_player().take_damage(99, Vector2.ZERO)
			await _frames(randi_range(0, 6))
			_die()
		"menu":
			(Game.get_node("PauseMenu") as PauseMenu).open()
			(Game.get_node("SettingsMenu") as SettingsMenu).open()
			for i in randi_range(1, 60):
				Settings.change("audio", "music", snappedf(randf(), 0.01))
				await get_tree().process_frame
			_die()
		"dialog":
			Game.set_fate(Eel.KRESNEK, Eel.Fate.BEATEN)
			Game.travel("res://levels/eel_cave.tscn", "GateToDen", _player())
			await _frames(50)
			(get_tree().current_scene as EelCave)._talk()
			await _frames(randi_range(1, 60))
			_die()
		"window_closed":  # the X
			Settings.change("audio", "music", 0.25)
			get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
			get_tree().quit()
		"quit_to_title":
			Game.to_title()
			await _frames(randi_range(1, 40))
			_die()
		"asked_to_stop":  # what the system does when it shuts down
			OS.execute("kill", ["-TERM", str(OS.get_process_id())])
			await _frames(600)
		"crash":
			OS.crash("on purpose")


## At the save hole, with the up key.
func _save() -> void:
	if _player().hole() != null:  # you wake up inside
		Input.action_press("move_left")
		await _frames(3)
		Input.action_release("move_left")
		await _frames(20)
	var spot := get_tree().current_scene.get_node("SaveStart") as SavePoint
	_player().global_position = spot.arrival_position(_player().body_size.y)
	await _frames(6)
	_count += 1
	Game.set_fate(&"count", _count)
	Input.action_press("move_up")
	await _frames(2)
	Input.action_release("move_up")
	await _frames(2)
	_confirm()
	Input.action_press("move_left")  # out of the hole again
	await _frames(3)
	Input.action_release("move_left")
	await _frames(20)


func _save_now() -> void:
	_count += 1
	Game.set_fate(&"count", _count)
	if Game.save_at(get_tree().current_scene.get_node("SaveStart")) == OK:
		_confirm()


func _confirm() -> void:
	var file := FileAccess.open(CONFIRMED, FileAccess.WRITE)
	file.store_string("%06d" % _count)
	file.close()


func _check() -> void:
	var text := FileAccess.get_file_as_string(CONFIRMED)
	var confirmed := int(text) if text.length() == 6 else 0  # (0: killed while noting it down)
	var button := get_tree().current_scene.get_node("Buttons/Continue") as Button
	if not button.visible:
		_result(false, "nothing to continue")
		return
	button.pressed.emit()
	await _frames(60)
	var count := Game.fate(&"count")
	var player := _player()
	if player == null or player.global_position.distance_to((get_tree().current_scene.get_node("SaveStart") as Node2D).global_position) > 40.0:
		_result(false, "didn't come back to the save hole")
	elif count < confirmed or (confirmed > 0 and count > confirmed + 1):
		_result(false, "came back to save %d, but %d was the last" % [count, confirmed])
	elif not (Game.has(Abilities.DASH) and Game.loadout[1] == Tools.SLASH):
		_result(false, "things are missing")
	elif event == "window_closed" and Settings.get_value("audio", "music") != 0.25:
		_result(false, "forgot a setting that was just changed")
	elif FileAccess.file_exists(Settings.user_path) and ConfigFile.new().load(Settings.user_path) != OK:
		_result(false, "damaged the settings")
	else:
		# And it can go on from there
		_count = count
		await _save()
		_result(SaveFile.read()["fates"][&"count"] == count + 1, "save %d of %d%s" % [count, confirmed, ", killed halfway" if _halfway else ""])


func _result(ok: bool, what: String) -> void:
	print("RESULT %s %s: %s" % ["ok" if ok else "FAIL", event, what])
	get_tree().quit()


func _die() -> void:
	OS.kill(OS.get_process_id())


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _player() -> Player:
	return get_tree().get_first_node_in_group("player")
