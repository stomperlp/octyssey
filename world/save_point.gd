class_name SavePoint
extends Spot
## A hole in the wall where you can rest: the one with the golden rim and the pearl.
## Press up in front of it: you slip in, which heals you, fills up your ink and saves the
## game. You stay inside until you move. Dying or closing the game brings you back here. The pearl is bright at the one you used last,
## and dark while it's switched off.
## Drop save_point.tscn into a level, with its origin on the floor below the hole.
## To give it a look, put a texture on the Art node: the plain hole disappears.

const RIM := Color(1.0, 0.8, 0.4)

var _time := 0.0
var _flare := 0.0
var _guest: Player  # who rested here last

@onready var _glow: Node2D = $Visual/Glow
@onready var _pearl: Node2D = $Visual/Glow/Pearl
@onready var _hole: Hole = $Hole


func _ready() -> void:
	super()
	$Visual/Dot.visible = ($Visual/Art as Sprite2D).texture == null
	_hole.get_node("Visual/Dot").set("visible", false)  # we have our own


func _process(delta: float) -> void:
	_time += delta
	_flare = move_toward(_flare, 0.0, delta * 1.2)
	var bright := 0.2 if not on else (1.25 if is_yours() else 0.6) + (0.25 if _player != null else 0.0) + _flare * 1.5
	_glow.modulate = Color(bright, bright, bright)
	_pearl.visible = not _is_inside()
	_pearl.scale = Vector2.ONE * (1.0 + 0.06 * sin(_time * 2.0) + _flare * 0.6)


## The one you'll come back to.
func is_yours() -> bool:
	return Game.rest_gate == name and owner != null and Game.rest_level == owner.scene_file_path


func _is_inside() -> bool:
	return is_instance_valid(_guest) and _guest.hole() == _hole


func _use(by: Player) -> void:
	_guest = by
	by.wait_in(_hole)
	by.heal(by.max_health)
	by.add_ink(by.max_ink)
	_flare = 1.0
	Puff.pop(get_parent(), _glow.global_position, RIM, 18, Vector2(12, 12))
	match Game.save_at(self):
		OK:
			Game.said.emit("Saved")
		ERR_UNAVAILABLE:
			Game.said.emit("Rested (not saved: this room was started on its own)")
		var err:
			Game.said.emit("Couldn't save! (%s)" % error_string(err))
