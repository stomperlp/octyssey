class_name Creature
extends CharacterBody2D
## Base enemy: patrols, turns around at walls, ledges and spikes, hurts the
## player on contact. The weight class decides how many bare tentacles it takes
## to pick it up (then it can be carried, eaten once weak, or thrown):
##   TINY, SMALL - one
##   NORMAL      - two, and it's heavy: lags behind, slows you, and hits you as it
##                 breaks free
##   LARGE       - three. The first pulls YOU onto it and staggers it.
##   HUGE        - never, but the first pulls you onto it (with i-frames) and four
##                 stun it completely
## With fewer arms than that it's only slowed: the more arms, the slower.
## The healthier it is, the more it fights being held (see fight()): it squirms,
## doesn't fly as far or hit as hard when thrown, lands on its feet, and for a
## moment after getting loose tentacles slip off it. Weaken it first.
## Ones that float (see `floats`) swim through the air instead of walking: hits
## push them any which way, throws carry straight on, and nothing makes them fall.
## Killed instead of eaten, it leaves a few snacks behind. The ones that put up a fight have
## pearls on them, eaten or not (see `pearls`).
## Edible ones can be eaten once their health drops to the eat threshold
## (the notch on the little health bar).

enum Weight { TINY, SMALL, NORMAL, LARGE, HUGE }

const GET_GOING := 14.0  # how readily it walks on after a knock
# Per weight class, TINY to HUGE
const ARMS_NEEDED: Array[int] = [1, 1, 2, 3, 4]
const THROW_SPEED: Array[float] = [1.0, 0.85, 0.65, 0.5, 0.0]  # share of the player's throw speed
const THROW_CHARGE: Array[float] = [0.0, 0.3, 0.45, 0.6, 0.0]  # seconds to wind up for a full throw. Tiny ones are as light as a pebble
const SNACKS_DROPPED: Array[int] = [1, 2, 3, 5, 8]
const THROW_FLIGHT := 0.25  # a flat throw flies straight this long before it drops
const LANDING_DAZE := 0.45
const FOUGHT_THROW := 0.55  # share of a throw's speed and damage left against one that fights it with all it has
const WARY_COLOR := Color(1.35, 0.95, 0.6)
const DROPPED_SNACK_INK := 10.0
const SNACK_PATH := "res://world/snack.tscn"
const BAR_COLOR := Color(0.9, 0.9, 0.92)
const BAR_EDIBLE_COLOR := Color(1.0, 0.45, 0.75)
const BAR_BACK_COLOR := Color(0.05, 0.05, 0.08, 0.8)

@export var icon: Texture2D  ## shown in the hotbar when grabbed; empty = drawn from its shapes
@export var weight := Weight.SMALL  ## how many tentacles it takes to hold it
@export var speed := 70.0  ## how fast it walks
@export var max_health := 12  ## your slash takes 4
@export var gravity := 700.0  ## how quickly it gets to its sinking speed (see Water)
@export var contact_damage := 1  ## hearts you lose when you touch it
@export var edible := true  ## can be eaten once weak enough
@export var heal_value := 1  ## masks restored when eaten
@export var ink_value := 40.0  ## ink restored when eaten (a slash that hits gives 4)
@export var pearls := Vector2i.ZERO  ## it drops this many, from x to y. For those that are a challenge
@export var air_knock_up := 280.0  ## hit from the side while airborne (slash or pebble): popped up this hard

@export_group("Floating")
@export var floats := false  ## swims through the air instead of walking
@export var hover_height := 80.0  ## stays at least this far above the ground
@export var roam_distance := 90.0  ## drifts this far to either side of where it was placed
@export_range(0.0, 1.0, 0.05) var lift := 0.0  ## carry it and you sink slower (1 = as slow as it gets)

@export_group("Being held")
@export var hold_follow := 14.0  ## how readily it's dragged to the hold point (lower = heavier)
@export var hold_max_speed := 900.0
@export var holder_speed_mult := 1.0  ## how fast you can move while holding it
@export var rideable := false  ## too big to carry: you can hang on to it for as long as you like
@export_range(0.0, 1.0, 0.05) var resist := 1.0  ## how hard it fights being held at full health (0 = not at all)
@export var struggle_time := 1.2  ## seconds before it wriggles free at full health; weaker ones take longer
@export var wary_time := 1.4  ## after getting loose at full health, tentacles slip off it for this long
@export var break_free_damage := 0  ## hits you this hard when it breaks loose (if you're close)
@export var throw_damage := 3  ## damage taken when thrown into another enemy; the other one takes this plus 2 per weight class

var health := 0
var hold_point := Vector2.ZERO  # where the tentacle is dragging us while held
var arms_on := 0  # how many of the player's tentacles are on us
var _held := false
var _held_t := 0.0
var _wary_t := 0.0
var _shrug_t := 0.0  # just shook a tentacle off
var _squirm := 0.0
var _home := Vector2.INF  # floating: where it hangs around
var _bob_t := randf() * TAU
var _thrown := false
var _flight_t := 0.0
var _stagger_t := 0.0
var _dir := -1
var _knock_t := 0.0
var _flash_t := 0.0
var _pulse := 0.0
var _bar_width := 28.0
var _bar_fill: ColorRect
var _bar_notch: ColorRect
var _bar_root: Node2D
var _player: Player
var _arm_pips: Array[ColorRect] = []
var _bar_health := -1  # last drawn health, so the bar only redraws on change
var _bar_threshold := -1.0
var _floor_query := PhysicsRayQueryParameters2D.new()
var _hazard_query := PhysicsPointQueryParameters2D.new()
var _hit_query := PhysicsShapeQueryParameters2D.new()
var _sight_query := PhysicsRayQueryParameters2D.new()

@onready var visual: Polygon2D = $Visual
@onready var _contact_shape: CollisionShape2D = $ContactDamage/CollisionShape2D
@onready var _body_shape: RectangleShape2D = ($CollisionShape2D as CollisionShape2D).shape as RectangleShape2D
@onready var _half: Vector2 = _body_shape.size * 0.5


func _ready() -> void:
	add_to_group("enemies")
	add_to_group(Hitbox.GROUP)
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
	_sight_query.collision_mask = Player.SOLID
	_bar_width = clampf(_half.x * 2.0, 20.0, 64.0)
	_build_health_bar()
	($ContactDamage as Area2D).monitoring = false  # only its shape is used, see _touch
	if floats:
		motion_mode = CharacterBody2D.MOTION_MODE_FLOATING


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
	_think(delta)
	_wary_t -= delta
	_shrug_t -= delta
	if _held:
		# Dragged by the tentacle: no walking, no contact damage
		# At first just a tug, then it swings in
		_held_t += delta
		var pull := lerpf(0.15, 1.0, smoothstep(0.0, 1.0, _held_t / 0.18))
		var to := hold_point - global_position
		velocity = (to * hold_follow * pull).limit_length(hold_max_speed) + _squirming(delta)
		move_and_slide()
	elif floats:
		_float(delta)
	else:
		_on_foot(delta)
	_touch()
	_animate(delta)
	_animate_squirm(delta)
	if _flash_t > 0.0:
		_flash_t -= delta
	if _stagger_t > 0.0:
		visual.modulate = Color(0.6, 0.6, 1.4)  # dazed tint
	elif arms_on > 0 and not _held and _flash_t <= 0.0:
		visual.modulate = Color.WHITE.lerp(Color(0.6, 0.6, 1.4), 1.0 - grip_mult())  # the more arms, the dazier
	elif is_wary() and _flash_t <= 0.0:
		visual.modulate = WARY_COLOR
	else:
		visual.modulate = Color(3, 3, 3) if _flash_t > 0.0 else Color.WHITE
	_update_health_bar(delta)


## Everything it does on the ground, or on its way down to it.
func _on_foot(delta: float) -> void:
	_flight_t -= delta
	if _flight_t <= 0.0:
		velocity.y = Water.sink(velocity.y, Water.ENEMY_SINK[weight], gravity, delta)
	if _thrown:
		_update_thrown()
	elif _stagger_t > 0.0:
		_stagger_t -= delta
		velocity.x = Water.ease_to(velocity.x, 0.0, _shoved_drag(), delta)
	elif _knock_t > 0.0:
		_knock_t -= delta
		velocity.x = Water.ease_to(velocity.x, 0.0, _shoved_drag(), delta)
	else:
		_knock_t -= delta
		_walk(_dir * _walk_speed() * grip_mult(), delta)
	Water.move_with(self, Current.at(global_position))


## Walks at this speed. Just knocked about, it takes a moment to get going again, and in
## mid-water it mostly keeps drifting.
func _walk(speed_now: float, delta: float) -> void:
	if not is_on_floor():
		velocity.x = Water.ease_to(velocity.x, speed_now, Water.KNOCKED_DRAG, delta)
	elif _knock_t > -0.3:
		velocity.x = Water.ease_to(velocity.x, speed_now, GET_GOING, delta)
	else:
		velocity.x = speed_now


func _shoved_drag() -> float:
	return Water.SHOVED_DRAG if is_on_floor() else Water.KNOCKED_DRAG


func take_hit(damage: int, dir: Vector2) -> void:
	if is_queued_for_deletion():
		return  # something else got it in the same moment
	health -= damage
	_flash_t = 0.12
	Puff.pop(get_parent(), global_position, visual.color, 6, _half * 0.6)  # so you see it did something
	if health <= 0:
		_die()
		return
	if _held or weight >= Weight.LARGE:
		return  # held in place, or too big to be knocked around
	if floats:
		velocity = dir * 300.0
		_knock_t = 0.2
		return
	if dir.x != 0.0:
		velocity.x = dir.x * 320.0
		_knock_t = 0.15
	if absf(dir.x) >= 0.5:
		if not is_on_floor():
			velocity.y = minf(velocity.y, -air_knock_up) + minf(dir.y, 0.0) * 120.0  # juggle: keep airborne enemies up
	elif dir.y < 0.0:
		velocity.y = -250.0


# ---------------------------------------------------------------- floating

func _float(delta: float) -> void:
	if not _home.is_finite():
		_home = global_position
	_bob_t += delta * 2.2
	if _thrown:
		_update_thrown()
	elif _stagger_t > 0.0:
		_stagger_t -= delta
		velocity = Water.drag(velocity, Water.SHOVED_DRAG, delta)
	elif _knock_t > 0.0:
		_knock_t -= delta
		velocity = Water.drag(velocity, Water.DRIFT_DRAG * 1.5, delta)
	else:
		velocity = velocity.lerp(_swim_velocity() * grip_mult(), 1.0 - exp(-_swim_response() * delta))
	Water.move_with(self, Current.at(global_position))


## Where it swims: back and forth around its home, bobbing. Attackers override this.
func _swim_velocity() -> Vector2:
	var from_home := global_position.x - _home.x
	if absf(from_home) > roam_distance:
		_dir = -int(signf(from_home))
	elif _wall_ahead():
		_dir = -_dir
	return Vector2(_dir * speed, clampf((_home.y - global_position.y) * 2.0, -speed, speed) + _bob())


## How quickly it gets up to that speed (higher = snappier).
func _swim_response() -> float:
	return 5.0


## Bobs up and down, and keeps off the ground.
func _bob() -> float:
	_floor_query.from = global_position
	_floor_query.to = global_position + Vector2(0.0, hover_height)
	var ground := get_world_2d().direct_space_state.intersect_ray(_floor_query)
	var up := 0.0
	if not ground.is_empty():
		up = hover_height - global_position.distance_to(ground["position"])
	return sin(_bob_t) * 14.0 - minf(up * 2.5, 90.0)


# ---------------------------------------------------------------- weight-class API

func arms_needed() -> int:
	return ARMS_NEEDED[weight]


## The player has this many tentacles on us now.
func set_arms(count: int) -> void:
	arms_on = count
	_refresh_arm_pips()


func is_pinned() -> bool:
	return arms_on >= arms_needed()


func can_be_carried() -> bool:
	return weight <= Weight.LARGE


## How fast we can still act with the player's arms on us: 1 free, 0 stunned.
func grip_mult() -> float:
	return clampf(1.0 - float(arms_on) / arms_needed(), 0.0, 1.0)


func throw_speed_mult() -> float:
	return THROW_SPEED[weight] * _fought(1.0)


func throw_charge_time() -> float:
	return THROW_CHARGE[weight]


## The player's shield stopped our hit: bounce off (unless we're too big to budge).
func blocked(shield_pos: Vector2) -> void:
	_flash_t = 0.08
	if weight >= Weight.LARGE:
		return
	var away := 1.0 if global_position.x >= shield_pos.x else -1.0
	velocity.x = away * 260.0
	if floats:
		velocity = (global_position - shield_pos).normalized() * 260.0
	_knock_t = 0.35
	_dir = int(away)


## LARGE enemies get dazed when you latch onto them (no moving, no contact damage).
func stagger(duration: float) -> void:
	if weight == Weight.LARGE and not is_wary():
		_stagger_t = maxf(_stagger_t, duration)
		_flash_t = 0.08


func is_staggered() -> bool:
	return _stagger_t > 0.0


func half_size() -> Vector2:
	return _half


func face(dir: int) -> void:
	_dir = dir


## The box around everything we draw, weapons included. `side` pretends we face
## left (-1) or right (1); 0 is the way we face now.
func drawn_rect(side := 0) -> Rect2:
	var xform := visual.transform
	if side != 0 and has_node("Visual/Weapon"):
		xform = Transform2D(visual.rotation, Vector2(absf(visual.scale.x) * side, visual.scale.y), 0.0, visual.position)
	var rect := xform * _polygon_box(visual)
	for part in visual.get_children():
		if part is Polygon2D:
			rect = rect.merge(xform * (part as Polygon2D).transform * _polygon_box(part))
	return rect


func _polygon_box(shape: Polygon2D) -> Rect2:
	var box := Rect2(shape.polygon[0], Vector2.ZERO)
	for point in shape.polygon:
		box = box.expand(point)
	return box


# ---------------------------------------------------------------- being held / thrown / eaten

func grab() -> void:
	_held = true
	collision_mask &= ~Player.LAYER_ONEWAY  # carried things don't snag on planks
	_held_t = 0.0
	_thrown = false
	hold_point = global_position
	_flash_t = 0.08


func release_hold() -> void:
	if not _held:
		return  # it broke free by itself, and is on its way already
	_held = false
	collision_mask |= Player.LAYER_ONEWAY
	velocity = velocity.limit_length(200.0) * 0.6  # drifts on a little
	_knock_t = 0.4  # dazed for a moment after being let go
	get_wary()


## Struggled loose. Heavy ones lash out at the holder on the way.
func break_free(holder: Node2D) -> void:
	release_hold()
	if weight <= Weight.SMALL:
		# Hops clear, so it isn't right on top of you
		velocity = Vector2(170.0 if global_position.x >= holder.global_position.x else -170.0, -190.0)
	if break_free_damage > 0 and holder is Player and holder.global_position.distance_to(global_position) < 90.0:
		(holder as Player).take_damage(break_free_damage, global_position, self)


## Being eaten: flinch on each bite.
func chomped() -> void:
	_flash_t = 0.08


func is_held() -> bool:
	return _held


func throw(launch_velocity: Vector2) -> void:
	set_arms(0)
	get_wary()
	_held = false
	collision_mask |= Player.LAYER_ONEWAY
	_thrown = true
	_flight_t = 0.0
	if not floats and absf(launch_velocity.y) < absf(launch_velocity.x) * 0.5:
		# Level throw: skim above the floor, then drop
		_flight_t = THROW_FLIGHT
		launch_velocity.y = -30.0
	velocity = launch_velocity


func _update_thrown() -> void:
	# Fly until we hit another enemy (both get hurt) or land
	_hit_query.transform = Transform2D(0.0, global_position)
	for hit in get_world_2d().direct_space_state.intersect_shape(_hit_query, 4):
		var other: Object = hit["collider"]
		if other.has_method("take_hit") and not other.is_queued_for_deletion() and not (other is Creature and other.is_held()):
			var dir := velocity.normalized()
			var fought := _fought(1.0)
			other.call("take_hit", maxi(1, roundi((throw_damage + 2 * weight) * fought)), dir)
			_thrown = false
			_flight_t = 0.0
			velocity = -velocity * 0.3
			take_hit(maxi(1, roundi(throw_damage * fought)), -dir)
			return
	if floats:
		# Coasts to a stop, or bumps into something
		velocity = Water.drag(velocity, Water.DRIFT_DRAG, get_physics_process_delta_time())
		if velocity.length() < 130.0 or get_slide_collision_count() > 0:
			_thrown = false
			_knock_t = LANDING_DAZE * _fought(0.4)
	elif is_on_floor() and velocity.y >= 0.0:
		# Thud: stays where it lands, dazed for a moment
		_thrown = false
		_flight_t = 0.0
		_knock_t = LANDING_DAZE * _fought(0.4)  # (or lands on its feet)
		velocity.x *= 0.25
	else:
		velocity.x = Water.ease_to(velocity.x, 0.0, Water.GLIDE_DRAG, get_physics_process_delta_time())


## How hard it fights being held: `resist` at full health, down to 0 once it's
## weak enough to eat.
func fight() -> float:
	if can_be_eaten():
		return 0.0
	var weak := Game.eat_threshold if edible else 0.0
	return resist * lerpf(0.3, 1.0, clampf(inverse_lerp(weak, maxf(max_health, weak + 1.0), health), 0.0, 1.0))


## 1 for one that doesn't fight, down to FOUGHT_THROW (or `least`, if lower) for
## one that does with all it has.
func _fought(least: float) -> float:
	return lerpf(1.0, minf(least, FOUGHT_THROW), fight())


## How long you can hold on to it.
func hold_limit() -> float:
	return struggle_time * lerpf(2.0, 1.0, fight() / maxf(resist, 0.01))


## Got loose: on its guard for a moment.
func get_wary() -> void:
	_wary_t = wary_time * fight()


## Tentacles slip off it right now. Never once it's weak enough to eat.
func is_wary() -> bool:
	return _wary_t > 0.0 and not can_be_eaten() and not _held


## A tentacle just slipped off.
func shrug_off() -> void:
	_shrug_t = 0.25


## Thrashing about in your grip, wilder the closer it is to getting loose.
func _squirming(delta: float) -> Vector2:
	var fury := fight() * lerpf(0.5, 1.0, clampf(_held_t / hold_limit(), 0.0, 1.0))
	_squirm += delta * lerpf(11.0, 21.0, fury)
	return Vector2(cos(_squirm), sin(_squirm * 1.63)) * 150.0 * fury


func _animate_squirm(delta: float) -> void:
	var skewed := 0.0
	if _held and fight() > 0.0:
		skewed = sin(_squirm * 1.3) * 0.55 * fight() * lerpf(0.5, 1.0, clampf(_held_t / hold_limit(), 0.0, 1.0))
	elif _shrug_t > 0.0:
		skewed = sin(_shrug_t * 50.0) * 0.5
	elif is_wary():
		skewed = sin(_wary_t * 38.0) * 0.1  # bristling
	visual.skew = lerpf(visual.skew, skewed, minf(1.0, 30.0 * delta))


func can_be_eaten() -> bool:
	return edible and health <= Game.eat_threshold


## Burst into a little puff instead of just vanishing.
func _die() -> void:
	Puff.pop(get_parent(), global_position, visual.color, int(clampf(_half.x, 8.0, 30.0)), _half)
	_drop_snacks()
	_drop_pearls()
	queue_free()


## What's left for whoever didn't eat us: less than a meal, but free to pick up.
func _drop_snacks() -> void:
	scatter_snacks(get_parent(), position, SNACKS_DROPPED[weight])


func _drop_pearls() -> void:
	var count := randi_range(pearls.x, pearls.y)
	if count > 0:
		Pearls.drop(get_parent(), position, count)


## (The eel drops some like this too.)
static func scatter_snacks(room: Node, at: Vector2, count: int) -> void:
	for i in count:
		var snack := (load(SNACK_PATH) as PackedScene).instantiate() as Snack
		snack.ink_value = DROPPED_SNACK_INK
		snack.position = at
		var side := (i + 0.5) / count * 2.0 - 1.0
		snack.pop_out(Vector2(side * 110.0 + randf_range(-15.0, 15.0), randf_range(-150.0, -90.0)))
		room.add_child.call_deferred(snack)


## Returns how many masks eating this enemy heals.
func get_eaten() -> int:
	_drop_pearls()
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


## Runs first every physics frame, whatever state we're in. Enemies with real
## attacks run them from here (see Attacker).
func _think(_delta: float) -> void:
	pass


## What hits right now, see Hitbox.
func hitboxes() -> Array[Hitbox]:
	var live: Array[Hitbox] = []
	if _touch_hurts():
		live.append(Hitbox.of(_contact_shape))
	if _thrown:
		live.append(Hitbox.new(_body_shape, Transform2D(0.0, global_position), Hitbox.Kind.YOURS))
	return live


## Does touching us hurt right now?
func _touch_hurts() -> bool:
	return not _held and not _thrown and _stagger_t <= 0.0 and grip_mult() > 0.0


func _touch() -> void:
	if _touch_hurts() and Hitbox.of(_contact_shape).hits(_player):
		_player.take_damage(contact_damage, global_position, self)


## Per-frame visual flourish.
func _animate(_delta: float) -> void:
	pass


## Did the octopus just come down on this (global) box? Then it can throw you up: Player.bounce.
func _landed_on(top: Rect2) -> bool:
	if _held or not is_instance_valid(_player) or _player.velocity.y <= 0.0 or _player.is_hidden() or _player.in_scene:
		return false
	var feet := _player.global_position + Vector2(0, _player.body_size.y * 0.5)
	return top.grow_individual(_player.body_size.x * 0.4, 0.0, _player.body_size.x * 0.4, 0.0).has_point(feet)


## In range and not behind a wall?
func _player_within(reach: Vector2) -> bool:
	if not is_instance_valid(_player) or _player.is_hidden():
		return false
	var to := _player.global_position - global_position
	if absf(to.x) > reach.x or absf(to.y) > reach.y:
		return false
	_sight_query.from = global_position
	_sight_query.to = _player.global_position
	return get_world_2d().direct_space_state.intersect_ray(_sight_query).is_empty()


func _player_side() -> int:
	return 1 if _player.global_position.x >= global_position.x else -1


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


## One dot per arm it takes, filled in as they grab on. Only while being grabbed.
func _refresh_arm_pips() -> void:
	if _arm_pips.is_empty() and arms_on > 0 and arms_needed() > 1:
		for i in arms_needed():
			var pip := ColorRect.new()
			pip.size = Vector2(5, 5)
			pip.position = Vector2(_bar_width * 0.5 + (i - arms_needed() * 0.5) * 8.0 + 1.5, -10.0)
			pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_bar_root.add_child(pip)
			_arm_pips.append(pip)
	for i in _arm_pips.size():
		_arm_pips[i].visible = arms_on > 0
		_arm_pips[i].color = BAR_EDIBLE_COLOR if i < arms_on else BAR_BACK_COLOR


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
