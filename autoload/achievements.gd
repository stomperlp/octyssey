class_name Achievements
## Things to be proud of, and goals to work towards. They belong to the player, not to a
## save: a new game keeps them. The HUD shows a new one, the menu lists them (see
## AchievementsPage).
##
## To add one: a name for it here, an entry in INFO, and a line in `progress` that counts it
## from what Game remembers anyway (what you own, fates, facts, Once, the map). That's all:
## Game looks again whenever one of those changes, and old saves count too. For something
## that isn't remembered anywhere, leave out the line and call Game.achieve(YOURS) when it
## happens.
##
## `hidden`: the list doesn't say what it is until you have it.
## `after`: not even listed before you have that other one. For goals that build on each other.

const ARMED := &"armed"
const SHARPER := &"sharper"
const CLIMBER := &"climber"
const EARLY := &"early"
const SISTER := &"sister"
const DEVOURER := &"devourer"
const HOOPS := &"hoops"
const HUNDRED_HOOPS := &"hundred_hoops"
const COURT := &"court"
const READER := &"reader"
const BREAKER := &"breaker"
const EXPLORER := &"explorer"

## In the order they're listed.
const INFO := {
	ARMED: {"name": "Something sharp", "text": "Make your first weapon."},
	SHARPER: {"name": "A finer edge", "text": "Make a weapon better.", "after": ARMED},
	CLIMBER: {"name": "Hold on tight", "text": "Climb walls with your suckers."},
	EARLY: {"name": "Not the weakest", "text": "Out of the den before most of your siblings.", "hidden": true},
	SISTER: {"name": "Strong enough", "text": "Pass your sister's test."},
	DEVOURER: {"name": "Not on the menu", "text": "Beat Kresnek the Devourer."},
	HOOPS: {"name": "Good aim", "text": "Beat Shelby's challenge."},
	HUNDRED_HOOPS: {"name": "The wall likes you", "text": "A hundred hoops in one go.", "hidden": true},
	COURT: {"name": "Home game", "text": "Win against Pia."},
	READER: {"name": "Somebody was here", "text": "Read everything that's scratched into stone."},
	BREAKER: {"name": "There was a wall", "text": "Break through walls."},
	EXPLORER: {"name": "Far from home", "text": "See every place there is."},
}

static var path := "user://achievements.cfg"

static var _earned := {}
static var _loaded := false


## How far you are with it in this saved game, and how far you have to get.
static func progress(what: StringName) -> Vector2i:
	match what:
		ARMED: return _once(Game.has(Tools.SLASH))
		SHARPER: return _once(Game.tool_level(Tools.SLASH) > 1)
		CLIMBER: return _once(Game.has(Abilities.WALL_CLING))
		EARLY: return _once(Game.recall(CaveExit.OUT_EARLY, false))
		SISTER: return _once(Game.fate(Radula.RADULA) >= Radula.Fate.LET_GO)  # (whatever came of it later)
		DEVOURER: return _once(Game.fate(Eel.KRESNEK) != Eel.Fate.WILD)
		HOOPS: return _once(Game.recall(&"hoops_won", false))
		COURT: return _once(Game.recall(Court.WINS, 0) > 0)
		READER: return Vector2i(Once.count("read"), 3)
		BREAKER: return Vector2i(Once.count("broken"), 5)
		EXPLORER: return Vector2i(WorldMap.visited(), WorldMap.ROOMS.size())
	return _once(has(what))  # Game.achieve gives it


static func _once(done: bool) -> Vector2i:
	return Vector2i(int(done), 1)


## Reached, but not yours yet.
static func due() -> Array[StringName]:
	var out: Array[StringName] = []
	for what: StringName in INFO:
		var now := progress(what)
		if not has(what) and now.x >= now.y:
			out.append(what)
	return out


## The ones to list.
static func listed() -> Array[StringName]:
	var out: Array[StringName] = []
	for what: StringName in INFO:
		var first: StringName = INFO[what].get("after", what)
		if has(what) or first == what or has(first):
			out.append(what)
	return out


static func is_secret(what: StringName) -> bool:
	return INFO[what].get("hidden", false) and not has(what)


static func count() -> int:
	_load()
	return _earned.size()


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
