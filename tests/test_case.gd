class_name TestCase
extends Node
## Base for the *_test.gd files: pressing keys, waiting, and keeping score.
## tests/run.sh runs all of them side by side.

var failures := 0


## Tests have settings and saves of their own, and start from what settings.cfg says.
## (This comes before Settings reads its files.)
func _enter_tree() -> void:
	SaveFile.pattern = "user://save_test_%d.cfg"
	SaveFile.old_path = "user://save_test.cfg"
	SaveFile.use(1)
	Settings.user_path = "user://settings_test.cfg"
	Settings.for_tests = true
	DebugStates.pattern = "user://debug_state_test_%d.dat"
	DebugStates.erase_all()
	Achievements.path = "user://achievements_test.cfg"
	Achievements.forget()
	for left_over: String in ["settings_test.cfg", "settings_test.cfg.new", "achievements_test.cfg"]:
		if FileAccess.file_exists("user://" + left_over):
			DirAccess.remove_absolute("user://" + left_over)
	for slot in range(1, SaveFile.SLOTS + 1):
		SaveFile.erase(slot)
	if FileAccess.file_exists(SaveFile.old_path):
		DirAccess.remove_absolute(SaveFile.old_path)


func check(what: String, ok: bool) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func finish() -> void:
	print("\n%s (%d failure%s)" % ["PASS" if failures == 0 else "FAIL", failures, "" if failures == 1 else "s"])
	get_tree().quit(1 if failures else 0)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Waits until `done` says so, for `limit` frames at most. Did it?
func until(done: Callable, limit := 900) -> bool:
	for i in limit:
		if done.call():
			return true
		await get_tree().physics_frame
	return false


func hold(action: String, n: int) -> void:
	Input.action_press(action)
	await frames(n)
	Input.action_release(action)


func tap(action: String) -> void:
	await hold(action, 2)


## A key on the keyboard itself, for things that aren't actions.
func press_key(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		Input.parse_input_event(event)
	Input.flush_buffered_events()
