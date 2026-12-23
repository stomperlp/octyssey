class_name Materials
## What you make things from (see Recipes). How much you have is in Game.materials, and
## Scrap is what lies around to be picked up.

const SCRAP := &"scrap"

const INFO := {
	SCRAP: {
		"name": "Scrap metal",
		"text": "Can be hammered into something useful at a rock bench.",
		"picture": "res://world/scrap.tscn",
	},
}


static func has(what: StringName) -> bool:
	return Game.material(what) > 0


## The ones you have any of, in the order they're listed here.
static func found() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(INFO.keys().filter(has))
	return out
