class_name Lancer
extends Attacker
## Swordfish that swims through the air. Takes aim at you (the thin line is the
## path it will take), draws back, and charges along that line in any direction.
## The moment its lance glints the aim is locked: move off the line.
## Charging into the ground or a wall knocks it silly.
## Answer: sidestep or jump once it glints, bait it into the floor or a wall, or
## block it with the shield.

const STREAK_COLOR := Color(0.75, 0.9, 1.0, 0.5)
const LINE_COLOR := Color(0.75, 0.9, 1.0, 0.22)
const LOCKED_COLOR := Color(1.0, 0.9, 0.5, 0.6)
const HEAD_ON := 0.45  # hitting a surface at a flatter angle than this it slides along instead of crashing

@export var charge_speed := 600.0
@export var draw_back_speed := 55.0  ## backs up this fast during the windup
@export var crash_stun := 1.3  ## recovery after hitting a wall or the ground
@export var turn_speed := 5.0  ## how fast it can follow you while taking aim (radians per second)

var _aim := Vector2.RIGHT
var _tilt := 0.0  # which way it points, smoothed
var _crashed := false
var _skid := 0.0
var _streak: Polygon2D
var _line: Line2D


func _ready() -> void:
	super()
	_streak = Polygon2D.new()
	_streak.color = STREAK_COLOR
	_streak.polygon = PackedVector2Array([Vector2(-10, -11), Vector2(-10, 11), Vector2(-95, 3), Vector2(-120, 0), Vector2(-95, -5)])
	_streak.show_behind_parent = true
	_streak.visible = false
	visual.add_child(_streak)
	_line = Line2D.new()
	_line.width = 2.0
	_line.visible = false
	add_child(_line)


## The aim is locked for the last bit of the windup, from the glint on.
func is_locked() -> bool:
	return phase == Phase.STRIKE or (phase == Phase.WINDUP and _phase_len - _phase_t <= tell_time)


func _think(delta: float) -> void:
	super(delta)
	if phase == Phase.WINDUP and not is_locked() and is_instance_valid(_player):
		var turn := _aim.angle_to(_player.global_position - global_position)
		var most := turn_speed * grip_mult() * delta
		_aim = _aim.rotated(clampf(turn, -most, most))
		if absf(_aim.x) > 0.05:
			_dir = 1 if _aim.x > 0.0 else -1


func _enter(new_phase: Phase, length: float) -> void:
	super(new_phase, length)
	if new_phase == Phase.WINDUP:
		_aim = (_player.global_position - global_position).normalized()
	_point_hitbox()


func _point_hitbox() -> void:
	hitbox.position = _aim * _hitbox_x
	hitbox.rotation = _aim.angle()


func _swim_velocity() -> Vector2:
	match phase:
		Phase.WINDUP:
			return Vector2.ZERO if is_locked() else -_aim * draw_back_speed
		Phase.STRIKE:
			var hit := KinematicCollision2D.new()
			if test_move(global_transform, _aim * 3.0, hit) and hit.get_normal().dot(_aim) < -0.01:
				if hit.get_normal().dot(_aim) < -HEAD_ON:
					_crash()
					return Vector2.ZERO
				_aim = _aim.slide(hit.get_normal()).normalized()  # skims along it
				_point_hitbox()
			_skid = charge_speed * 0.45
			return _aim * charge_speed
		Phase.RECOVER:
			_skid = move_toward(_skid, 0.0, 700.0 * get_physics_process_delta_time())
			return Vector2.ZERO if _crashed else _aim * _skid
	return super()


func _swim_response() -> float:
	return 1000.0 if phase == Phase.STRIKE or _crashed else 7.0


## Off to your side and above you, so a dive that misses ends in the ground.
func _hover_spot() -> Vector2:
	return _player.global_position + Vector2(-_player_side() * keep_distance, -95.0)


func _on_strike() -> void:
	_crashed = false


func interrupt() -> void:
	_crashed = false
	_skid = 0.0
	super()


## Hitting the shield is as good as hitting a wall.
func blocked(shield_pos: Vector2) -> void:
	_skid = 0.0
	super(shield_pos)


func _crash() -> void:
	_crashed = true
	_skid = 0.0
	_end_strike(crash_stun)
	if is_instance_valid(_player) and _player.global_position.distance_to(global_position) < 500.0:
		_player.shake(5.0)


func _pose(delta: float) -> void:
	var squash := Vector2.ONE
	var ease_rate := minf(1.0, 14.0 * delta)
	var tilt := 0.0
	var lean := 0.0
	match phase:
		Phase.WINDUP:
			var pull := ease(minf(_progress() / 0.6, 1.0), 0.4)
			squash = Vector2(1.0 - 0.24 * pull, 1.0 + 0.16 * pull)  # coiled like a spring
			weapon.rotation = lerpf(-0.5, 0.0, pull)  # lance comes down level: that's the line it'll take
			lean = -5.0 * pull + sin(_phase_t * 80.0) * 1.8 * _progress()
		Phase.STRIKE:
			squash = Vector2(1.28, 0.82)
			weapon.rotation = 0.0
		Phase.RECOVER:
			var back := smoothstep(0.7, 1.0, _progress())
			if _crashed:
				tilt = sin(_phase_t * 11.0) * 0.16 * (1.0 - back)
				squash = Vector2(lerpf(0.7, 1.0, minf(_phase_t / 0.18, 1.0)), 1.0)
			else:
				squash = Vector2(1.0, 0.9 + sin(_phase_t * 16.0) * 0.04)
			# Droops while it's tired; after a crash it's stuck in the wall
			weapon.rotation = lerpf(-tilt if _crashed else 0.3, -0.5, back)
		_:
			weapon.rotation = lerpf(weapon.rotation, -0.5 + sin(_bob_t * 2.0) * 0.05, ease_rate)
	# Points along its aim from the windup until it has recovered
	var pointing := 0.0
	if not _held and (is_attacking() or (phase == Phase.RECOVER and _progress() < 0.7)):
		pointing = _aim.angle() if _dir > 0 else (-_aim).angle()
	_tilt = lerp_angle(_tilt, pointing, 1.0 if phase == Phase.STRIKE else ease_rate)
	visual.scale = Vector2(squash.x * _dir, squash.y)
	visual.position = Vector2(lean * _dir, 0.0).rotated(_tilt)
	visual.rotation = _tilt + tilt
	_streak.visible = phase == Phase.STRIKE
	_streak.scale.x = minf(_phase_t / 0.1, 1.0)
	_line.visible = phase == Phase.WINDUP
	if _line.visible:
		var locked := is_locked()
		var length := charge_speed * strike_time
		_sight_query.from = global_position
		_sight_query.to = global_position + _aim * length
		var wall := get_world_2d().direct_space_state.intersect_ray(_sight_query)
		if not wall.is_empty():
			length = maxf(global_position.distance_to(wall["position"]), 50.0)
		_line.points = PackedVector2Array([_aim * 50.0, _aim * lerpf(50.0, length, ease(minf(_progress() * 2.0, 1.0), 0.4))])
		_line.default_color = LOCKED_COLOR if locked else LINE_COLOR
		_line.width = 3.0 if locked else 2.0
