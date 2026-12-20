class_name Crawler
extends CharacterBody2D
## Base enemy: patrols, turns around at walls, ledges and spikes, hurts the
## player on contact. The weight class decides how the tentacle treats it:
##   TINY   - grab it, carry it, throw it (it hurts what it hits)
##   SMALL  - grab and carry it, can't throw it
##   NORMAL - grab it, but it's heavy: lags behind, slows you, and breaks free
##            sooner by hitting you
##   LARGE  - can't be grabbed: the tentacle pulls YOU onto it and staggers it
##   HUGE   - like LARGE, but no stagger; you get i-frames as you latch on
## Edible ones can be eaten once their health drops to the eat threshold
## (the notch on the little health bar).

enum Weight { TINY, SMALL, NORMAL, LARGE, HUGE }

const KNOCK_DECEL := 1500.0
const BAR_COLOR := Color(0.9, 0.9, 0.92)
const BAR_EDIBLE_COLOR := Color(1.0, 0.45, 0.75)
const BAR_BACK_COLOR := Color(0.05, 0.05, 0.08, 0.8)

@export var weight := Weight.SMALL
@export var speed := 70.0
@export var max_health := 12
@export var gravity := 1200.0
@export var contact_damage := 1
@export var edible := true  ## can be eaten once weak enough
@export var heal_value := 1  ## masks restored when eaten
@export var ink_value := 40.0  ## ink restored when eaten (a slash hit gives 8)
@export var air_knock_up := 280.0  ## hit from the side while airborne (slash or pebble): popped up this hard

@export_group("Being held")
@export var hold_follow := 14.0  ## how readily it's dragged to the hold point (lower = heavier)
@export var hold_max_speed := 900.0
@export var holder_speed_mult := 1.0  ## how fast you can move while holding it
@export var pull_factor := 1.0  ## how far a tentacle tap yanks it (1 = all the way in)
@export var struggle_time := 1.2  ## seconds before it wriggles free
@export var break_free_damage := 0  ## hits you this hard when it breaks loose (if you're close)
@export var throw_damage := 3  ## TINY only: damage dealt (and taken) when thrown into an enemy

var health := 0
var hold_point := Vector2.ZERO  # where the tentacle is dragging us while held
var _held := false
var _thrown := false
var _stagger_t := 0.0
var _dir := -1
var _knock_t := 0.0
var _flash_t := 0.0
var _pulse := 0.0
var _bar_width := 28.0
var _bar_fill: ColorRect
var _bar_notch: ColorRect
var _bar_root: Node2D
var _bar_health := -1  # last drawn health, so the bar only redraws on change
var _bar_threshold := -1.0
var _floor_query := PhysicsRayQueryParameters2D.new()
var _hazard_query := PhysicsPointQueryParameters2D.new()
var _hit_query := PhysicsShapeQueryParameters2D.new()

@onready var visual: Polygon2D = $Visual
@onready var contact: Area2D = $ContactDamage
@onready var _body_shape: RectangleShape2D = ($CollisionShape2D as CollisionShape2D).shape as RectangleShape2D
@onready var _half: Vector2 = _body_shape.size * 0.5


func _ready() -> void:
	collision_layer = Player.LAYER_ENEMIES
	collision_mask = Player.LAYER_WORLD | Player.LAYER_ONEWAY | Player.LAYER_SLICK
	health = max_health
	_floor_query.collision_mask = Player.LAYER_WORLD | Player.LAYER_ONEWAY | Player.LAYER_SLICK
	_hazard_query.collision_mask = Player.LAYER_HAZARDS
	_hazard_query.collide_with_areas = true
	_hazard_query.collide_with_bodies = false
	_hit_query.shape = _body_shape
	_hit_query.collision_mask = Player.LAYER_ENEMIES
	_hit_query.exclude = [get_rid()]
	_bar_width = clampf(_half.x * 2.0, 20.0, 64.0)
	_build_health_bar()


func _physics_process(delta: float) -> void:
	if _held:
		# Dragged by the tentacle: no walking, no contact damage
		var to := hold_point - global_position
		velocity = (to * hold_follow).limit_length(hold_max_speed)
		move_and_slide()
	else:
		velocity.y = minf(velocity.y + gravity * delta, 900.0)
		if _thrown:
			_update_thrown()
		elif _stagger_t > 0.0:
			_stagger_t -= delta
			velocity.x = move_toward(velocity.x, 0.0, KNOCK_DECEL * delta)
		elif _knock_t > 0.0:
			_knock_t -= delta
			velocity.x = move_toward(velocity.x, 0.0, KNOCK_DECEL * delta)
		else:
			velocity.x = _dir * _walk_speed()
		move_and_slide()
		if not _thrown and _stagger_t <= 0.0:
			for body in contact.get_overlapping_bodies():
				if body is Player:
					(body as Player).take_damage(contact_damage, global_position)

	_animate(delta)
	if _flash_t > 0.0:
		_flash_t -= delta
	if _stagger_t > 0.0:
		visual.modulate = Color(0.6, 0.6, 1.4)  # dazed tint
	else:
		visual.modulate = Color(3, 3, 3) if _flash_t > 0.0 else Color.WHITE
	_update_health_bar(delta)


func take_hit(damage: int, dir: Vector2) -> void:
	health -= damage
	_flash_t = 0.08
	if health <= 0:
		_die()
		return
	if _held or weight >= Weight.LARGE:
		return  # held in place, or too big to be knocked around
	if dir.x != 0.0:
		velocity.x = dir.x * 320.0
		_knock_t = 0.15
		if not is_on_floor():
			velocity.y = minf(velocity.y, -air_knock_up)  # juggle: keep airborne enemies up
	elif dir.y < 0.0:
		velocity.y = -250.0


## Tentacle tap: slide toward `target_pos`, stopping about `gap` px short of it
## (heavier enemies only come part of the way).
func pull_toward(target_pos: Vector2, gap: float) -> void:
	var dx := target_pos.x - global_position.x
	var dist := maxf(absf(dx) - gap, 0.0) * pull_factor
	var speed_needed := sqrt(2.0 * KNOCK_DECEL * dist)  # decelerates to a stop
	velocity.x = signf(dx) * speed_needed
	velocity.y = -120.0 * pull_factor
	_knock_t = speed_needed / KNOCK_DECEL + 0.4  # stays stunned briefly: slash it!
	_flash_t = 0.08


# ---------------------------------------------------------------- weight-class API

func is_grabbable() -> bool:
	return weight <= Weight.NORMAL


func can_be_thrown() -> bool:
	return weight == Weight.TINY


## LARGE enemies get dazed when you latch onto them (no moving, no contact damage).
func stagger(duration: float) -> void:
	if weight == Weight.LARGE:
		_stagger_t = maxf(_stagger_t, duration)
		_flash_t = 0.08


func is_staggered() -> bool:
	return _stagger_t > 0.0


func half_size() -> Vector2:
	return _half


# ---------------------------------------------------------------- being held / thrown / eaten

func grab() -> void:
	_held = true
	_thrown = false
	hold_point = global_position
	_flash_t = 0.08


func release_hold() -> void:
	_held = false
	velocity = Vector2.ZERO
	_knock_t = 0.4  # dazed for a moment after being let go


## Struggled loose. Heavy ones lash out at the holder on the way.
func break_free(holder: Node2D) -> void:
	release_hold()
	if break_free_damage > 0 and holder is Player and holder.global_position.distance_to(global_position) < 90.0:
		(holder as Player).take_damage(break_free_damage, global_position)


## Being eaten: flinch on each bite.
func chomped() -> void:
	_flash_t = 0.08


func is_held() -> bool:
	return _held


func throw(launch_velocity: Vector2) -> void:
	if not can_be_thrown():
		return
	_held = false
	_thrown = true
	velocity = launch_velocity


func _update_thrown() -> void:
	# Fly until we hit another enemy (both get hurt) or settle on the floor
	_hit_query.transform = Transform2D(0.0, global_position)
	for hit in get_world_2d().direct_space_state.intersect_shape(_hit_query, 4):
		var other: Object = hit["collider"]
		if other != self and other != null and other.has_method("take_hit"):
			var dir := velocity.normalized()
			other.call("take_hit", throw_damage, dir)
			_thrown = false
			velocity = -velocity * 0.3
			take_hit(throw_damage, -dir)
			return
	if is_on_floor() and absf(velocity.x) < 60.0:
		_thrown = false
	else:
		velocity.x = move_toward(velocity.x, 0.0, 200.0 * get_physics_process_delta_time())


func can_be_eaten() -> bool:
	return edible and health <= Game.eat_threshold


## Burst into a little puff instead of just vanishing.
func _die() -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = int(clampf(_half.x, 8.0, 30.0))
	p.lifetime = 0.5
	p.spread = 180.0
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 140.0
	p.damping_min = 150.0
	p.damping_max = 250.0
	p.gravity = Vector2(0, -20)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = _half
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([visual.color, Color(visual.color, 0.0)])
	p.color_ramp = ramp
	get_parent().add_child(p)
	p.global_position = global_position
	p.emitting = true
	get_tree().create_timer(0.8).timeout.connect(p.queue_free)
	queue_free()


## Returns how many masks eating this enemy heals.
func get_eaten() -> int:
	queue_free()
	return heal_value


# ---------------------------------------------------------------- helpers

## Patrol: turn around at walls, ledges and spikes. Returns the walking speed
## and may flip _dir. Other enemy types override this (see Waddler).
func _walk_speed() -> float:
	if is_on_floor() and _blocked_ahead():
		_dir = -_dir
	return speed


## Wall, drop or hazard in the direction we're walking.
func _blocked_ahead() -> bool:
	return _wall_ahead() or not _floor_ahead() or _hazard_ahead()


## Per-frame visual flourish; nothing for the plain crawler.
func _animate(_delta: float) -> void:
	pass


func _hazard_ahead() -> bool:
	_hazard_query.position = global_position + Vector2(_dir * (_half.x + 6.0), _half.y - 4.0)
	return not get_world_2d().direct_space_state.intersect_point(_hazard_query, 1).is_empty()


func _wall_ahead() -> bool:
	return test_move(global_transform, Vector2(_dir * 2.0, 0.0))


func _floor_ahead() -> bool:
	_floor_query.from = global_position + Vector2(_dir * (_half.x + 2.0), 0.0)
	_floor_query.to = _floor_query.from + Vector2(0.0, _half.y + 6.0)
	return not get_world_2d().direct_space_state.intersect_ray(_floor_query).is_empty()


## Tiny health bar with a notch at the eat threshold. Turns pink and pulses
## once the enemy is weak enough to eat.
func _build_health_bar() -> void:
	_bar_root = Node2D.new()
	_bar_root.position = Vector2(-_bar_width * 0.5, -_half.y - 9.0)
	add_child(_bar_root)
	var back := ColorRect.new()
	back.color = BAR_BACK_COLOR
	back.position = Vector2(-1, -1)
	back.size = Vector2(_bar_width + 2.0, 5.0)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_root.add_child(back)
	_bar_fill = ColorRect.new()
	_bar_fill.size = Vector2(_bar_width, 3.0)
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_root.add_child(_bar_fill)
	_bar_notch = ColorRect.new()
	_bar_notch.color = BAR_EDIBLE_COLOR
	_bar_notch.size = Vector2(1.0, 7.0)
	_bar_notch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_root.add_child(_bar_notch)
	_bar_notch.visible = edible


func _update_health_bar(delta: float) -> void:
	var edible_now := can_be_eaten()
	if health != _bar_health or Game.eat_threshold != _bar_threshold:
		# Only resize/recolour when something changed
		_bar_health = health
		_bar_threshold = Game.eat_threshold
		_bar_fill.size.x = _bar_width * clampf(float(health) / max_health, 0.0, 1.0)
		_bar_notch.position = Vector2(_bar_width * clampf(Game.eat_threshold / max_health, 0.0, 1.0), -2.0)
		if not edible_now:
			_bar_fill.color = BAR_COLOR
			_bar_root.modulate.a = 0.45 if health >= max_health else 0.9
	if edible_now:
		_pulse += delta * 10.0
		var glow := 0.75 + 0.25 * sin(_pulse)
		_bar_fill.color = BAR_EDIBLE_COLOR * Color(glow, glow, glow)
		_bar_root.modulate.a = 1.0
