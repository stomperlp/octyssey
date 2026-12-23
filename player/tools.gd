class_name Tools
## Everything that can go in an arm slot (what the body itself can do is in Abilities).
## An empty slot (NONE) is a bare tentacle: it grabs, grapples and swings. A slot with
## a tool can't do any of that.
##
## To add a tool: add it here with an icon in ui/textures/, give it a starting value in
## settings.cfg, and make the arm's button do something in Player (search player/
## for Tools.SHIELD; the shield itself is in shield.gd).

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
		"text": "A quick cut wherever you aim. Hits refill ink. Slash down in the air to bounce off things.",
	},
	SHIELD: {
		"name": "Shell shield",
		"icon": "res://ui/textures/tool_shield.png",
		"text": "Hold to block hits from the front, or from above while holding up. Each block costs ink and dazes the attacker. You walk slowly and can't slash behind it.",
	},
	NONE: {
		"name": "Bare tentacle",
		"icon": "res://ui/textures/tool_none.png",
		"text": "Grab, throw, eat, grapple and swing. Bigger creatures need more bare tentacles.",
	},
}


static func icon(tool: StringName) -> Texture2D:
	return load(INFO[tool]["icon"])
