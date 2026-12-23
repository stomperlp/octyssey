class_name Unlocks
## Everything you can gain: Abilities and Tools, looked up the same way. This only
## describes them. What you own right now is in Game (Game.has, Game.unlock).


## Every ability, then every tool.
static func all() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(Abilities.INFO.keys())
	for tool: StringName in Tools.INFO:
		if tool != Tools.NONE:
			out.append(tool)
	return out


static func exists(what: StringName) -> bool:
	return what in all()


static func fits_arm(what: StringName) -> bool:
	return what != Tools.NONE and Tools.INFO.has(what)


static func info(what: StringName) -> Dictionary:
	return Tools.INFO[what] if fits_arm(what) else Abilities.INFO[what]


static func title(what: StringName) -> String:
	return Tools.title_at(what, Game.tool_level(what)) if fits_arm(what) else info(what)["name"]


## What it does, with the keys that are set right now.
static func how_to(what: StringName) -> String:
	var text: String = info(what)["text"]
	for action in Settings.GAMEPLAY_ACTIONS:
		text = text.replace("{%s}" % action, Settings.keys_text(action).get_slice("/", 0))
	return text
