class_name Angler
extends Attacker
## Anglerfish: in the dark all you see is a little light that looks like a pearl. Come close
## and there's a mouth behind it. It never leaves its place for long.

const HIDDEN := 0.07  # how much of it you see while it waits

@export var lunge_speed := 420.0

var _seen := HIDDEN
var _aim := Vector2.RIGHT
var _place := Vector2.INF

@onready var _jaw: Node2D = $Visual/Weapon
@onready var _lure: Node2D = $Visual/Lure


func _think(delta: float) -> void:
	if not _place.is_finite():
		_place = global_position
	super(delta)
	if phase == Phase.WINDUP and _phase_len - _phase_t > tell_time and is_instance_valid(_player):
		_aim = (_player.global_position - global_position).normalized()
		_dir = _player_side()
		hitbox.position.x = _hitbox_x * _dir


func _swim_velocity() -> Vector2:
	match phase:
		Phase.WINDUP:
			return -_aim * 30.0
		Phase.STRIKE:
			return _aim * lunge_speed
		Phase.RECOVER:
			return Vector2.ZERO
	return ((_place - global_position) * 1.5).limit_length(60.0) + Vector2(0, sin(_bob_t) * 8.0)


func _swim_response() -> float:
	return 20.0 if phase == Phase.STRIKE else 4.0


func _pose(delta: float) -> void:
	visual.scale.x = _dir
	var hurt := health < max_health
	_seen = lerpf(_seen, 1.0 if phase != Phase.READY or _held else 0.35 if hurt else HIDDEN, 1.0 - exp(-9.0 * delta))
	visual.self_modulate.a = _seen
	for part: CanvasItem in visual.get_children():
		if part != _lure:
			part.self_modulate.a = _seen
	_bar_root.visible = _seen > 0.3
	_jaw.rotation = lerp_angle(_jaw.rotation, 0.75 if phase == Phase.WINDUP else -0.1 if phase == Phase.STRIKE and _progress() > 0.6 else 0.1, 1.0 - exp(-14.0 * delta))
	_lure.position = Vector2(34, -26) + Vector2(sin(_bob_t * 0.9) * 3.0, cos(_bob_t * 1.3) * 3.0)
