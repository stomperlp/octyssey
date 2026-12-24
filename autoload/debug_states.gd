class_name DebugStates
## Moments of the game to go back to, for testing: where you are, what you have, and
## everything that has happened so far. Kept on disk, away from the saved games. The
## moments themselves come from Game.snapshot and go back in with Game.restore.
## Slot 1 is the one with its own keys (see Debug).

const SLOTS := 8

static var pattern := "user://debug_state_%d.dat"


static func store(slot: int, moment: Dictionary) -> Error:
	var file := FileAccess.open(pattern % slot, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_var(moment)
	return file.get_error()


## Empty if there's nothing in there.
static func read(slot: int) -> Dictionary:
	if not FileAccess.file_exists(pattern % slot):
		return {}
	var moment: Variant = FileAccess.open(pattern % slot, FileAccess.READ).get_var()
	return moment if moment is Dictionary else {}


## Something to recognise it by.
static func text(slot: int) -> String:
	var moment := read(slot)
	if moment.is_empty():
		return "–"
	return "%s, %d hearts, %d pearls" % [moment.get("title", "?"), moment.get("health", 0), moment.get("pearls", 0)]


static func erase_all() -> void:
	for slot in range(1, SLOTS + 1):
		if FileAccess.file_exists(pattern % slot):
			DirAccess.remove_absolute(pattern % slot)
