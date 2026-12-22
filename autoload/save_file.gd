class_name SaveFile
## The saved games on disk, one for each arm: small text files next to the player's own
## settings, each with the save before it kept as a spare. What goes in it and when is up to Game.
## It has a checksum, so a damaged one is noticed instead of half loaded.

const VERSION := 1  # raise it when old saves can't be read any more

const SLOTS := 8  # like arms

static var pattern := "user://save_%d.cfg"
static var old_path := "user://save.cfg"  # from when there was only one

static var slot := 1  ## the one that's being played
static var path := pattern % slot


static func use(which: int) -> void:
	slot = which
	path = pattern % slot


## Something's there, good or damaged.
static func is_taken(which: int) -> bool:
	return _files(which).any(FileAccess.file_exists)


## The one you played last, or 0 if there's nothing to go on with.
static func latest() -> int:
	var best := 0
	var newest := -1.0
	for which in range(1, SLOTS + 1):
		var data := read_slot(which)
		if not data.is_empty() and float(data.get("saved_at", 0.0)) > newest:
			newest = data.get("saved_at", 0.0)
			best = which
	return best


## 0 if they're all taken.
static func first_free() -> int:
	for which in range(1, SLOTS + 1):
		if not is_taken(which):
			return which
	return 0


## A save from before there were slots becomes the first one.
static func adopt_old() -> void:
	if is_taken(1):
		return
	for ending: String in ["", ".old", ".new"]:
		if FileAccess.file_exists(old_path + ending):
			DirAccess.rename_absolute(old_path + ending, pattern % 1 + ending)


static func write(data: Dictionary) -> Error:
	var game := ConfigFile.new()
	for key: String in data:
		game.set_value("game", key, data[key])
	var file := ConfigFile.new()
	file.parse(_header(game.encode_to_text()) + game.encode_to_text())
	# Only a good save is worth keeping as the spare
	var err := SafeFile.store(file, path, not _read_one(path).is_empty())
	if err != OK:
		push_warning("Couldn't save the game: %s" % error_string(err))
	return err


## Empty if there's nothing (usable) there. Closed in the middle of saving, it's
## whichever of the two is complete.
static func read() -> Dictionary:
	return _read_first(_files_of(path))


static func read_slot(which: int) -> Dictionary:
	return _read_first(_files(which))


static func _read_first(files: Array[String]) -> Dictionary:
	for candidate in files:
		var data := _read_one(candidate)
		if not data.is_empty():
			return data
	return {}


static func erase(which: int) -> void:
	for file in _files(which):
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


static func _files(which: int) -> Array[String]:
	return _files_of(pattern % which)


static func _files_of(main: String) -> Array[String]:
	return [main, main + ".new", main + ".old"]


static func _read_one(from: String) -> Dictionary:
	if not FileAccess.file_exists(from):
		return {}
	var text := FileAccess.get_file_as_bytes(from).get_string_from_utf8()
	var game := text.substr(maxi(text.find("[game]"), 0))
	if text != _header(game) + game:
		return {}  # damaged, or from another version
	var file := ConfigFile.new()
	file.parse(game)
	var data := {}
	for key in file.get_section_keys("game"):
		data[key] = file.get_value("game", key)
	return data


## What has to come before exactly this content.
static func _header(game: String) -> String:
	return "[save]\n\nversion=%d\ncheck=\"%s\"\n\n" % [VERSION, game.md5_text()]
