class_name Tentacles
extends Node
## The bare tentacles: lashing them out, what they go for, and pulling yourself to things
## with them. Each arm keeps track of itself (see Arm); this decides what they do. Once
## they have hold of something, it's in Carrying (creatures and things) or Grips (planted
## on the surface you're on). Their numbers are on the Player node, under "Tentacle".

const State := Player.State
const PLANT_LENGTH := 30.0  # how far an arm goes to reach the surface we're on
const CLOSE_BY := 80.0  # without pointing, arms find things this near on any side
const TOUCHING := 14.0
const AT_OUR_FEET := 26.0
const SLIP_COLOR := Color(0.75, 0.8, 0.9, 0.7)  # an arm that found no hold
const SWING_SPEED := 130.0  # arriving at a ring, we give way a little...
const SWING_PULL := 130.0  # ...and come to rest, without rocking to and fro
const SWING_DRAG := 23.0

var latch_target: Node2D = null  # large/huge enemy we're latched onto
var latch_arms: Array[Arm] = []  # the arms on it
var latch_arrived := false
var latch_pull_t := 0.0  # how long we've been walking away from it
var _latch_t := 0.0
var _grapple_hook := false  # arriving at the grapple target means hanging there (hook, or two arms)
var _grapple_target := Vector2.ZERO
var _grapple_t := 0.0
var _pull_from := Vector2.ZERO  # our speed when the pull began
var _pull_t := 0.0
var _swing := Vector2.ZERO  # hanging: how far we've swung from where we'd come to rest...
var _swing_v := Vector2.ZERO  # ...and how fast

# Physics queries are built once and reused (no per-frame allocations)
var _cast_shape := CircleShape2D.new()
var _cast_query := PhysicsShapeQueryParameters2D.new()
var _reach_shape := CircleShape2D.new()
var _reach_query := PhysicsShapeQueryParameters2D.new()
var _cone_shape := ConvexPolygonShape2D.new()
var _cone_query := PhysicsShapeQueryParameters2D.new()
var _prick_shape := CircleShape2D.new()
var _prick_query := PhysicsShapeQueryParameters2D.new()
var _sight_ray := PhysicsRayQueryParameters2D.new()

@onready var _player: Player = get_parent()
@onready var _line: Line2D = $"../Tentacle"


func _ready() -> void:
	_cast_shape.radius = _player.tentacle_radius
	_cast_query.shape = _cast_shape
	_cast_query.collision_mask = Player.SOLID | Player.LAYER_HOOKS
	_reach_query.shape = _reach_shape
	_reach_query.collision_mask = Player.LAYER_ENEMIES | Player.LAYER_SNACKS | Player.LAYER_ITEMS | Player.LAYER_PROPS | Player.LAYER_HOOKS
	_cone_query.shape = _cone_shape
	_cone_query.collision_mask = Player.LAYER_ENEMIES | Player.LAYER_SNACKS | Player.LAYER_ITEMS | Player.LAYER_PROPS
	_prick_shape.radius = 8.0
	_prick_query.shape = _prick_shape
	_prick_query.collision_mask = Player.LAYER_HAZARDS
	_prick_query.collide_with_areas = true
	_prick_query.collide_with_bodies = false
	_sight_ray.collision_mask = Player.SOLID


## One Arm per arm key, each with its own Line2D (copies of the Tentacle node in
## player.tscn, each drawn a little darker).
func make_arms() -> Array[Arm]:
	var arms: Array[Arm] = []
	var taper := Curve.new()  # thick at the octopus, thin at the tip
	taper.add_point(Vector2(0.0, 1.0))
	taper.add_point(Vector2(1.0, 0.35))
	_line.width_curve = taper
	_line.visible = false
	for i in Player.ARM_ACTIONS.size():
		var arm := Arm.new()
		arm.index = i
		arm.action = Player.ARM_ACTIONS[i]
		arm.wave_t = i * 2.3  # out of step, so the arms don't ripple in unison
		if i == 0:
			arm.line = _line
		else:
			arm.line = _line.duplicate() as Line2D
			arm.line.name = "Tentacle%d" % (i + 1)
			arm.line.default_color = _line.default_color.darkened(0.1 * i)
			_player.add_child(arm.line)
			_player.move_child(arm.line, _line.get_index() + i)
		arms.append(arm)
	return arms


## Match the arms to the tools picked in the menu. An arm that was busy lets go.
## (One whose tool has been thrown is bare until it's back.)
func apply_loadout() -> void:
	_player.carrying.forget_put_away()
	for arm in _player._arms:
		var tool := Game.loadout[arm.index] if arm.index < Game.arm_count() else Tools.LOCKED
		if _player.carrying.tools_out.has(tool):
			tool = Tools.NONE
		if arm.tool == tool:
			continue
		arm.tool = tool
		arm.buffer_t = 0.0
		if arm.state == Arm.State.HOLD:
			_player.carrying.release(arm)
		elif arm in latch_arms:
			latch_arms.erase(arm)
			_player.carrying.free_arm(arm)
			if is_instance_valid(latch_target):
				latch_target.call("set_arms", latch_arms.size())
		elif arm in _player.grips.arms:
			_player.grips.unplant(arm)
		elif arm.grappling:
			_release_grapple_arm(arm)
		elif arm.state != Arm.State.IDLE:
			arm.state = Arm.State.RETRACT


## A bare tentacle's key is a toggle: press to lash it out, press again to pull
## it back. If it's carrying something, that always throws it where you aim: at once if it's
## light, and when you let go if it's heavier (see Carrying.wind_up).
func press(arm: Arm) -> void:
	match arm.state:
		Arm.State.EXTEND:
			arm.state = Arm.State.RETRACT
		Arm.State.HOLD:
			if not is_instance_valid(arm.held) or _player.carrying.is_eating():
				return
			if arm.held is ThrownTool and not (arm.held as ThrownTool).in_hand:
				return  # on its way back to its slot
			if arm.held == _player.carrying.meal() and arm.hold_t < Carrying.MEAL_COMING:
				return  # on its way to our mouth: pressing again means the same thing
			if _player.carrying.is_carried(arm.held) and arm.held.has_method("throw"):
				_player.carrying.wind_up(arm)
			else:
				_player.carrying.release(arm)  # not enough arms to lift it: just this one lets go
		Arm.State.ATTACHED:
			if arm in latch_arms:
				arm.buffer_t = _player.action_buffer_time  # see state_latch
			elif arm in _player.grips.arms:
				_player.grips.unplant(arm)
			elif arm.grappling:
				_release_grapple_arm(arm)
		_:
			arm.buffer_t = _player.action_buffer_time


## Fires every arm whose key was pressed (or buffered).
func try_pressed() -> void:
	for arm in _player._arms:
		if arm.dribbles:
			_player.carrying.keep_dribbling(arm)
		if arm.buffer_t > 0.0:
			_try(arm)


## Lash out a bare tentacle: grabs what it hits, or grapples you to a surface or
## hook. Passes through planks.
func _try(arm: Arm) -> void:
	if not Game.has(Abilities.TENTACLE) or arm.tool != Tools.NONE or arm.cd > 0.0 \
			or arm.state not in [Arm.State.IDLE, Arm.State.RETRACT] or _player.carrying.is_eating():
		return
	arm.buffer_t = 0.0
	arm.cd = _player.tentacle_cooldown
	_player.carrying.eat_touching_snacks()
	arm.state = Arm.State.EXTEND
	arm.length = 0.0
	arm.wrap = 0.0
	_aim(arm)
	if arm.dir.x != 0.0 and _player.state == State.NORMAL:
		_player.facing = 1 if arm.dir.x > 0.0 else -1


## Every arm lets go of everything at once.
func cancel() -> void:
	_player.grips.arms.clear()
	if is_instance_valid(latch_target):
		latch_target.call("set_arms", 0)
	latch_target = null
	latch_arms.clear()
	for arm in _player._arms:
		arm.grappling = false
		if arm.state == Arm.State.HOLD:
			_player.carrying.release(arm)
		elif arm.state != Arm.State.IDLE:
			arm.state = Arm.State.RETRACT


# ---------------------------------------------------------------- aiming

## The directions you're pointing, best guess first: two keys held means either.
func _aim_choices() -> Array[Vector2]:
	var side := Vector2(_player._input_x(), 0)
	var vertical := Vector2(0, _player._input_y())
	if side.x == 0.0 or vertical.y == 0.0:
		return [_player._aim_direction(_player.state)]
	if _player.is_on_floor() and vertical.y > 0.0:
		return [side]
	return [vertical, side]


## A tentacle bends: point it roughly at something and it finds its way there.
## Failing that it goes for a surface, a little to either side if there's none
## dead ahead. Pointed into the surface you're on, it plants itself there.
func _aim(arm: Arm) -> void:
	arm.planting = false
	arm.reach = _player.tentacle_range
	var choices := _aim_choices()
	var plant := _player.grips.plant_direction()
	arm.target = _pick_target(choices, plant)
	if arm.target != null:
		arm.dir = (arm.target.global_position - _player.global_position).normalized()
		return
	if plant != Vector2.ZERO:
		arm.dir = plant
		arm.planting = true
		return
	arm.dir = choices[0]
	for dir in choices:
		if _player.grips.can_span(-dir):
			var across := _cast(dir, _player.span_reach)
			if not across.is_empty() and dir.dot(across["normal"]) < -0.7:
				arm.dir = dir
				arm.reach = _player.span_reach
				return
	for dir in choices:
		for turn: float in [0.0, 0.2, -0.2, 0.4, -0.4]:
			var hit := _cast(dir.rotated(turn), _player.tentacle_range)
			if hit.is_empty() or (turn != 0.0 and dir.dot(hit["normal"]) > -0.7):
				continue  # looking to the sides only counts for surfaces that face us
			arm.dir = dir.rotated(turn)
			return


## What a tentacle thrown right now would go for (also what the marker shows).
func _pick_target(choices: Array[Vector2], plant: Vector2) -> Node2D:
	var things := _in_reach()
	if things.is_empty():
		return null
	if plant != Vector2.ZERO and _player._pointing().normalized() == plant:
		return _seek(things, plant, false, true)  # straight into the surface: that, or something small at your feet
	# Two keys held: right between them
	var dir := choices[0] if choices.size() == 1 else (choices[0] + choices[1]).normalized()
	var found := _seek(things, dir, plant == Vector2.ZERO)
	if found == null and _player.state == State.NORMAL and _player._pointing() == Vector2.ZERO:
		# Nothing in front and you're not pointing: something right above or behind us then
		for way: Vector2 in [Vector2.UP, Vector2(-_player.facing, 0), Vector2(_player.facing, -1).normalized(), Vector2(-_player.facing, -1).normalized()]:
			var other := _seek(things, way)
			if other != null and not is_hook(other) and other.global_position.distance_to(_player.global_position) < CLOSE_BY:
				return other
	return found


## The brackets around what a tentacle would grab now.
func update_marker() -> void:
	var can_grab := Game.has(Abilities.TENTACLE) and not _player.in_scene and not _player.carrying.is_eating() \
			and _player.state in [State.NORMAL, State.CLING, State.CEILING, State.HANG, State.LEAN, State.SPAN] \
			and _player._arms.any(func(a: Arm) -> bool: return a.tool == Tools.NONE and a.state in [Arm.State.IDLE, Arm.State.RETRACT])
	_player.marker.grab_target = _pick_target(_aim_choices(), _player.grips.plant_direction()) if can_grab else null


## Everything around us that a tentacle could take hold of, on any side.
func _in_reach() -> Array[Node2D]:
	_reach_shape.radius = _player.tentacle_range
	_reach_query.transform = Transform2D(0.0, _player.global_position)
	var things: Array[Node2D] = []
	for hit in _player.get_world_2d().direct_space_state.intersect_shape(_reach_query, 32):
		var thing := hit["collider"] as Node2D
		if thing == null:
			continue
		if is_hook(thing):
			if _player._arms.any(func(a: Arm) -> bool: return a.state in [Arm.State.ATTACHED, Arm.State.EXTEND] and a.target == thing):
				continue  # already hanging from that one
		elif not thing.has_method("grab"):
			continue
		if (thing.has_method("is_held") and thing.call("is_held")) or (thing.has_method("is_slippery") and thing.call("is_slippery")):
			continue  # no use
		things.append(thing)
	return things


## The best of them to grab when pointing this way: near, and close to the middle.
## Critters drifting around only win if there's nothing better about.
func _seek(things: Array[Node2D], dir: Vector2, snacks := true, only_items := false) -> Node2D:
	var best: Node2D = null
	var best_cost := INF
	var touching := AT_OUR_FEET if only_items else TOUCHING  # that close, the direction doesn't matter
	for thing in things:
		if (thing is Snack and not snacks) or (only_items and not _is_at_our_feet(thing)):
			continue
		var spread := PI / 4.0 if is_hook(thing) else PI if thing is Ball and (thing as Ball).is_loose() else _player.tentacle_aim_help
		var to := _nearest_part(thing)
		var angle := minf(absf(dir.angle_to(to)), absf(dir.angle_to(thing.global_position - _player.global_position)))
		if to.length() > _player.tentacle_range or (to.length() > touching and angle > spread + 0.02):
			continue
		var cost := to.length() + angle / spread * 60.0 + (100.0 if thing is Snack else 0.0) - (45.0 if thing is Creature else 20.0 if thing is Item or thing is ThrownTool else 0.0) \
				+ (50.0 if thing is Creature and (thing as Creature).is_wary() else 0.0)
		if thing == _player.marker.grab_target:
			cost -= 15.0  # don't flicker between two that are about as good
		if cost < best_cost and in_sight(thing.global_position):
			best_cost = cost
			best = thing
	return best


## Small things to pick up: they go before planting the arm right there.
func _is_at_our_feet(thing: Node2D) -> bool:
	return thing is Item or (thing is Pebble and thing is not Rock and not (thing is Pot and (thing as Pot).charge > 0.0))


## From us to the closest bit of something: big creatures are reached at their edge.
func _nearest_part(thing: Node2D) -> Vector2:
	var to := thing.global_position - _player.global_position
	if not thing.has_method("half_size"):
		return to
	var half: Vector2 = thing.call("half_size")
	return Vector2.ZERO.clamp(to - half, to + half)


func is_hook(thing: Object) -> bool:
	return thing is CollisionObject2D and ((thing as CollisionObject2D).collision_layer & Player.LAYER_HOOKS) != 0


## Nothing solid between us and this point?
func in_sight(at: Vector2) -> bool:
	_sight_ray.from = _player.global_position
	_sight_ray.to = at
	return _player.get_world_2d().direct_space_state.intersect_ray(_sight_ray).is_empty()


# ---------------------------------------------------------------- on their way out and back

func update(delta: float) -> void:
	for arm in _player._arms:
		_update_arm(arm, delta)


func _update_arm(arm: Arm, delta: float) -> void:
	match arm.state:
		Arm.State.IDLE:
			arm.line.visible = false
			return
		Arm.State.EXTEND:
			_reach_out(arm, delta)
			Glow.cut_along(_player.get_tree(), _player.global_position, _player.global_position + arm.dir * arm.length)
		Arm.State.ATTACHED:
			arm.length = _player.global_position.distance_to(arm.anchor)
		Arm.State.HOLD:
			_player.carrying.update_hold(arm, delta)
		Arm.State.RETRACT:
			_reel_back(arm, delta)
	arm.draw(_player.global_position, _player.tentacle_range, arm in latch_arms, delta)


## On its way out: after its target, into the surface we're on, or straight ahead.
func _reach_out(arm: Arm, delta: float) -> void:
	if _player.state not in [State.NORMAL, State.CLING, State.CEILING, State.LEAN, State.SPAN, State.GRAPPLE, State.HANG]:
		arm.state = Arm.State.RETRACT
	elif arm.target != null:
		_home_in(arm, delta)
	elif arm.planting:
		arm.length += _player.tentacle_speed * delta
		if _player.grips.surface_dir() == Vector2.ZERO:
			arm.planting = false  # left it meanwhile: carry on as a normal throw
		elif arm.length >= PLANT_LENGTH:
			_player.grips.plant(arm)
	else:
		_fly_on(arm, delta)


## Straight ahead until it touches something.
func _fly_on(arm: Arm, delta: float) -> void:
	var new_len := minf(arm.length + _player.tentacle_speed * delta, arm.reach)
	# Surfaces and hooks: precise narrow sweep
	var hit := _cast(arm.dir, new_len)
	var reach := new_len
	if not hit.is_empty():
		reach = _player.global_position.distance_to(hit["point"])
	# Creatures and snacks: forgiving cone, up to the first surface (no grabbing through walls)
	var creature := _cone_target(arm.dir, reach)
	if creature != null:
		arm.length = _player.global_position.distance_to(creature.global_position)
		_catch(arm, creature)
	elif hit.is_empty():
		arm.length = new_len
		if new_len >= arm.reach:
			arm.state = Arm.State.RETRACT  # a whiff keeps the full delay
	else:
		arm.length = reach
		_touch(arm, hit["collider"], hit["point"], hit["normal"])


## It got to a surface or a hook.
func _touch(arm: Arm, collider: Object, point: Vector2, normal: Vector2) -> void:
	if is_hook(collider):
		arm.target = collider as Node2D
		_start_grapple(arm, point, normal, arm.target)
	elif _is_spiked(point):
		_slip(arm, point)  # no hold between spikes, so you can't haul yourself along a ceiling full of them
	elif _player.grips.surface_dir() != Vector2.ZERO and _player.grips.surface_dir().dot(normal) < -0.7:
		_player.grips.plant(arm)  # we got to that surface before it did
	elif _player.in_strong_current():
		_slip(arm, point)
	elif not Game.has(Abilities.WALL_CLING) and normal.y > -0.7:
		_slip(arm, point)  # nothing to hold on with yet
	elif _player.grips.can_span(normal):
		_player.grips.start_span(arm, point, normal)
	else:
		_start_grapple(arm, point, normal, null)


func _slip(arm: Arm, point: Vector2) -> void:
	Puff.pop(_player.get_parent(), point, SLIP_COLOR, 5, Vector2(3, 3))
	arm.state = Arm.State.RETRACT


## Follow the target until we touch it, so something that moves doesn't slip by.
func _home_in(arm: Arm, delta: float) -> void:
	var thing := arm.target
	if not is_instance_valid(thing) or thing.is_queued_for_deletion() or (thing as CollisionObject2D).collision_layer == 0 \
			or (thing.has_method("is_held") and thing.call("is_held")):  # somebody ate it, or it's somewhere we can't get at
		arm.target = null
		arm.state = Arm.State.RETRACT
		return
	var to := thing.global_position - _player.global_position
	if to.length() > 1.0:
		var turn := arm.dir.angle_to(to)
		if not is_hook(thing) and not (thing is Ball and (thing as Ball).is_loose()):
			turn = clampf(turn, -_player.tentacle_homing * delta, _player.tentacle_homing * delta)
		arm.dir = arm.dir.rotated(turn)
	arm.length += _player.tentacle_speed * delta * (thing.call("arm_speed_mult") if thing.has_method("arm_speed_mult") else 1.0)
	var near := _nearest_part(thing)
	if arm.length > _player.tentacle_range + _player.tether_slack:
		arm.state = Arm.State.RETRACT
	elif arm.length >= near.length() - 4.0:
		if near.length() > 14.0 and near.distance_to(arm.dir * near.length()) > _player.tentacle_radius + 10.0 \
				and to.distance_to(arm.dir * to.length()) > _player.tentacle_radius + 10.0:
			arm.target = null  # it got out of the way: fly on straight
			return
		arm.length = minf(arm.length, to.length())
		if is_hook(thing):
			_start_grapple(arm, thing.global_position, -arm.dir, thing)
		else:
			_catch(arm, thing)


## It got to a creature, or something else you can grab.
func _catch(arm: Arm, thing: Node2D) -> void:
	if thing is Creature and (thing as Creature).is_wary() and (thing as Creature).weight < Creature.Weight.LARGE:
		# On its guard: slips off (big ones you can still pull yourself to)
		(thing as Creature).shrug_off()
		arm.state = Arm.State.RETRACT
	elif thing.has_method("prick"):
		arm.state = Arm.State.RETRACT  # you can try
		thing.call("prick", _player)
	elif thing.has_method("is_slippery") and thing.call("is_slippery"):
		thing.call("slip")
		arm.state = Arm.State.RETRACT
	elif thing is EelSegment:
		start_latch(arm, thing)
	elif thing.has_method("set_arms"):
		_player.carrying.grab_creature(arm, thing)
	else:
		_player.carrying.attach(arm, thing)  # pebble, snack or item
		thing.call("grab")


## Purely visual: it can be thrown again before it's all the way back.
func _reel_back(arm: Arm, delta: float) -> void:
	if arm.tip.length() > 1.0:
		arm.dir = arm.tip.normalized()  # back from wherever it was, not from where it was thrown
	arm.length = arm.tip.length() - _player.tentacle_retract_speed * delta
	arm.wrap = 0.0
	arm.target = null
	if arm.length <= 0.0:
		arm.length = 0.0
		arm.state = Arm.State.IDLE


## The tentacle's cone, in local space along +x: narrow at the octopus,
## widening toward the tip.
func _cone_points(length: float) -> PackedVector2Array:
	var r1 := lerpf(_player.tentacle_radius, _player.tentacle_cone_radius, clampf(length / _player.tentacle_range, 0.0, 1.0))
	return PackedVector2Array([
		Vector2(0.0, -_player.tentacle_radius), Vector2(length, -r1),
		Vector2(length, r1), Vector2(0.0, _player.tentacle_radius)])


## Nearest enemy or snack inside a tentacle's cone, out to `length`. Skips
## anything already carried (a creature that needs more arms still counts).
func _cone_target(dir: Vector2, length: float) -> Node2D:
	if length < 1.0:
		return null
	_cone_shape.points = _cone_points(length)
	_cone_query.transform = Transform2D(dir.angle(), _player.global_position)
	var best: Node2D = null
	var best_d := INF
	for hit in _player.get_world_2d().direct_space_state.intersect_shape(_cone_query, 16):
		var c := hit["collider"] as Node2D
		if c == null or not c.has_method("grab"):
			continue
		if c.has_method("is_held") and c.call("is_held"):
			continue
		var d := _player.global_position.distance_squared_to(c.global_position)
		if d < best_d:
			best_d = d
			best = c
	return best


## Sweeps a small circle along the aim line; returns the first surface/hook it touches.
func _cast(dir: Vector2, length: float) -> Dictionary:
	var query := _cast_query
	query.transform = Transform2D(0.0, _player.global_position)
	query.motion = dir * length
	var space := _player.get_world_2d().direct_space_state
	var fractions := space.cast_motion(query)
	if fractions[1] >= 1.0:
		return {}
	query.transform = Transform2D(0.0, _player.global_position + dir * length * fractions[1])
	query.motion = Vector2.ZERO
	var info := space.get_rest_info(query)
	if info.is_empty():
		return {}
	return {"collider": instance_from_id(info["collider_id"]), "point": info["point"], "normal": info["normal"]}


## What they hit right now, see Hitbox.
func hitboxes() -> Array[Hitbox]:
	var live: Array[Hitbox] = []
	for arm in _player._arms:
		if arm.state == Arm.State.EXTEND:
			var cone := ConvexPolygonShape2D.new()
			cone.points = _cone_points(maxf(arm.length, 1.0))
			live.append(Hitbox.new(cone, Transform2D(arm.dir.angle(), _player.global_position), Hitbox.Kind.TENTACLE))
	return live


## Spikes on (or right next to) this spot of a surface?
func _is_spiked(point: Vector2) -> bool:
	_prick_query.transform = Transform2D(0.0, point)
	return not _player.get_world_2d().direct_space_state.intersect_shape(_prick_query, 1).is_empty()


# ---------------------------------------------------------------- grappling: pulling yourself to a surface, or hanging from a ring

## `hook` is set when grabbing a hook ring (we dangle below it), null for surfaces.
func _start_grapple(arm: Arm, point: Vector2, normal: Vector2, hook: Node2D) -> void:
	_player.grips.let_go()  # planted arms let go as this one pulls you away
	arm.state = Arm.State.ATTACHED
	arm.grappling = true
	arm.on_hook = hook != null
	arm.anchor = hook.global_position if hook else point
	arm.surface = Vector2.ZERO if hook else -normal
	arm.normal = normal
	_retarget_grapple()
	_player.state = State.GRAPPLE
	_grapple_t = 0.0
	_pull_from = _player.velocity
	_pull_t = 0.0
	if hook == null and absf(normal.x) > 0.7 and _player.is_on_floor():
		_grapple_target.y -= 14.0  # off the ground, so we end up on the wall
	_player.slash.active_t = 0.0
	_player._can_cut_jump = false


func state_grapple(delta: float) -> void:
	_grapple_t += delta
	_pull_t += delta
	var to_target := _grapple_target - _player.global_position
	var dir := to_target.normalized()

	if _player._jump_buffer_t > 0.0:
		# Jump out of a grapple
		_release_grapple()
		_player.velocity.x *= 0.7
		_player._jump_off(_player.hook_jump_lift)
		return
	try_pressed()  # the other arm can hook on mid-pull

	if _grapple_hook:
		if to_target.length() < 6.0:
			_enter_hang()
		elif _grapple_t >= _player.grapple_max_time:
			if _grapple_arms().size() >= 2:
				_enter_hang()  # strung between two points: hang as close as we got
			else:
				_release_grapple()
				_player.velocity *= 0.35
		elif to_target.length() <= _player.grapple_speed * delta:
			_player.velocity = to_target / delta  # land exactly on the hang point
		else:
			_player.velocity = _pull(dir)
		return

	var arrived := to_target.length() < 4.0
	if _grapple_t > 0.02:
		for i in _player.get_slide_collision_count():
			if _player.get_slide_collision(i).get_normal().dot(dir) < -0.5:
				arrived = true
	if arrived or _grapple_t >= _player.grapple_max_time:
		_arrive()
		return
	_player.velocity = _pull(dir)


## Builds up from the speed we had, so a pull curves into its direction instead
## of snapping to it.
func _pull(dir: Vector2) -> Vector2:
	var t := clampf(_pull_t / maxf(_player.grapple_ramp, 0.001), 0.0, 1.0)
	return (_pull_from * 0.6).lerp(dir * _player.grapple_speed, 1.0 - (1.0 - t) * (1.0 - t))


## Arms currently grappled onto a hook or surface.
func _grapple_arms() -> Array[Arm]:
	var out: Array[Arm] = []
	for arm in _player._arms:
		if arm.grappling and arm.state == Arm.State.ATTACHED:
			out.append(arm)
	return out


## Where the grapple is taking you. One arm: under its hook, or onto its
## surface. Two arms: the point halfway between them, where you hang.
func _retarget_grapple() -> void:
	var g := _grapple_arms()
	if g.size() >= 2 and g.all(func(a: Arm) -> bool: return not a.on_hook and a.normal.dot(g[0].normal) > 0.9):
		_grapple_target = g[0].anchor  # all into the same wall
		_grapple_hook = false
	elif g.size() >= 2:
		_grapple_target = (g[0].anchor + g[1].anchor) * 0.5
		_grapple_hook = true
	elif g.size() == 1:
		_grapple_hook = g[0].on_hook
		_grapple_target = g[0].anchor + Vector2(0.0, _player.hang_offset) if g[0].on_hook else g[0].anchor


## One grappled arm lets go. If the other is still hooked on, it takes over
## and pulls you toward its own hang point.
func _release_grapple_arm(arm: Arm) -> void:
	arm.grappling = false
	if arm.state == Arm.State.ATTACHED:
		arm.state = Arm.State.RETRACT
	if _grapple_arms().is_empty():
		_player.state = State.NORMAL
	else:
		_retarget_grapple()
		_player.state = State.GRAPPLE
		_grapple_t = 0.0


## All of them let go.
func _release_grapple() -> void:
	_player.state = State.NORMAL
	for arm in _player._arms:
		if arm.grappling:
			arm.grappling = false
			if arm.state == Arm.State.ATTACHED:
				arm.state = Arm.State.RETRACT


## We've been pulled all the way to a surface.
func _arrive() -> void:
	var g := _grapple_arms()
	var arm: Arm = g[0] if g.size() > 0 else null
	var n := arm.normal if arm != null else Vector2.ZERO
	if arm != null and not arm.on_hook:
		# They stay planted until you press their key again or leave the surface
		_player.state = State.NORMAL
		for a in g:
			_player.grips.plant(a)
	else:
		_release_grapple()
	if Game.has(Abilities.WALL_CLING):
		if absf(n.x) > 0.7:
			var wall_dir := -1 if n.x > 0.0 else 1
			if _player._touching_wall(wall_dir) and not _player.is_on_floor():
				_player._enter_cling(wall_dir)
				_player.visual.squash(Vector2(0.72, 1.16))  # splat
				_player._detach_block_t = _player.wrap_grace
				return
		elif n.y > 0.7 and _player._touching_ceiling():
			_player._enter_ceiling()
			return
		if not _player.grips.arms.is_empty() and not _player.is_on_floor() and n.y > -0.7 and _player._surface_kind(-n * 6.0) == Player.Surface.SLICK:
			_player.grips.start_lean(n.round())  # slick: dangle from it
			return
	_player.velocity *= 0.35


func _enter_hang() -> void:
	_player.state = State.HANG
	_swing = Vector2.ZERO
	_swing_v = _player.velocity.limit_length(SWING_SPEED)  # it takes a moment to come to rest
	_player.velocity = Vector2.ZERO
	_player._refresh_air_moves()
	_player._can_cut_jump = false


## Dangling from a hook, or strung between two grapple points. Jump to launch
## off, tap down to let go. A free arm's key lashes it out too (hook on and you
## hang between both); a hooked arm's key makes it let go, so you can go hand
## over hand.
func state_hang(delta: float) -> void:
	var ix := _player._input_x()
	if ix != 0:
		_player.facing = ix
	_swing_v = Water.drag(_swing_v - _swing * SWING_PULL * delta, SWING_DRAG, delta)
	_swing += _swing_v * delta
	_player.velocity = (_grapple_target + _swing - _player.global_position) / delta * 0.3  # hold position
	_player._refresh_air_moves()

	if _player._jump_buffer_t > 0.0:
		_release_grapple()
		_player.velocity.x = ix * _player.run_speed * _player._holder_speed_mult()
		_player._jump_off(_player.hook_jump_lift)
		return
	if _player._tapped("move_down"):
		_release_grapple()
		_player.velocity = _swing_v
		return
	if _player._tapped("dash") and _player._try_dash():
		cancel()
		return
	for arm in _player._arms:
		if arm.buffer_t <= 0.0 or _player.carrying.is_eating():
			continue
		_try(arm)
		return
	_player.slash.try_pressed()


# ---------------------------------------------------------------- latching on: riding what is too big to carry

## An arm got hold of something big: it pulls us onto it.
func start_latch(arm: Arm, enemy: Node2D) -> void:
	_player.grips.let_go()  # planted arms can't stay while this one hauls you off
	if _grapple_arms().size() > 0:
		_release_grapple()
	latch_target = enemy
	latch_pull_t = 0.0
	latch_arrived = false
	_pull_from = _player.velocity
	_pull_t = 0.0
	latch_arms.clear()
	_grapple_target = enemy.global_position
	_player.state = State.LATCH
	_player._can_cut_jump = false
	enemy.call("stagger", _player.latch_stagger_time)  # only LARGE ones get dazed
	if enemy.get("weight") == Creature.Weight.HUGE and not (enemy as Creature).is_wary():
		_player.make_safe(_player.latch_iframes)
	_add_latch_arm(arm)


func _add_latch_arm(arm: Arm) -> void:
	arm.state = Arm.State.ATTACHED
	arm.anchor = latch_target.global_position
	latch_arms.append(arm)
	latch_target.call("set_arms", latch_arms.size())
	_latch_t = 0.0  # a fresh grip
	Game.hit_stop(0.05)
	_player.shake(3.0)


## Hanging on to a large/huge enemy. Every bare arm you add slows it more; with
## enough of them a large one can be picked up, and a huge one is stunned. Press
## an arm that's on it to take it off. Jump, or take the last one off, to push
## off for some height.
func state_latch(delta: float) -> void:
	if not is_instance_valid(latch_target) or latch_target.is_queued_for_deletion() or latch_arms.is_empty():
		end_latch(false)
		return
	if latch_target.has_method("can_hang_on") and not latch_target.call("can_hang_on"):
		end_latch(false)
		return
	_latch_t += delta
	_pull_t += delta
	var e := latch_target
	var half: Vector2 = e.call("half_size")
	var ride := e is Creature and (e as Creature).rideable
	var side := 1.0 if _player.global_position.x >= e.global_position.x else -1.0
	_player.facing = -int(side)  # face the enemy so slashes land
	var rel_y := clampf(_player.global_position.y - e.global_position.y, -half.y, half.y)
	var stretch := 16.0 * sqrt(clampf(latch_pull_t / _player.pull_free_time, 0.0, 1.0))  # leaning away before you come loose
	var target := e.global_position + Vector2(side * (half.x + _player.body_size.x * 0.5 + 2.0 + stretch), rel_y)
	for i in latch_arms.size():
		# Fan the arms out over its body
		latch_arms[i].anchor = e.global_position + Vector2(0.0, (i - (latch_arms.size() - 1) * 0.5) * 14.0)
	var to := target - _player.global_position
	if not latch_arrived:
		if to.length() < 8.0 or _latch_t > _player.grapple_max_time:
			latch_arrived = true
			if e.has_method("latched_on"):
				e.call("latched_on", _player)
				if _player.state != State.LATCH:
					return  # that was a mistake
		_player.velocity = _pull(to.normalized()) if to.length() > _player.grapple_speed * delta else to / delta
	else:
		var enemy_velocity: Vector2 = e.get("velocity") if "velocity" in e else Vector2.ZERO
		_player.velocity = to / delta * 0.5 + enemy_velocity
		if (e is EelSegment or ride) and to.length() > _player.tentacle_range * 0.6:
			end_latch(false)  # scraped off by a wall or a block
			return
	_player._refresh_air_moves()

	for arm in _player._arms:
		if arm.buffer_t <= 0.0:
			continue
		if arm in latch_arms:
			arm.buffer_t = 0.0
			latch_arms.erase(arm)
			_player.carrying.free_arm(arm)
			e.call("set_arms", latch_arms.size())
		elif arm.state == Arm.State.IDLE and arm.cd <= 0.0 and not e.call("is_pinned"):
			arm.buffer_t = 0.0
			_add_latch_arm(arm)
			if e.call("is_pinned") and e.call("can_be_carried"):
				_carry_latched()
				return
	# Walk away from it and you let go
	latch_pull_t = latch_pull_t + delta if latch_arrived and _player._input_x() == int(side) else 0.0
	if latch_pull_t > _player.pull_free_time:
		end_latch(false)
		_player.velocity = Vector2(side * _player.run_speed, 0.0)
		return
	if _player._jump_buffer_t > 0.0 or latch_arms.is_empty() or (_latch_t > _player.latch_max_time and not ride):
		_player._jump_buffer_t = 0.0
		end_latch(true)
		return
	if _player._tapped("dash"):
		end_latch(false)
		_player._try_dash()
		return
	_player.slash.try_pressed()


## Enough arms on a large enemy: from hanging on to it to carrying it.
func _carry_latched() -> void:
	var enemy := latch_target
	var arms := latch_arms.duplicate()
	latch_target = null
	latch_arms.clear()
	_player.state = State.NORMAL
	for arm: Arm in arms:
		_player.carrying.attach(arm, enemy)
	enemy.call("grab")


## Let go of a large/huge enemy; `push` kicks you off it for some height.
func end_latch(push: bool) -> void:
	var away := float(-_player.facing)
	if is_instance_valid(latch_target):
		away = 1.0 if _player.global_position.x >= latch_target.global_position.x else -1.0
		latch_target.call("set_arms", 0)
	latch_target = null
	_player.state = State.NORMAL
	for arm in latch_arms:
		_player.carrying.free_arm(arm)
	latch_arms.clear()
	if push:
		_player.velocity = Vector2(away * _player.push_off_velocity.x, -_player.push_off_velocity.y)
		_player.facing = int(away)
		_player._control_lock_t = 0.12
		_player.visual.squash(Vector2(0.75, 1.25))
