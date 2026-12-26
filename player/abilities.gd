class_name Abilities
## Everything the octopus can learn to do with its body. What it can carry in its
## arms is in Tools; Unlocks treats both the same way.
##
## To add an ability: add it here, give it a starting value in settings.cfg, and ask
## Game.has(Abilities.YOURS) wherever Player does it. It then shows up in the menu
## and the debug panel by itself, and a Pickup can give it to you.

const TENTACLE := &"tentacle"
const WALL_CLING := &"wall_cling"
const DASH := &"dash"
const FLOAT := &"float"
const SQUEEZE := &"squeeze"
const DOUBLE_JUMP := &"double_jump"
const FAST_FALL := &"fast_fall"
const THIRD_ARM := &"third_arm"
const FOURTH_ARM := &"fourth_arm"
const PEARL := &"pearl"  # Kresnek's; only from robbing it

## {action} in a text becomes the key for that action (see Unlocks.how_to).
const INFO := {
	TENTACLE: {
		"name": "Tentacles",
		"text": "An empty arm lashes out where you point: grab, throw, eat and swing from rings.",
	},
	WALL_CLING: {
		"name": "Suckers",
		"text": "Walk or jump into a wall to stick to it, or hold {move_up} under a ceiling. {jump} lets go. Your tentacles hold on to walls too.",
	},
	DASH: {
		"name": "Ink dash",
		"text": "{dash} shoots you where you point, for some ink. Hold it to go further and steer.",
	},
	FLOAT: {
		"name": "Float",
		"text": "Keep holding {jump} while you fall to sink slowly.",
	},
	SQUEEZE: {
		"name": "Squeeze",
		"text": "{move_up} at a round hole slips you inside. Point at another hole to go there, {jump} to come out.",
	},
	DOUBLE_JUMP: {
		"name": "Double jump",
		"text": "{jump} again in mid-water: one more jump, until you touch something.",
	},
	FAST_FALL: {
		"name": "Fast fall",
		"text": "{move_down} and {jump} in mid-water: shoot down once, or off to a side with {move_left} or {move_right}. Keep holding {jump} to go on, even against a strong current.",
	},
	THIRD_ARM: {
		"name": "Third arm",
		"text": "One more arm to grab with, or to put a tool in.",
	},
	FOURTH_ARM: {
		"name": "Fourth arm",
		"text": "One more arm to grab with, or to put a tool in.",
	},
	PEARL: {
		"name": "Kresnek's pearl",
		"text": "Stolen from the eel's cave. You can take one more hit.",
	},
}
