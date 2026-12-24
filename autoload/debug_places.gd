class_name DebugPlaces
## Everywhere there is to go, for the tab "Teleport": every room, with its gates and save
## holes. It looks into the scenes themselves, so new rooms (see WorldMap.ROOMS) and new
## gates turn up by themselves.

const TEST_ROOMS: Array[String] = ["res://tests/creature_room.tscn", "res://tests/current_room.tscn"]
const KINDS := {"res://world/gate.tscn": "", "res://world/save_point.tscn": "Save hole"}


static func rooms() -> Array[String]:
	var out: Array[String] = []
	for file: String in WorldMap.ROOMS:
		out.append("res://levels/" + file)
	return out + TEST_ROOMS


## What it's called, and where you can turn up in it:
## { "title": "The reef", "spots": { node name: what to call it } }
static func look_into(room: String) -> Dictionary:
	var state := (load(room) as PackedScene).get_state()
	var spots := {}
	for i in state.get_node_count():
		var kind := state.get_node_instance(i)
		if kind != null and KINDS.has(kind.resource_path):
			var what: String = KINDS[kind.resource_path]
			var node := String(state.get_node_name(i))
			spots[node] = "%s: %s" % [what, node.trim_prefix("Save")] if what != "" else str(_property(state, i, &"label", node))
	return {"title": _property(state, 0, &"title", room.get_file()), "spots": spots}


static func _property(state: SceneState, node: int, what: StringName, otherwise: Variant) -> Variant:
	for i in state.get_node_property_count(node):
		if state.get_node_property_name(node, i) == what:
			return state.get_node_property_value(node, i)
	return otherwise
