extends TestCase
## Checks what the rooms are like in the Godot editor: no yellow triangles, no broken links,
## and hints (addons/room_hints) for what you can't see there. Run with:
##   godot --headless --path . res://tests/editor_test.tscn

const LEVELS := "res://levels/"

var _hints: RefCounted = (load("res://addons/room_hints/hints.gd") as GDScript).new()


func _ready() -> void:
	await _rooms()
	_mistakes()
	_choices()
	finish()


## The rooms as they are, and their hints drawn once: those only read values by name, so a
## renamed one would go unnoticed.
func _rooms() -> void:
	var said := PackedStringArray()
	for file in DirAccess.get_files_at(LEVELS):
		if file.get_extension() != "tscn":
			continue
		var room := (load(LEVELS + file) as PackedScene).instantiate() as Level
		var problems := PackedStringArray()
		var names := {}
		add_child(room)
		room.process_mode = Node.PROCESS_MODE_DISABLED
		for thing in room.find_children("*"):
			said.append("%s %s: %s" % [file, thing.name, (_hints.get_script() as Script).call("text_for", thing)])
			if thing.has_method("_get_configuration_warnings"):
				for problem: String in thing.call("_get_configuration_warnings"):
					problems.append("%s: %s" % [thing.name, problem])
			if thing.has_method("_fact"):  # what's taken or broken is remembered by the name alone
				if names.has(thing.name):
					problems.append("two things that are remembered are called %s" % thing.name)
				names[thing.name] = true
		check("%s: nothing the editor would warn about %s" % [file, problems], problems.is_empty())
		check("...and its hints can be drawn", await _draw(room))
		room.free()
	for hint: String in ["reef.tscn GateToCave: to cave_mouth, GateToReef", "reef.tscn PickupDash: gives dash", "reef.tscn TunnelTop: tunnel \"reef\"",
			"reef.tscn SaveDeep: save (only if you can squeeze)", "mothers_cave.tscn SecretWall: secret weak wall: pebbles",
			"mothers_cave.tscn SecretPearls: 30 pearls", "cave_exit.tscn ThickWall: strong wall: boulders", "cave_exit.tscn Burrow1: ",
			"cave_mouth.tscn DoorIn: door, open at first", "hoop_room.tscn Npc: Shelby"]:
		check("it says \"%s\"" % hint, hint in said)


func _draw(room: Level) -> bool:
	var paper := Control.new()
	paper.size = Vector2(1280, 720)
	var drawn := [false]
	paper.draw.connect(func() -> void:
		_hints.call("draw", paper, room, Transform2D(0.0, Vector2.ONE * 0.5, 0.0, Vector2.ZERO))
		drawn[0] = true)
	add_child(paper)
	await until(func() -> bool: return drawn[0], 10)
	paper.free()
	return drawn[0]


## Everything a yellow triangle is for.
func _mistakes() -> void:
	var gate := _new("res://world/gate.tscn") as Gate
	check("a gate without a target", _warns(gate, "leads nowhere"))
	gate.target_level = "res://levels/nothing.tscn"
	check("...or to a room that isn't there", _warns(gate, "no room"))
	gate.target_level = LEVELS + "reef.tscn"
	gate.target_gate = "GateToNowhere"
	check("...or to a gate that isn't there", _warns(gate, "GateToNowhere"))
	gate.target_gate = "GateToCave"
	check("...but not with a good one", gate._get_configuration_warnings().is_empty())
	gate.target_level = ResourceUID.path_to_uid(gate.target_level)
	check("...also if the editor wrote it down as a uid", gate.target_level.begins_with("uid://") and gate._get_configuration_warnings().is_empty())

	var room := Node2D.new()
	var hole := _new("res://world/hole.tscn") as Hole
	room.add_child(hole)
	check("a hole of the eel's is fine", hole._get_configuration_warnings().is_empty())
	hole.tunnel = &"secret"
	check("a tunnel with just one end", _warns(hole, "leads nowhere"))
	hole.tunnel = StringName(hole.name.to_lower())
	check("...unless it's called like the hole", hole._get_configuration_warnings().is_empty())
	hole.tunnel = &"secret"
	var other := _new("res://world/hole.tscn") as Hole
	other.tunnel = &"secret"
	room.add_child(other)
	check("...and not with two", hole._get_configuration_warnings().is_empty())

	var hoop := _new("res://world/hoop.tscn") as Hoop
	room.add_child(hoop)
	hoop.owner = room
	check("a hoop that opens nothing", _warns(hoop, "Nothing happens"))
	hoop.opens = &"door"
	check("...or a door that isn't there", _warns(hoop, "no Barrier"))
	var door := _new("res://world/barrier.tscn") as Barrier
	door.id = &"door"
	room.add_child(door)
	door.owner = room
	check("...but not once it is", hoop._get_configuration_warnings().is_empty())

	var pickup := _new("res://world/pickup.tscn") as Pickup
	check("an empty pickup", _warns(pickup, "empty"))
	pickup.gives = Abilities.DASH
	check("...but not a full one", pickup._get_configuration_warnings().is_empty())

	var level := Level.new()
	var terrain := Terrain.new()
	level.add_child(terrain)
	terrain.owner = level
	check("a room without a Player", _warns(terrain, "no Player"))
	for thing: Node in [gate, room, pickup, level]:
		thing.free()


func _choices() -> void:
	var pickup := _new("res://world/pickup.tscn") as Pickup
	var gives: Dictionary = pickup.get_property_list().filter(func(p: Dictionary) -> bool: return p["name"] == "gives")[0]
	check("the Inspector offers everything a pickup can give", gives["hint"] == PROPERTY_HINT_ENUM and Array((gives["hint_string"] as String).split(",")) == Unlocks.all().map(func(what: StringName) -> String: return what))
	pickup.free()


func _warns(thing: Node, about: String) -> bool:
	return about in " ".join(thing.call("_get_configuration_warnings") as PackedStringArray)


func _new(scene: String) -> Node:
	return (load(scene) as PackedScene).instantiate()
