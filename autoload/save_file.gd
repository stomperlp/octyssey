class_name SaveFile
## The saved game on disk: a small text file next to the player's own settings, with the
## save before it kept as a spare. What goes in it and when is up to Game.
## It has a checksum, so a damaged one is noticed instead of half loaded.

const VERSION := 1  # raise it when old saves can't be read any more

static var path := "user://save.cfg"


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
	for candidate in _files():
		var data := _read_one(candidate)
		if not data.is_empty():
			return data
	return {}


## There is something, but none of it can be used.
static func is_damaged() -> bool:
	return exists_at_all() and read().is_empty()


## Any file at all, good or bad.
static func exists_at_all() -> bool:
	return _files().any(FileAccess.file_exists)


static func erase() -> void:
	for file in _files():
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


static func _files() -> Array[String]:
	return [path, path + ".new", path + ".old"]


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
