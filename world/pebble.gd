class_name Pebble
extends RigidBody2D
## A small rock: rolls and bounces around, can be carried with the tentacle
## and thrown (press the arm holding it again), or slashed to
## knock it flying. A thrown or slashed pebble hurts the enemy it hits and shatters on it.
## It breaks weak walls (see Breakable). One that somebody else threw hurts you instead,
## until you catch it or slash it back. One that was placed in a room grows back.
## Place pebble.tscn in a level (the script alone has no shape or visuals).

const RADIUS := 6.0  # matches the circle in pebble.tscn
# In the water: thrown, it shoots off and is soon slowed down; then it sinks, swaying a
# little, at about GRAVITY / DRAG. (HoopMaker works out throws with these too.)
const DRAG := 2.2  # share of its speed lost per second
const SINK := 0.3  # share of the normal gravity
const THROW_BOOST := 1.25
const SWAY := 70.0
const MIN_HIT_SPEED := 220.0  # thrown pebbles only hurt while moving at least this fast
const SPENT_SPEED := 90.0  # one thrown at you hurts until it's slower than this
const GROW_BACK_TIME := 12.0
const LOST_AFTER := 3.0  # in spikes, where nobody can fetch it

@export var icon: Texture2D  ## shown in the hotbar when grabbed; empty = drawn from its shapes
@export var throw_damage := 2

var hold_point := Vector2.ZERO
var thrower: Node2D  # null: you
var _broken := false
var _home := Vector2.INF  # where it was placed in the room
var _held := false
var _trail: CPUParticles2D
var _sway_t := randf() * TAU
var _held_t := 0.0
var _moved := false  # it isn't where it was placed any more
var _thrown := false
var _carry_velocity := Vector2.ZERO
var _flight_velocity := Vector2.ZERO  # velocity before this step's collisions, for the hit direction


func _ready() -> void:
	collision_layer = Player.LAYER_PROPS
	collision_mask = Player.LAYER_WORLD | Player.LAYER_ONEWAY | Player.LAYER_SLICK
	if Nearby.is_placed(self):
		_home = position
	add_to_group("pebbles")
	add_to_group(Water.ADRIFT)
	add_to_group(Hitbox.GROUP)
	mass = 0.5
	gravity_scale = SINK
	linear_damp = DRAG
	_trail = Puff.trail(self)
	angular_damp = 2.0
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.2
	mat.friction = 0.8
	physics_material_override = mat
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC


func _physics_process(delta: float) -> void:
	var flow := Current.at(global_position)
	if flow != Vector2.ZERO and not _held:
		sleeping = false
		linear_velocity += flow * linear_damp * delta  # (what linear_damp takes is measured against the water)
	if _held:
		# Carried by the tentacle: follow the hold point, sliding along walls
		var before := global_position
		_held_t += delta
		var step := Water.reel(hold_point - global_position, _held_t, delta)
		for i in 3:
			var hit := move_and_collide(step)
			if hit == null:
				break
			step = hit.get_remainder().slide(hit.get_normal())
		_carry_velocity = (global_position - before) / delta
	elif _thrown:
		if linear_velocity.length() < (MIN_HIT_SPEED * 0.7 if thrower == null else SPENT_SPEED):
			_set_thrown(false)
		else:
			_flight_velocity = linear_velocity
			_hit_you()
	elif not sleeping and get_contact_count() == 0:
		_sway_t += delta * 4.0
		linear_velocity.x += sin(_sway_t) * SWAY / _heft() * delta


# ---------------------------------------------------------------- tentacle API

func grab() -> void:
	_held = true
	_moved = true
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


## Is there a new one after a while when it broke?
func grows_back() -> bool:
	return true


func can_be_eaten() -> bool:
	return false


## Move it somewhere and stop it (setting position directly gets overwritten
## by the physics engine for a free-moving rigid body).
func teleport(pos: Vector2) -> void:
	global_position = pos
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, pos))


func throw(velocity: Vector2, by: Node2D = null) -> void:
	thrower = by
	_held = false
	_moved = true
	collision_mask |= Player.LAYER_ONEWAY
	freeze = false
	linear_velocity = velocity
	angular_velocity = 12.0 * signf(velocity.x)
	_flight_velocity = velocity
	_set_thrown(true)


## How to throw one from here so that it comes down there. Too far for this speed: as far
## as it gets.
static func aim(from: Vector2, to: Vector2, speed: float) -> Vector2:
	var pull := Vector2(0, ProjectSettings.get_setting("physics/2d/default_gravity") as float * SINK)
	var slowing: float = ProjectSettings.get_setting("physics/2d/default_linear_damp") + DRAG
	for i in range(4, 60):
		var time := i * 0.02
		var launch := (to - from - pull * time / slowing) * slowing / (1.0 - exp(-slowing * time)) + pull / slowing
		if launch.length() <= speed:
			return launch
	return (to - from + Vector2(0, -40)).normalized() * speed


## Hit by a slash: flies off like a throw.
func slash_hit(launch_velocity: Vector2) -> void:
	throw(launch_velocity)


## Thrown at you by somebody.
func _hit_you() -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if thrower != null and Hitbox.of($CollisionShape2D as CollisionShape2D).hits(player) and not player.is_untouchable():
		player.take_damage(1, global_position)
		shatter()


## It fell into spikes. If you threw it there and it stays there, it breaks, so there's soon
## a new one in its old place.
func lost_in_spikes(spikes: Area2D) -> void:
	await get_tree().create_timer(LOST_AFTER, false, true).timeout
	if is_inside_tree() and _moved and not _held and _home.is_finite() and is_instance_valid(spikes) and spikes.overlaps_body(self):
		shatter()


## It breaks into bits.
func shatter() -> void:
	if _broken:
		return
	_broken = true
	_show_bits()
	if _home.is_finite() and grows_back() and not get_parent() is Nearby:  # (that one brings it back by itself)
		_grow_back()
	queue_free()


func _show_bits() -> void:
	Puff.rubble(get_parent(), global_position, ($Visual as Polygon2D).color, 7, half_size() * 0.6)


## After a while there's a new one in its place. (The timer goes with the room.)
func _grow_back() -> void:
	var room := get_parent()
	var place := _home
	var kind := load(scene_file_path) as PackedScene
	var timer := Timer.new()
	timer.one_shot = true
	timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	timer.autostart = true
	timer.wait_time = GROW_BACK_TIME
	timer.timeout.connect(func() -> void:
		var fresh := kind.instantiate() as Pebble
		fresh.position = place
		room.add_child(fresh)
		fresh._home = place
		Puff.silt(room, fresh.global_position, 5, Vector2(6, 2))
		timer.queue_free())
	room.add_child.call_deferred(timer)


## What hits right now, see Hitbox.
func hitboxes() -> Array[Hitbox]:
	if _thrown and thrower != null:
		return [Hitbox.of($CollisionShape2D as CollisionShape2D)]
	if _thrown and linear_velocity.length() >= MIN_HIT_SPEED:
		return [Hitbox.of($CollisionShape2D as CollisionShape2D, Hitbox.Kind.YOURS)]
	return []


## Something stirred the water, see Water.stir.
func nudge(push: Vector2) -> void:
	if not _held and not _thrown:
		sleeping = false
		linear_velocity += push / _heft()


## How much heavier than a pebble.
func _heft() -> float:
	return mass / 0.5


## How much harder than other things you throw it.
func throw_speed_mult() -> float:
	return THROW_BOOST


func _set_thrown(on: bool) -> void:
	_thrown = on
	_trail.emitting = on
	# While flying it collides with enemies so it can hit them. Those don't hit each other
	if on and thrower == null:
		collision_mask |= Player.LAYER_ENEMIES
	else:
		collision_mask &= ~Player.LAYER_ENEMIES


func _on_body_entered(body: Node) -> void:
	# Use the speed it hit with (the solver may already have bounced it back)
	var v := _flight_velocity if _flight_velocity.length() > linear_velocity.length() else linear_velocity
	if v.length() > 60.0 and not _held:
		Puff.silt(get_parent(), global_position + Vector2(0, half_size().y * 0.7), 4 if _heft() < 2.0 else 9, half_size() * 0.6)
	if _thrown and body is Breakable and v.length() >= MIN_HIT_SPEED:
		(body as Breakable).strike(Breakable.Kind.WEAK)
		_set_thrown.call_deferred(false)  # one throw, one hit
	elif _thrown and not _broken and body.has_method("take_hit") and v.length() >= MIN_HIT_SPEED:
		body.call("take_hit", Debug.hit(throw_damage) if thrower == null else throw_damage, v.normalized())
		shatter()
