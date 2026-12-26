class_name Carrying
extends Node
## What the arms have hold of: creatures, pebbles, snacks and items. Eating them, throwing
## them, and finding a place for each of them next to you, so nothing overlaps or gets stuck
## behind a corner. Its numbers are on the Player node, under "Carrying" and "Eating".

const State := Player.State
const HOLDS_IN := [State.NORMAL, State.CLING, State.CEILING, State.LEAN, State.SPAN, State.CORNER, State.GRAPPLE, State.HANG, State.LATCH, State.HEALING]
const THROWN_TOOL := preload("res://world/thrown_tool.tscn")
const TRAIL_STEP := 10.0
const TRAIL_LENGTH := 30
const LEAD_SIZE := Vector2(9, 9)  # half of the gap it looks for; bigger things slide around the edges
const SEPARATE_SPEED := 900.0  # how fast carried things are pushed off each other
const MEAL_COMING := 0.3  # seconds: a weak creature we just grabbed is on its way to our mouth
const PAT_TIME := 0.07  # the ball stays on your arm this long between two bounces
const EAT_BITE_TIME := 0.22  # a chomp (squash + flash) this often while eating

var charge := ThrowCharge.new()
var tools_out := {}  # tool -> the ThrownTool it is right now
var _grab_counter := 0
var _trail: PackedVector2Array = []  # where we were lately, newest first
var _snack_query := PhysicsShapeQueryParameters2D.new()
var _room_shape := RectangleShape2D.new()
var _room_query := PhysicsShapeQueryParameters2D.new()
var _lead_shape := RectangleShape2D.new()
var _lead_query := PhysicsShapeQueryParameters2D.new()

@onready var _player: Player = get_parent()


func _ready() -> void:
	charge.name = "ThrowCharge"
	_player.add_child.call_deferred(charge)
	_snack_query.collision_mask = Player.LAYER_SNACKS
	_room_query.shape = _room_shape
	_room_query.collision_mask = Player.SOLID
	_lead_query.shape = _lead_shape
	_lead_query.collision_mask = Player.SOLID


# ---------------------------------------------------------------- who has hold of what

## Wrap an arm around a creature. Small ones are yours with one arm; bigger ones
## need more (Creature.arms_needed) and until then are only slowed down. Large and
## huge ones pull you onto them instead.
func grab_creature(arm: Arm, creature: Node2D) -> void:
	if creature.get("weight") >= Creature.Weight.LARGE:
		_player.tentacles.start_latch(arm, creature)
		return
	attach(arm, creature)
	creature.call("set_arms", arms_on(creature).size())
	if creature.call("is_pinned"):
		creature.call("grab")


## This arm has hold of it now.
func attach(arm: Arm, target: Node2D) -> void:
	arm.state = Arm.State.HOLD
	arm.held = target
	arm.near = _player.global_position.distance_to(target.global_position)
	arm.pull_t = 0.0
	arm.eat_t = 0.0
	arm.charge_t = -1.0
	arm.clicks = 0
	_grab_counter += 1
	arm.grab_order = _grab_counter
	for other in arms_on(target):
		other.hold_t = 0.0  # a fresh grip
	if target is Creature and (target as Creature).weight >= Creature.Weight.NORMAL:
		Game.hit_stop(0.04)  # only heavy ones: a freeze on every little grab feels sticky


## Every arm holding `target`, first one first.
func arms_on(target: Object) -> Array[Arm]:
	var out: Array[Arm] = []
	for arm in _player._arms:
		if arm.state == Arm.State.HOLD and arm.held == target:
			out.append(arm)
	out.sort_custom(func(a: Arm, b: Arm) -> bool: return a.grab_order < b.grab_order)
	return out


## Creatures need enough arms on them before you can carry, eat or throw them.
func is_carried(held: Node2D) -> bool:
	return not held.has_method("set_arms") or held.call("is_pinned")


## Everything we're carrying, once each however many arms are on it.
func all_carried() -> Array[Node2D]:
	var out: Array[Node2D] = []
	for arm in _player._arms:
		if arm.state == Arm.State.HOLD and is_instance_valid(arm.held) and arm.held not in out and is_carried(arm.held):
			out.append(arm.held)
	return out


## Chewing on an enemy right now (not a snack: those go down in one gulp).
func is_eating() -> bool:
	for arm in _player._arms:
		if arm.state == Arm.State.HOLD and arm.eat_t > 0.0 and is_instance_valid(arm.held):
			return true
	return false


## The creature we're eating, or about to: one at a time, first grabbed first.
func meal() -> Node2D:
	var first: Node2D = null
	var order := 0
	for arm in _player._arms:
		if arm.state != Arm.State.HOLD or not is_instance_valid(arm.held) or not arm.held.has_method("set_arms"):
			continue
		if arm.eat_t > 0.0:
			return arm.held
		if arm.held.call("can_be_eaten") and charging(arm.held) == null and is_carried(arm.held) and (first == null or arm.grab_order < order):
			first = arm.held
			order = arm.grab_order
	return first


## Everything our arms are on that takes up room, in the order it was grabbed.
## What goes straight to you doesn't count.
func _grabbed() -> Array[Node2D]:
	var arms: Array[Arm] = []
	for arm in _player._arms:
		if arm.state == Arm.State.HOLD and is_instance_valid(arm.held) and not _comes_to_us(arm.held):
			arms.append(arm)
	arms.sort_custom(func(a: Arm, b: Arm) -> bool: return a.grab_order < b.grab_order)
	var out: Array[Node2D] = []
	for arm in arms:
		if arm.held not in out:
			out.append(arm.held)
	return out


## Snacks, items, and a tool we're fetching: they don't get carried around.
func _comes_to_us(thing: Node2D) -> bool:
	return thing is Snack or thing is Item or (thing is ThrownTool and not (thing as ThrownTool).in_hand)


# ---------------------------------------------------------------- throwing tools

## Takes the tool out of this arm's slot, winding up to throw it. False if that can't be done now.
func draw_tool(arm: Arm) -> bool:
	if not Game.has(Abilities.TENTACLE) or not Tools.INFO.has(arm.tool) or arm.tool == Tools.NONE \
			or _player.in_scene or _player.state not in HOLDS_IN or is_eating():
		return false
	var thing := THROWN_TOOL.instantiate() as ThrownTool
	thing.tool = arm.tool
	thing.player = _player
	thing.position = _player.position
	if arm.tool == Tools.SLASH:
		_player.slash.cancel()
	tools_out[arm.tool] = thing
	arm.tool = Tools.NONE
	_player.get_parent().add_child(thing)
	attach(arm, thing)
	thing.grab()
	arm.wrap = 0.0
	wind_up(arm)
	_player.tools_changed.emit()
	return true


## It's back: into the slot it came from, whichever arm fetched it. If that arm was busy
## without it, it lets go.
func put_back(tool: StringName) -> void:
	tools_out.erase(tool)
	_player.tentacles.apply_loadout()
	_player.tools_changed.emit()


## A tool you took out of its slot in the menu while it was lying around isn't there any more.
func forget_put_away() -> void:
	for tool: StringName in tools_out.keys():
		if Game.has(tool) and tool in Game.loadout.slice(0, Game.arm_count()):
			continue
		var thing: ThrownTool = tools_out[tool]
		tools_out.erase(tool)
		for arm in arms_on(thing):
			free_arm(arm)
		Puff.bubbles(thing.get_parent(), thing.global_position, 6)
		thing.queue_free()
		_player.tools_changed.emit()


# ---------------------------------------------------------------- holding, eating, throwing

## Holding something. Weak creatures get reeled in and eaten (restores ink);
## healthier ones and pebbles are carried where you point until you throw or drop
## them or they wriggle free. When several arms hold one creature, the first arm
## does the carrying.
func update_hold(arm: Arm, delta: float) -> void:
	var held := arm.held
	if not is_instance_valid(held) or held.is_queued_for_deletion():
		arm.held = null
		arm.state = Arm.State.RETRACT
		return
	# (You keep hold while grappling, hanging or latched with another arm.)
	if _player.state not in HOLDS_IN:
		release(arm)
		return
	arm.length = _player.global_position.distance_to(held.global_position)
	if not is_carried(held):
		# Not enough arms: it's slowed, but keeps going until they slip off
		arm.hold_t += delta
		# (walking away from it takes them off much sooner)
		arm.near = minf(arm.near, arm.length)
		var leaving := _player.velocity.dot(_player.global_position - held.global_position) > 20.0 * arm.length
		var limit := maxf(_player.tether_snap, arm.near + 30.0) if leaving else _player.tentacle_range + _player.tether_slack
		if arm.hold_t >= _player.tether_time or arm.length > limit:
			release(arm)
		return
	if arm.hold_t == 0.0 and held.has_method("charges_when_caught") and _player._pressed(arm.action):
		if _can_dribble(held):
			arm.charge_t = 0.0
			arm.clicks = 0
		else:
			wind_up(arm)
		arm.caught_it_so = true
	if arm.charge_t >= 0.0:
		_keep_winding_up(arm, delta)
		if arm.state != Arm.State.HOLD:
			return
	if arm != arms_on(held)[0]:
		return
	var creature := held.has_method("set_arms")
	var edible: bool = held.call("can_be_eaten")
	arm.hold_t += delta
	if charging(held) == null and (held == meal() or (edible and not creature)):
		var mouth := _player.global_position + Vector2(_player.facing * 6.0, 4.0)
		held.set("hold_point", mouth)
		if held.global_position.distance_to(mouth) < _player.eat_reach or arm.eat_t > 0.0:
			# Chew on it for a while (getting hit makes you drop it); snacks go down in one gulp
			var need := _player.eat_time if creature else 0.0
			var before := arm.eat_t
			arm.eat_t += delta
			if arm.eat_t >= need:
				_eat(arm, held)
				return
			if int(arm.eat_t / EAT_BITE_TIME) != int(before / EAT_BITE_TIME) or before == 0.0:
				_player.visual.squash(Vector2(1.15, 0.88))  # chomp
				if held.has_method("chomped"):
					held.call("chomped")
	else:
		if edible and charging(held) == null:
			return  # too weak to struggle, waiting its turn to be eaten
		var limit := _player.hold_break_time
		if held is Creature:
			limit = (held as Creature).hold_limit()
		if arm.hold_t >= limit and creature:  # only creatures wriggle free
			held.call("break_free", _player)  # heavy ones hit you as they break loose
			release(arm)


## It's all gone (or in your bag, if it's an item, or in its slot, if it's a tool).
func _eat(arm: Arm, enemy: Node2D) -> void:
	if enemy is Item:
		free_arm(arm)
		_player.visual.squash(Vector2(1.2, 0.85))
		(enemy as Item).take(_player)
		return
	if enemy is ThrownTool:
		free_arm(arm)
		_player.visual.squash(Vector2(1.2, 0.85))
		(enemy as ThrownTool).come_back()
		return
	var ink_gain: float = enemy.get("ink_value")
	var healed: int = enemy.call("get_eaten")
	_player.heal(healed)
	_player.add_ink(ink_gain)
	for a in arms_on(enemy):
		free_arm(a)
	arm.state = Arm.State.IDLE
	arm.length = 0.0
	_player.visual.squash(Vector2(1.3, 0.8))
	_player.visual.ink_burst(Vector2.UP)
	Game.hit_stop(0.06)
	_player.shake(3.0)


## Using the tentacle also scoops up any snacks the octopus is touching,
## not just ones out along the tentacle.
func eat_touching_snacks() -> void:
	_snack_query.shape = _player.hurtbox.shape
	_snack_query.transform = Transform2D(0.0, _player.global_position)
	for hit in _player.get_world_2d().direct_space_state.intersect_shape(_snack_query, 8):
		var snack: Object = hit["collider"]
		if snack == null or not snack.has_method("get_eaten") or snack.call("is_held"):
			continue
		_player.swallow(snack)


## Throws can go diagonally: nothing to miss by a little, and lobs are useful.
func _aim_throw() -> Vector2:
	var ix := _player._input_x()
	var iy := _player._input_y()
	if ix != 0 and iy != 0 and not (iy > 0 and _player.is_on_floor()):
		return Vector2(ix, iy).normalized()
	return Vector2(ix, 0) if ix != 0 else _player._aim_direction(_player.state)


## Seconds to wind up for a full throw. 0: it's as light as a pebble and flies at once.
func charge_time(thing: Node2D) -> float:
	return thing.call("throw_charge_time") if thing.has_method("throw_charge_time") else 0.0


## The arm that's winding up to throw this.
func charging(thing: Node2D) -> Arm:
	for arm in _player._arms:
		if arm.state == Arm.State.HOLD and arm.charge_t >= 0.0 and arm.held == thing:
			return arm
	return null


## Press the arm that carries something: light things fly at once. Anything heavier than a
## pebble waits until you let go, and the longer you hold, the further it goes.
func wind_up(arm: Arm) -> void:
	if _can_dribble(arm.held):
		dribble(arm)
	elif charge_time(arm.held) <= 0.0:
		throw(arm.held)
	elif charging(arm.held) == null:
		arm.charge_t = 0.0
		arm.clicks = 0
		arm.caught_it_so = false


## Holding down with the ball on an arm: pats it onto the floor. As long as you keep the arm's key
## down, it takes the ball again when it comes back up, and so on.
func _can_dribble(thing: Node2D) -> bool:
	return thing is Ball and _player._input_y() > 0 and _player.is_on_floor()


func dribble(arm: Arm) -> void:
	var ball := arm.held as Ball
	for a in arms_on(ball):
		free_arm(a)
		a.cd = 0.0
	arm.dribbles = true
	ball.pat_down(Ball.pat(_player.velocity.x, _player.facing))
	charge.pat()


## After a dribble: it's back up, and the key is still down. (Not if somebody else got it, or it
## rolled out of reach: then the arm mustn't shoot out for it later.)
func keep_dribbling(arm: Arm) -> void:
	var ball := get_tree().get_first_node_in_group(Ball.GROUP) as Ball
	if not _player._pressed(arm.action) or arm.state not in [Arm.State.IDLE, Arm.State.RETRACT] \
			or ball == null or ball.holder != null or ball.dead or ball.thrown_by != _player \
			or ball.global_position.distance_to(_player.global_position) > _player.tentacle_range:
		arm.dribbles = false
		return
	if ball.is_back_up():
		arm.dribbles = false
		arm.buffer_t = _player.action_buffer_time


func _keep_winding_up(arm: Arm, delta: float) -> void:
	arm.charge_t += delta
	if _can_dribble(arm.held) and arm.charge_t >= PAT_TIME:
		dribble(arm)
		return
	var clicks := mini(ThrowCharge.CLICKS, floori(arm.charge_t / charge_time(arm.held) * ThrowCharge.CLICKS + 0.01))
	if clicks > arm.clicks:
		arm.clicks = clicks
		charge.click(arm.held, clicks)
	if _player._pressed(arm.action):
		return
	if _can_dribble(arm.held):
		dribble(arm)
	elif arm.caught_it_so and clicks == 0:
		arm.charge_t = -1.0  # that was only the press that caught it
	else:
		throw(arm.held)


## How much of a full throw it would be now.
func _power(thing: Node2D) -> float:
	if charge_time(thing) <= 0.0:
		return 1.0
	var arm := charging(thing)
	return ThrowCharge.POWER[arm.clicks if arm != null else 0]


## How fast it would fly, and where to, if you threw it now.
func throw_velocity(thing: Node2D) -> Vector2:
	var speed := _player.throw_speed * _power(thing)
	if thing.has_method("throw_speed_mult"):
		speed *= thing.call("throw_speed_mult")
	return _aim_throw() * speed + Vector2(0.0, -60.0)


## Flings it where you point, off every arm that holds it.
func throw(thing: Node2D) -> void:
	var velocity := throw_velocity(thing)
	var arm := charging(thing)
	var clicks := arm.clicks if arm != null else 0
	for a in arms_on(thing):
		free_arm(a)
		if thing is Ball:
			a.cd = 0.0  # you can have it back at once
	thing.call("throw", velocity)
	_player.visual.squash(Vector2(1.2, 0.85))
	charge.let_go(clicks, velocity.normalized())


## Let go of what this arm holds. If it's being carried, every arm on it lets go;
## otherwise only this one does.
func release(arm: Arm) -> void:
	var held := arm.held
	if not is_instance_valid(held):
		free_arm(arm)
		return
	var carried := is_carried(held)
	for a in (arms_on(held) if carried else [arm] as Array[Arm]):
		free_arm(a)
	if carried:
		held.call("release_hold")
	if held.has_method("set_arms"):
		held.call("set_arms", arms_on(held).size())


## It comes back empty.
func free_arm(arm: Arm) -> void:
	arm.held = null
	arm.eat_t = 0.0
	arm.charge_t = -1.0
	arm.state = Arm.State.RETRACT
	arm.cd = _player.tentacle_recovery  # short beat before this arm is ready again


## Nothing you carry can stretch an arm past its reach: if it's stuck (on a
## wall, or just too heavy to keep up), you stop at arm's length, and keeping on
## pulling lets go of it. Creatures you haven't picked up only drag on you.
func apply_leash() -> void:
	for arm in _player._arms:
		if arm.state != Arm.State.HOLD or not is_instance_valid(arm.held):
			continue
		var from_held := _player.global_position - arm.held.global_position
		var over := from_held.length() - _player.tentacle_range
		var out := from_held.normalized()
		if not _comes_to_us(arm.held):
			var carried := is_carried(arm.held)
			var taut := _player.tentacle_range if carried else maxf(_player.tether_snap, arm.near + 30.0)
			var loose := taut - 30.0 if carried else maxf(taut * 0.55, arm.near)
			var strain := clampf(inverse_lerp(loose, taut, from_held.length()), 0.0, 1.0)
			var most := _player.run_speed * lerpf(1.0, 1.0 - _player.tether_drag, strain)
			if strain > 0.0 and _player.velocity.dot(out) > most:
				_player.velocity -= out * (_player.velocity.dot(out) - most)
			if not carried:
				continue
		var pulling := over > -3.0 and _player._pointing().dot(out) > 0.3
		arm.pull_t = arm.pull_t + get_physics_process_delta_time() if pulling else 0.0
		if arm.pull_t > _player.pull_free_time:
			release(arm)
			continue
		if over <= 0.0:
			continue
		if arm.hold_t < 0.4 and over > 4.0:
			continue  # caught it while moving away: it comes to us, not the other way round
		_player.move_and_collide(-out * minf(over, 6.0))
		var away := _player.velocity.dot(out)
		if away > 0.0:
			_player.velocity -= out * away


# ---------------------------------------------------------------- where everything goes

## Pick a spot for each thing we carry: where you point (in front by default),
## or as near to that as there's room next to the others, fanning out upward
## first. Spots inside walls or the floor don't count.
func arrange() -> void:
	_remember_way()
	var things := _grabbed()
	if things.is_empty():
		return
	var eaten := meal()
	var taken: Array[Rect2] = [Rect2(-_player.body_size * 0.5, _player.body_size)]
	var alone := things.size() == 1 and _player.state != State.LATCH
	if _player.state == State.LATCH and is_instance_valid(_player.tentacles.latch_target):
		taken.append(_drawn_rect(_player.tentacles.latch_target))
	for thing in things:
		if thing == eaten or not is_carried(thing):
			taken.append(_drawn_rect(thing))
	var dir := _player._pointing().normalized()
	if alone and things[0] is Ball and dir.y > 0.0 and _player.is_on_floor():
		dir = Vector2(signf(dir.x), 0)  # about to dribble: not into the floor
	if dir == Vector2.ZERO:
		dir = Vector2(_player.facing, 0)
	var up := signf(dir.rotated(-0.1).y - dir.rotated(0.1).y)
	if is_zero_approx(dir.x):
		up = float(_player.facing)
	var placed: Array[Node2D] = []
	for thing in things:
		if thing == eaten or not is_carried(thing):
			continue
		var half: Vector2 = thing.call("half_size")
		var reach := _player.hold_distance + maxf(half.x - 15.0, 0.0)  # keep big ones clear of us
		var winding := charging(thing)
		if winding != null:
			reach -= 3.0 + 4.0 * winding.clicks  # drawn back a bit further with every click
		var spot := _hold_offset(dir, reach, half)
		if not alone:
			var best := INF
			for turn in 13:
				for side: float in [up, -up]:
					for extra: float in [0.0, 20.0, 40.0]:
						var cost := turn * 9.0 + extra + (1.0 if side != up else 0.0)
						if cost >= best or reach + extra > _player.tentacle_range - 6.0:
							continue
						var at := _hold_offset(dir.rotated(side * turn * PI / 12.0), reach + extra, half)
						var rect := _drawn_rect(thing, at)
						if taken.any(func(other: Rect2) -> bool: return other.intersects(rect)) or not _has_room(at, half):
							continue
						best = cost
						spot = at
		taken.append(_drawn_rect(thing, spot))
		thing.set("hold_point", _player.global_position + spot)
		placed.append(thing)
	# Two of a kind trade places if that's less far to go, so they don't get stuck
	# trying to pass each other
	for i in placed.size():
		for j in range(i + 1, placed.size()):
			var a := placed[i]
			var b := placed[j]
			if a.scene_file_path != b.scene_file_path:
				continue
			var to_a: Vector2 = a.get("hold_point")
			var to_b: Vector2 = b.get("hold_point")
			var now := a.global_position.distance_squared_to(to_a) + b.global_position.distance_squared_to(to_b)
			var traded := a.global_position.distance_squared_to(to_b) + b.global_position.distance_squared_to(to_a)
			if traded < now:
				a.set("hold_point", to_b)
				b.set("hold_point", to_a)
	for thing in placed:
		var side: float = (thing.get("hold_point") as Vector2).x - _player.global_position.x
		if thing is Creature and absf(side) > 4.0:
			(thing as Creature).face(int(signf(side)))  # claws and lances point away from us
	for thing in placed:
		_lead(thing)


## Where it would hang, from us, held out this far.
func _hold_offset(dir: Vector2, reach: float, half: Vector2) -> Vector2:
	var offset := dir * reach
	if absf(dir.y) < 0.01:
		offset.y = 6.0  # level with the ground-hugging enemies
		if _player.is_on_floor():
			offset.y = minf(offset.y, _player.body_size.y * 0.5 - half.y)
	return offset


## What `thing` looks like at `at` (from us), with room for its health bar and a
## small gap. Without `at`: where it is right now.
func _drawn_rect(thing: Node2D, at := Vector2.INF) -> Rect2:
	var side := 0
	if at == Vector2.INF:
		at = thing.global_position - _player.global_position
	elif absf(at.x) > 4.0:
		side = int(signf(at.x))
	var rect: Rect2 = thing.call("drawn_rect", side)
	rect.position += at
	return rect.grow_individual(2.0, 12.0 if thing is Creature else 2.0, 2.0, 2.0)


## Does something this big fit there (from us), with nothing solid in between?
func _has_room(at: Vector2, half: Vector2) -> bool:
	_room_shape.size = (half * 2.0 - Vector2(3, 3)).maxf(1.0)
	_room_query.transform = Transform2D(0.0, _player.global_position + at)
	return _player.get_world_2d().direct_space_state.intersect_shape(_room_query, 1).is_empty() \
			and _player.tentacles.in_sight(_player.global_position + at)


## Where we were lately: things we carry can follow it around corners.
func _remember_way() -> void:
	if not _trail.is_empty() and _trail[0].distance_to(_player.global_position) > 60.0:
		_trail.clear()  # we didn't walk there
	if _trail.is_empty() or _trail[0].distance_to(_player.global_position) > TRAIL_STEP:
		_trail.insert(0, _player.global_position)
		if _trail.size() > TRAIL_LENGTH:
			_trail.resize(TRAIL_LENGTH)


## Something in the way of what we carry? Then it doesn't head straight for its spot, but
## to us first, or to wherever on our way it can get to, so it comes around corners.
func _lead(thing: Node2D) -> void:
	var half: Vector2 = thing.call("half_size")
	var spot: Vector2 = thing.get("hold_point")
	# Not into a wall we're standing at
	spot = _player.global_position + (spot - _player.global_position) * _clear_way(_player.global_position, spot, half)
	var at := thing.global_position
	half = half.min(LEAD_SIZE)
	if _clear_way(at, spot, half) < 1.0:
		for point: Vector2 in [_player.global_position] + Array(_trail):
			if _clear_way(at, point, half) >= 1.0:
				spot = point
				break
	thing.set("hold_point", spot)


## How far something this big gets from here to there, from 0 to 1.
func _clear_way(from: Vector2, to: Vector2, half: Vector2) -> float:
	_lead_shape.size = (half * 2.0 - Vector2(4, 4)).maxf(1.0)
	_lead_query.transform = Transform2D(0.0, from)
	_lead_query.motion = to - from
	return _player.get_world_2d().direct_space_state.cast_motion(_lead_query)[0]


## On the way to their spots, or when heavy ones lag behind, things would still
## pass through each other: push them apart. Whatever was grabbed first stays put
## unless the other one has nowhere to go.
func separate() -> void:
	var things := _grabbed()
	if things.is_empty():
		return
	var eaten := meal()
	things.sort_custom(func(a: Node2D, b: Node2D) -> bool: return not is_carried(a) and is_carried(b))
	if _player.state == State.LATCH and is_instance_valid(_player.tentacles.latch_target):
		things.push_front(_player.tentacles.latch_target)
	for i in things.size():
		for j in range(i + 1, things.size()):
			if things[i] == eaten or things[j] == eaten:
				continue
			var a: Rect2 = things[i].call("drawn_rect")
			var b: Rect2 = things[j].call("drawn_rect")
			a.position += things[i].global_position
			b.position += things[j].global_position
			if not a.intersects(b):
				continue
			var overlap := a.intersection(b).size
			var away := b.get_center() - a.get_center()
			var push := Vector2(overlap.x * (1.0 if away.x >= 0.0 else -1.0), 0.0)
			# Sideways or up/down, whichever is shorter. If they're trying to swap sides,
			# go around instead.
			var crossing := is_carried(things[i]) and is_carried(things[j]) and away.x * (
					(things[j].get("hold_point") as Vector2).x - (things[i].get("hold_point") as Vector2).x) < 0.0
			if (overlap.y < overlap.x or crossing) and is_carried(things[j]):
				push = Vector2(0.0, overlap.y * (1.0 if away.y > 0.0 else -1.0))
			push = push.limit_length(SEPARATE_SPEED * get_physics_process_delta_time())
			var hit := (things[j] as PhysicsBody2D).move_and_collide(push)
			if hit != null and things[i] != _player.tentacles.latch_target:
				(things[i] as PhysicsBody2D).move_and_collide(-hit.get_remainder())
