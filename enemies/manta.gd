class_name Manta
extends Creature
## Manta ray: huge and peaceful. Glides back and forth over a long stretch (`roam_distance`)
## and doesn't mind you. Grab it with a tentacle and it takes you along.
## Hurt it and it's angry for a while: it stops, rears up, and swoops at you. Too big to be
## picked up or eaten. Four tentacles stop it.

enum Mode { GLIDE, AIM, SWOOP, REST }

@export var angry_time := 9.0
@export var aim_time := 0.8  ## rears up this long, the last bit without turning any more
@export var swoop_speed := 430.0
@export var swoop_time := 0.85
@export var rest_time := 1.4
@export var max_rise := 48.0  ## doesn't swoop higher than this above its place, so it's no lift

var mode := Mode.GLIDE
var _mode_t := 0.0
var _angry_t := 0.0
var _aim := Vector2.RIGHT
var _place := Vector2.INF  # where it goes back to

@onready var _wing_far: Node2D = $Visual/WingFar
@onready var _wing_near: Node2D = $Visual/WingNear


## One arm doesn't slow it down, or you couldn't ride it.
func grip_mult() -> float:
	return 0.0 if arms_on >= arms_needed() else 1.0


func is_angry() -> bool:
	return _angry_t > 0.0


func take_hit(damage: int, dir: Vector2) -> void:
	super(damage, dir)
	_angry_t = angry_time


func _touch_hurts() -> bool:
	return mode == Mode.SWOOP and arms_on == 0


func _think(delta: float) -> void:
	if not _place.is_finite():
		_place = global_position
	_angry_t -= delta
	_mode_t -= delta * grip_mult()
	match mode:
		Mode.GLIDE:
			if is_angry() and arms_on == 0 and _mode_t <= 0.0 and _player_within(Vector2(520, 320)):
				_enter(Mode.AIM, aim_time)
		Mode.AIM:
			if _mode_t > 0.25 and is_instance_valid(_player):
				_aim = (_player.global_position - global_position).normalized()
				_dir = _player_side()
			if _mode_t <= 0.0:
				_enter(Mode.SWOOP, swoop_time)
		Mode.SWOOP:
			if _mode_t <= 0.0 or get_slide_collision_count() > 0:
				_enter(Mode.REST, rest_time)
		Mode.REST:
			if _mode_t <= 0.0:
				_enter(Mode.GLIDE, 0.6)


func _enter(next: Mode, time: float) -> void:
	mode = next
	_mode_t = time


func _swim_velocity() -> Vector2:
	match mode:
		Mode.AIM:
			return -_aim * 40.0
		Mode.SWOOP:
			var swoop := _aim * swoop_speed
			if global_position.y < _place.y - max_rise:
				swoop.y = maxf(swoop.y, 0.0)
			return swoop
		Mode.REST:
			return Vector2.ZERO
	_home = _place
	return super()


func _swim_response() -> float:
	return 14.0 if mode == Mode.SWOOP else 2.5


func _animate(delta: float) -> void:
	var ease_rate := 1.0 - exp(-7.0 * delta)
	var flap := sin(_bob_t * (2.4 if is_angry() else 1.2))
	visual.scale.x = lerpf(visual.scale.x, _dir, ease_rate)
	if absf(visual.scale.x) < 0.15:
		visual.scale.x = 0.15 * _dir
	var tilt := 0.0
	if mode == Mode.AIM:
		tilt = -0.45
	elif mode == Mode.SWOOP:
		tilt = clampf(asin(_aim.y), -0.8, 0.8)
	visual.rotation = lerp_angle(visual.rotation, tilt * _dir, ease_rate)
	visual.self_modulate = visual.self_modulate.lerp(Color(1.5, 0.75, 0.8) if is_angry() else Color.WHITE, ease_rate)
	_wing_near.scale.y = 1.0 + 0.45 * flap
	_wing_far.scale.y = 1.0 - 0.35 * flap
