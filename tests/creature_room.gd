class_name CreatureRoom
extends Level
## A row of bays to try out creatures and talk about them, one kind in each. Get there with
## Settings, Debug, Creature room. Whatever dies or wanders off is soon back in its place.
## The pearls you get in here stay in here.
## To add one: put it under Creatures, with a sign, and set its metadata `bay` (from x to x).

const BACK_AFTER := 3.0
const FAR_AWAY := 640.0  # from its bay: nobody's looking

var _places: Array[Dictionary] = []  # { scene, at, bay, creature, gone }
var _had_pearls := 0

@onready var _creatures: Node2D = $Creatures


func _ready() -> void:
	super()
	_had_pearls = Game.pearls
	var game := Game.games_started
	Game.leaving.connect(func() -> void:
		if Game.games_started == game:
			Game.pearls = _had_pearls)
	var back := $GateBack as Gate
	if Game.rest_level != "":
		back.target_level = Game.rest_level
		back.target_gate = Game.rest_gate
	for creature: Creature in _creatures.get_children():
		_places.append({"scene": creature.scene_file_path, "at": creature.position, "bay": creature.get_meta("bay"), "creature": creature, "gone": 0.0})


func _physics_process(delta: float) -> void:
	for place in _places:
		var bay: Vector2 = place["bay"]
		if is_instance_valid(place["creature"]):
			var creature := place["creature"] as Creature
			var x := creature.global_position.x
			if (x < bay.x or x > bay.y) and not creature.is_held() and creature.arms_on == 0 \
					and absf(creature.global_position.x - player.global_position.x) > FAR_AWAY:
				creature.queue_free()
			continue
		place["gone"] += delta
		if place["gone"] < BACK_AFTER:
			continue
		var fresh := (load(place["scene"]) as PackedScene).instantiate() as Creature
		fresh.position = place["at"]
		fresh.set_meta("bay", bay)
		_creatures.add_child(fresh)
		place["creature"] = fresh
		place["gone"] = 0.0
		Puff.pop(_creatures, fresh.position, Color(0.8, 0.9, 1.0), 12, Vector2(16, 16))
