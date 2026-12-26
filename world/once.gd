class_name Once
## What only happens once per saved game: a heap of pearls taken, a wall broken, a note
## read. Each is remembered by what was done to it, its room and its name. So two in one
## room can't share a name, and renaming one brings it back in games saved before.
## Things without a room (made by code) aren't remembered: their names aren't their own.
## Neither is anything in a room that forgets (see Level).


static func done(verb: String, thing: Node) -> bool:
	return _counts(thing) and Game.recall(id(verb, thing), false)


static func remember(verb: String, thing: Node) -> void:
	if _counts(thing):
		Game.remember(id(verb, thing), true)


## How many times in this saved game.
static func count(verb: String) -> int:
	return Game.count_facts(verb + " ")


static func _counts(thing: Node) -> bool:
	var level := thing.owner as Level
	return thing.owner != null and (level == null or not level.forgets)


static func id(verb: String, thing: Node) -> StringName:
	return StringName("%s %s %s" % [verb, thing.owner.scene_file_path.get_file(), thing.name])
