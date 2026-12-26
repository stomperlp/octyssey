class_name Tools
## Everything that can go in an arm slot (what the body itself can do is in Abilities).
## An empty slot (NONE) is a bare tentacle: it grabs, grapples and swings. A slot with
## a tool can't do any of that, unless you've thrown the tool (see ThrownTool): until it's back,
## that arm is bare too.
##
## To add a tool: add it here with an icon in ui/textures/, give it a starting value in
## settings.cfg, and make the arm's button do something in Player (search player/
## for Tools.SHIELD; the shield itself is in shield.gd). Throwing it works by itself.

const NONE := &""
const SLASH := &"slash"
const SHIELD := &"shield"

const LOCKED := &"locked"  # what an arm you don't have yet counts as holding

const ARM_SLOTS := 4  # each has its own button. How many you have: Game.arm_count()
const FIRST_ARMS := 2
const LEG_SLOTS := 4  # placeholders for trinkets, can't be used yet

const INFO := {
	SLASH: {
		"name": "Slash",
		"icon": "res://ui/textures/tool_slash.png",
		"text": "A quick cut wherever you aim. Hits refill ink. Slash down in the air to bounce off things. {throw_tool} and its button: throw it.",
		"windup": 0.3,  # seconds for a full throw
		"breaks": Breakable.Kind.NORMAL,  # walls, when it's thrown at them
		"damage": [4, 5, 6],  # at each level. Better ones are made at a Bench, see Recipes
	},
	SHIELD: {
		"name": "Shell shield",
		"icon": "res://ui/textures/tool_shield.png",
		"text": "Hold to block hits from the front, or from above while holding up. Each block costs ink and dazes the attacker. You walk slowly and can't slash behind it. {throw_tool} and its button: throw it.",
		"windup": 0.45,
		"breaks": Breakable.Kind.WEAK,
		"thrown": 3,  # damage
	},
	NONE: {
		"name": "Bare tentacle",
		"icon": "res://ui/textures/tool_none.png",
		"text": "Grab, throw, eat, grapple and swing. Hold the button to throw heavy things further. Bigger creatures need more bare tentacles.",
	},
}


## What it's called once it's been improved: "Slash II".
static func title_at(tool: StringName, level: int) -> String:
	return INFO[tool]["name"] + ("" if level < 2 else " " + "I".repeat(level))


static func upgrade_text(tool: StringName, level: int) -> String:
	var damage: Array = INFO[tool]["damage"]
	return "Cuts deeper: %d damage instead of %d." % [damage[level - 1], damage[level - 2]]


static func damage(tool: StringName) -> int:
	return INFO[tool]["damage"][maxi(Game.tool_level(tool), 1) - 1]


## What it does when it's thrown at something.
static func thrown_damage(tool: StringName) -> int:
	return INFO[tool]["thrown"] if INFO[tool].has("thrown") else damage(tool)


static func icon(tool: StringName) -> Texture2D:
	return load(INFO[tool]["icon"])
