class_name Belongings
## Everything you own that isn't a tool or an ability, for the bag (see BagPage): pearls,
## Materials, Trinkets and Keepsakes. New ones of those show up by themselves.

const PEARLS := {
	"name": "Pearls",
	"text": "What everybody down here wants to be paid in.",
	"picture": "res://world/pearls.tscn",
}


## One entry each: "name", "text", "amount" (0: there's only one of it) and "picture", a
## scene to draw it from ("" if it has none yet).
static func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if Game.pearls > 0:
		out.append(_entry(PEARLS, Game.pearls))
	for what in Materials.found():
		out.append(_entry(Materials.INFO[what], Game.material(what)))
	for what in Trinkets.found():
		out.append(_entry(Trinkets.INFO[what]))
	for what in Keepsakes.found():
		out.append(_entry(Keepsakes.INFO[what]))
	return out


static func _entry(info: Dictionary, amount := 0) -> Dictionary:
	return {"name": info["name"], "text": info["text"], "amount": amount, "picture": info.get("picture", "")}
