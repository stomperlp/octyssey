class_name Cuttlefish
extends Attacker
## Cuttlefish that takes on the color of the water: you hardly see it until it strikes.
## Flashes, then shoots out two long arms. Hit it and it's gone in a cloud of ink, to try
## again from the other side.

const HIDDEN := 0.13
const INK := Color(0.05, 0.04, 0.1, 0.85)

@export var flee_speed := 420.0
@export var cloud_time := 2.6

var _seen := HIDDEN
var _flee_t := 0.0
var _side := 1  # of you, where it likes to be

@onready var _reach_arms: Node2D = $Visual/Weapon


func _think(delta: float) -> void:
	_flee_t -= delta
	super(delta)


func _can_start_attack() -> bool:
	return _flee_t <= 0.0 and super()


func _hover_spot() -> Vector2:
	return _player.global_position + Vector2(_side * keep_distance, -8.0)


func _swim_velocity() -> Vector2:
	if _flee_t > 0.0 and is_instance_valid(_player):
		return ((_hover_spot() + Vector2(0, -60) - global_position) * 4.0).limit_length(flee_speed)
	if phase == Phase.WINDUP and _phase_len - _phase_t > tell_time and is_instance_valid(_player):
		return Vector2(0.0, clampf((_player.global_position.y - global_position.y) * 5.0, -110.0, 110.0))  # lines itself up
	return Vector2.ZERO if phase != Phase.READY else super()


func _swim_response() -> float:
	return 9.0 if _flee_t > 0.0 else 4.0


func take_hit(damage: int, dir: Vector2) -> void:
	super(damage, dir)
	if is_queued_for_deletion() or _held or can_be_eaten():
		return
	_side = -_side
	_flee_t = 1.0
	_end_strike(0.3)
	_squirt()


func _squirt() -> void:
	var cloud := Polygon2D.new()
	cloud.color = INK
	var outline := PackedVector2Array()
	for i in 18:
		outline.append(Vector2.from_angle(TAU * i / 18.0) * randf_range(46.0, 66.0))
	cloud.polygon = outline
	cloud.position = position
	cloud.scale = Vector2.ONE * 0.3
	cloud.z_index = 6
	get_parent().add_child(cloud)
	var spread := cloud.create_tween()
	spread.tween_property(cloud, "scale", Vector2.ONE * 1.25, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	spread.tween_property(cloud, "modulate:a", 0.0, cloud_time)
	spread.tween_callback(cloud.queue_free)


func _pose(delta: float) -> void:
	visual.scale.x = _dir
	var out := phase == Phase.WINDUP or phase == Phase.RECOVER or phase == Phase.STRIKE or _held
	_seen = lerpf(_seen, 1.0 if out else HIDDEN, 1.0 - exp(-7.0 * delta))
	visual.self_modulate = Color(1, 1, 1, _seen)
	if phase == Phase.WINDUP:
		visual.self_modulate = Color.from_hsv(fmod(_phase_t * 1.8, 1.0), 0.35, 1.5, _seen)
	for part: CanvasItem in visual.get_children():
		part.self_modulate.a = _seen
	_bar_root.visible = _seen > 0.4
	var reach := 0.3
	if phase == Phase.WINDUP:
		reach = lerpf(0.3, 0.12, _progress())
	elif phase == Phase.STRIKE:
		reach = 1.0
	_reach_arms.scale.x = lerpf(_reach_arms.scale.x, reach, 1.0 - exp(-40.0 * delta))
