class_name Achievements
## Things to be proud of. They belong to the player, not to a save: a new game keeps
## them. Give one with Game.achieve(Achievements.YOURS); the HUD shows it.
##
## To add one: add it here. `hidden` ones shouldn't be given away beforehand, wherever
## achievements get listed one day.

const HUNDRED_HOOPS := &"hundred_hoops"

const INFO := {
	HUNDRED_HOOPS: {
		"name": "The wall likes you",
		"text": "A hundred hoops in one go.",
		"hidden": true,
	},
}

static var path := "user://achievements.cfg"

static var _earned := {}
static var _loaded := false


static func has(what: StringName) -> bool:
	_load()
	return _earned.has(what)


## `keep`: also for the next time the game is started.
static func earn(what: StringName, keep: bool) -> void:
	_load()
	_earned[what] = true
	if not keep:
		return
	var file := ConfigFile.new()
	for one: StringName in _earned:
		file.set_value("earned", one, true)
	var err := SafeFile.store(file.encode_to_text(), path)
	if err != OK:
		push_warning("Couldn't save the achievements: %s" % error_string(err))


## Reads the file again next time. For tests.
static func forget() -> void:
	_earned = {}
	_loaded = false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var file := ConfigFile.new()
	if FileAccess.file_exists(path) and file.load(path) == OK and file.has_section("earned"):
		for one in file.get_section_keys("earned"):
			if INFO.has(StringName(one)):
				_earned[StringName(one)] = true
