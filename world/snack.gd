class_name Snack
extends StaticBody2D
## A little background critter (plankton cluster). Harmless and not solid:
## snatch it with the tentacle (a tap is enough) and eat it for a bit of ink.
## Grows back after a while.

const COLOR := Color(0.9, 0.82, 0.45)
const GRAB_RADIUS := 14.0

@export var ink_value := 15.0
@export var heal_value := 0
@export var respawn_time := 12.0

var hold_point := Vector2.ZERO
var _held := false
var _home := Vector2.ZERO
var _bob := 0.0
var _visual: Node2D
var _shape: CollisionShape2D


func _ready() -> void:
	collision_layer = Player.LAYER_SNACKS
	collision_mask = 0
	z_index = -1  # drawn behind the octopus: it's background
	_home = position
	_bob = randf() * TAU
	_shape = CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = GRAB_RADIUS
	_shape.shape = circle
	add_child(_shape)
	_visual = Node2D.new()
	_visual.modulate = Color(1, 1, 1, 0.85)
	add_child(_visual)
	for offset: Vector2 in [Vector2(-4, 1), Vector2(3, -2), Vector2(1, 4)]:
		var blob := Polygon2D.new()
		blob.color = COLOR
		blob.position = offset
		var points := PackedVector2Array()
		for i in 8:
			points.append(Vector2.from_angle(TAU * i / 8.0) * 3.5)
		blob.polygon = points
		_visual.add_child(blob)


func _physics_process(delta: float) -> void:
	if _held:
		global_position = global_position.move_toward(hold_point, 700.0 * delta)
	else:
		_bob += delta * 2.0
		_visual.position.y = sin(_bob) * 2.0


func grab() -> void:
	_held = true
	hold_point = global_position


func release_hold() -> void:
	_held = false
	position = _home


func is_held() -> bool:
	return _held


func can_be_eaten() -> bool:
	return true


## Returns masks healed (none); the player reads ink_value. Hides until it grows back.
func get_eaten() -> int:
	_held = false
	position = _home
	visible = false
	collision_layer = 0  # immediately undetectable, so it can't be eaten twice in one frame
	set_physics_process(false)
	get_tree().create_timer(respawn_time).timeout.connect(_respawn)
	return heal_value


func _respawn() -> void:
	visible = true
	collision_layer = Player.LAYER_SNACKS
	set_physics_process(true)
