class_name Trinkets
## Odd little things to find (see Trinket, which lies around in a room). They don't do
## anything yet: the four legs in the menu are kept for them, and show the ones you have.
## To add one: add it here and put world/trinket.tscn somewhere with its name in `gives`.

const SHELL := &"shell"

const INFO := {
	SHELL: {
		"name": "[Placeholder] A strange shell",
		"text": "[Placeholder] It hums a little when you hold it. It doesn't do anything yet.",
		"picture": "res://world/trinket.tscn",
	},
}


static func has(what: StringName) -> bool:
	return Game.recall(_fact(what), false)


static func find(what: StringName) -> void:
	Game.remember(_fact(what), true)


## The ones you've found, in the order they're listed here.
static func found() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(INFO.keys().filter(has))
	return out


static func _fact(what: StringName) -> StringName:
	return StringName("trinket %s" % what)
