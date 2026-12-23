class_name SafeFile
## Writes files so that closing or crashing the game halfway can't ruin them: written
## to the side, read back to be sure, and only then put in place of the old one.


## The game used to have another name, and with it another folder for saves and settings.
## Brings them along, once. The old ones stay where they are.
static func bring_along(from: String, to := "user://") -> void:
	var note := to.path_join("brought_along")
	if FileAccess.file_exists(note) or not DirAccess.dir_exists_absolute(from):
		return
	for file in DirAccess.get_files_at(from):
		var there := to.path_join(file)
		if ".cfg" in file and not FileAccess.file_exists(there):
			var part := there + ".part"
			if DirAccess.copy_absolute(from.path_join(file), part) != OK or DirAccess.rename_absolute(part, there) != OK:
				push_warning("Couldn't bring along %s" % file)
				return  # next time, maybe
	FileAccess.open(note, FileAccess.WRITE)


## `keep_old`: the one before stays around as path.old.
static func store(file: ConfigFile, path: String, keep_old := false) -> Error:
	var fresh := path + ".new"
	var err := file.save(fresh)
	if err != OK:
		return err
	var check := ConfigFile.new()
	if check.load(fresh) != OK or check.encode_to_text() != file.encode_to_text():
		return ERR_FILE_CORRUPT  # disk full, most likely
	if keep_old and FileAccess.file_exists(path):
		err = DirAccess.rename_absolute(path, path + ".old")
		if err != OK:
			return err
	return DirAccess.rename_absolute(fresh, path)
