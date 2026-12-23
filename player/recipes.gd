class_name Recipes
## What can be made at a Bench, in the order it's listed there: tools, and better versions
## of them. To add something: add it here. What an upgrade changes is in Tools.

const INFO := {
	&"slash": {
		"makes": Tools.SLASH,
		"level": 1,
		"needs": {Materials.SCRAP: 2},
		"hits": 6,  # with the rock, until it's done
	},
	&"slash_2": {
		"makes": Tools.SLASH,
		"level": 2,
		"needs": {Materials.SCRAP: 1},
		"hits": 7,
	},
	&"slash_3": {
		"makes": Tools.SLASH,
		"level": 3,
		"needs": {Materials.SCRAP: 2},
		"hits": 8,
	},
}


static func title(what: StringName) -> String:
	return Tools.title_at(INFO[what]["makes"], INFO[what]["level"])


## What you get out of it.
static func text(what: StringName) -> String:
	var tool: StringName = INFO[what]["makes"]
	return Unlocks.how_to(tool) if not is_upgrade(what) else Tools.upgrade_text(tool, INFO[what]["level"])


static func is_upgrade(what: StringName) -> bool:
	return INFO[what]["level"] > 1


static func is_made(what: StringName) -> bool:
	return Game.tool_level(INFO[what]["makes"]) >= INFO[what]["level"]


## An upgrade needs the version before it.
static func is_open(what: StringName) -> bool:
	return Game.tool_level(INFO[what]["makes"]) == INFO[what]["level"] - 1


static func has_all_for(what: StringName) -> bool:
	var needs: Dictionary = INFO[what]["needs"]
	return needs.keys().all(func(one: StringName) -> bool: return Game.material(one) >= needs[one])


static func anything_left() -> bool:
	return not INFO.keys().all(is_made)


## Uses up what it takes, and it's yours.
static func make(what: StringName) -> void:
	var needs: Dictionary = INFO[what]["needs"]
	for one: StringName in needs:
		Game.gain_material(one, -needs[one])
	if is_upgrade(what):
		Game.upgrade(INFO[what]["makes"])
	else:
		Game.unlock(INFO[what]["makes"])
