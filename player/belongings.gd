class_name Belongings
## Everything you own that isn't a tool or an ability, for the bag (see BagMenu): pearls,
## Materials, Trinkets and Keepsakes. New ones of those show up by themselves.

const PICTURES := {
	&"pearls": "res://world/pearls.tscn",
	Materials.SCRAP: "res://world/scrap.tscn",
	Trinkets.SHELL: "res://world/trinket.tscn",
	Keepsakes.RADULAS_TENTACLE: "res://world/keepsake.tscn",
}


## One entry each: "name", "text", "amount" (0: there's only one of it) and "picture", a
## scene to draw it from ("" if it has none yet).
static func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if Game.pearls > 0:
		out.append(_entry(&"pearls", "Pearls", "What everybody down here wants to be paid in.", Game.pearls))
	for what: StringName in Materials.INFO:
		if Game.material(what) > 0:
			out.append(_entry(what, Materials.INFO[what]["name"], Materials.INFO[what]["text"], Game.material(what)))
	for what in Trinkets.found():
		out.append(_entry(what, Trinkets.INFO[what]["name"], Trinkets.INFO[what]["text"]))
	for what in Keepsakes.found():
		out.append(_entry(what, Keepsakes.INFO[what]["name"], Keepsakes.INFO[what]["text"]))
	return out


static func _entry(id: StringName, title: String, text: String, amount := 0) -> Dictionary:
	return {"id": id, "name": title, "text": text, "amount": amount, "picture": PICTURES.get(id, "")}
