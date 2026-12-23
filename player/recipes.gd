class_name Recipes
## What can be made at a Bench, in the order it's offered. To add something: add it here.
## It has to be one of the Unlocks.

const INFO := {
	Tools.SLASH: {
		"needs": {Materials.SCRAP: 2},
		"hits": 6,  # with the rock, until it's done
	},
}


## The next thing you could make, or &"" if you have it all.
static func next() -> StringName:
	for what: StringName in INFO:
		if not Game.has(what):
			return what
	return &""


static func has_all_for(what: StringName) -> bool:
	var needs: Dictionary = INFO[what]["needs"]
	return needs.keys().all(func(one: StringName) -> bool: return Game.material(one) >= needs[one])


## Uses up what it takes, and it's yours.
static func make(what: StringName) -> void:
	var needs: Dictionary = INFO[what]["needs"]
	for one: StringName in needs:
		Game.gain_material(one, -needs[one])
	Game.unlock(what)
