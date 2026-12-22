class_name SafeFile
## Writes files so that closing or crashing the game halfway can't ruin them: written
## to the side, read back to be sure, and only then put in place of the old one.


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
