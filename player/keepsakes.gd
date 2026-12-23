class_name Keepsakes
## One-off things from your story: you own them, and that's it (for now). They show up in
## the bag (see Belongings). Keepsake is what lies around to be pulled in.

const RADULAS_TENTACLE := &"radulas_tentacle"

const INFO := {
	RADULAS_TENTACLE: {
		"name": "Radula's tentacle",
		"text": "[Placeholder] You slashed it off. It still moves a little.",
	},
}


static func has(what: StringName) -> bool:
	return Game.recall(_fact(what), false)


static func find(what: StringName) -> void:
	Game.remember(_fact(what), true)


static func found() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(INFO.keys().filter(has))
	return out


static func _fact(what: StringName) -> StringName:
	return StringName("keepsake %s" % what)
