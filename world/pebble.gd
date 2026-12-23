class_name Pebble
extends RigidBody2D
## A small rock: rolls and bounces around, can be carried with the tentacle
## and thrown (press the arm holding it again), or slashed to
## knock it flying. A thrown or slashed pebble hurts enemies it hits, and breaks weak
## walls (see Breakable).
## Place pebble.tscn in a level (the script alone has no shape or visuals).

const RADIUS := 6.0  # matches the circle in pebble.tscn
# In the water: thrown, it shoots off and is soon slowed down; then it sinks, swaying a
# little, at about GRAVITY / DRAG. (HoopMaker works out throws with these too.)
const DRAG := 2.2  # share of its speed lost per second
const SINK := 0.3  # share of the normal gravity
const THROW_BOOST := 1.25
const SWAY := 70.0
const SILT := Color(0.55, 0.6, 0.62, 0.5)
const MIN_HIT_SPEED := 220.0  # thrown pebbles only hurt while moving at least this fast

@export var icon: Texture2D  ## shown in the hotbar when grabbed; empty = drawn from its shapes
@export var throw_damage := 2

var hold_point := Vector2.ZERO
var _held := false
var _trail: CPUParticles2D
var _sway_t := randf() * TAU
var _held_t := 0.0
var _thrown := false
var _carry_velocity := Vector2.ZERO
var _flight_velocity := Vector2.ZERO  # velocity before this step's collisions, for the hit direction


func _ready() -> void:
	collision_layer = Player.LAYER_PROPS
	collision_mask = Player.LAYER_WORLD | Player.LAYER_ONEWAY | Player.LAYER_SLICK
	add_to_group("pebbles")
	add_to_group(Hitbox.GROUP)
	mass = 0.5
	gravity_scale = SINK
	linear_damp = DRAG
	_trail = _new_trail()
	angular_damp = 2.0
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.3
	mat.friction = 0.8
	physics_material_override = mat
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC


func _physics_process(delta: float) -> void:
	if _held:
		# Carried by the tentacle: follow the hold point, sliding along walls
		var before := global_position
		var to := hold_point - global_position
		_held_t += delta
		var pull := lerpf(0.15, 1.0, smoothstep(0.0, 1.0, _held_t / 0.15))  # a tug, then it swings in
		var step := (to * minf(1.0, 16.0 * delta) * pull).limit_length(900.0 * delta)
		for i in 3:
			var hit := move_and_collide(step)
			if hit == null:
				break
			step = hit.get_remainder().slide(hit.get_normal())
		_carry_velocity = (global_position - before) / delta
	elif _thrown:
		if linear_velocity.length() < MIN_HIT_SPEED * 0.7:
			_set_thrown(false)
		else:
			_flight_velocity = linear_velocity
	elif not sleeping and get_contact_count() == 0:
		_sway_t += delta * 4.0
		linear_velocity.x += sin(_sway_t) * SWAY * delta


func _new_trail() -> CPUParticles2D:
	var trail := CPUParticles2D.new()
	Puff.style_bubbles(trail)
	trail.amount = 14
	trail.lifetime = 0.8
	trail.local_coords = false
	trail.emitting = false
	add_child(trail)
	return trail


# ---------------------------------------------------------------- tentacle API

func grab() -> void:
	_held = true
	collision_mask &= ~Player.LAYER_ONEWAY  # carried things don't snag on planks
	_held_t = 0.0
	_set_thrown(false)
	freeze = true
	# Godot puts a re-frozen body back where it was last frozen (where it was last
	# thrown from) unless it's told where it is now
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, global_transform)
	hold_point = global_position


## Let go: it keeps the momentum it had while being carried.
func release_hold() -> void:
	_held = false
	collision_mask |= Player.LAYER_ONEWAY
	_come_loose.call_deferred()  # we can be dropped from inside a physics callback (hitting spikes)


func _come_loose() -> void:
	if not _held:  # (another arm may have caught it by now)
		freeze = false
		linear_velocity = _carry_velocity * 0.8


func is_held() -> bool:
	return _held


## Thrown or slashed, and still going?
func is_flying() -> bool:
	return _thrown


func half_size() -> Vector2:
	return Vector2(RADIUS, RADIUS)


func drawn_rect(_side := 0) -> Rect2:
	return Rect2(-RADIUS, -RADIUS, RADIUS * 2.0, RADIUS * 2.0)


func can_be_eaten() -> bool:
	return false


## Move it somewhere and stop it (setting position directly gets overwritten
## by the physics engine for a free-moving rigid body).
func teleport(pos: Vector2) -> void:
	global_position = pos
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, pos))


func throw(velocity: Vector2) -> void:
	_held = false
	collision_mask |= Player.LAYER_ONEWAY
	freeze = false
	linear_velocity = velocity
	angular_velocity = 12.0 * signf(velocity.x)
	_flight_velocity = velocity
	_set_thrown(true)


## Hit by a slash: flies off like a throw.
func slash_hit(launch_velocity: Vector2) -> void:
	throw(launch_velocity)


## What hits right now, see Hitbox. (One that Radula threw is hers.)
func hitboxes() -> Array[Hitbox]:
	if _thrown and linear_velocity.length() >= MIN_HIT_SPEED:
		return [Hitbox.of($CollisionShape2D as CollisionShape2D, Hitbox.Kind.YOURS)]
	return []


## How much harder than other things you throw it.
func throw_speed_mult() -> float:
	return THROW_BOOST


func _set_thrown(on: bool) -> void:
	_thrown = on
	_trail.emitting = on
	# While flying it collides with enemies so it can hit them
	if on:
		collision_mask |= Player.LAYER_ENEMIES
	else:
		collision_mask &= ~Player.LAYER_ENEMIES


func _on_body_entered(body: Node) -> void:
	# Use the speed it hit with (the solver may already have bounced it back)
	var v := _flight_velocity if _flight_velocity.length() > linear_velocity.length() else linear_velocity
	if v.length() > 60.0 and not _held:
		Puff.pop(get_parent(), global_position, SILT, 4, half_size() * 0.5)
	if _thrown and body is Breakable and v.length() >= MIN_HIT_SPEED:
		(body as Breakable).strike(Breakable.Kind.WEAK)
		_set_thrown.call_deferred(false)  # one throw, one hit
	elif _thrown and body.has_method("take_hit") and v.length() >= MIN_HIT_SPEED:
		body.call("take_hit", throw_damage, v.normalized())
		linear_velocity *= -0.3  # bounce off
		_set_thrown(false)
