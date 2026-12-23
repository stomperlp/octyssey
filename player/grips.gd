class_name Grips
extends Node
## Tentacles planted on the ground, wall or ceiling you're on, and how you move with them:
## faster along it, leaning out from it, round its corners, and strung between two surfaces.
## Its numbers are on the Player node, under "Wall & ceiling cling".

const State := Player.State
const FOOT_STEP_TIME := 0.07  # planted tentacles: one step
const SLICK_REST := 22.0  # how far off a slick wall or ceiling you dangle
const SLICK_JUMP := 0.3  # hanging on one arm there's nothing to push off: hardly any height
const LEAN_OVERHANG := 24.0  # walking on planted tentacles: how far out past an edge

var arms: Array[Arm] = []  # the planted ones
var speed_mult := 1.0  # speed along a surface from planted tentacles; eases in and out
var down_spent := false  # down was pressed to plant an arm, not to go over the edge
var _lost_t := 0.0  # how long we've been off the surface
var _foot_ray := PhysicsRayQueryParameters2D.new()
var _spike_query := PhysicsPointQueryParameters2D.new()
var _below_slick := false  # what _surface_below last found

# Leaning out
var lean_away := Vector2.ZERO  # pointing off the surface
var _lean_home := Vector2.ZERO  # where we were on it
var _lean_slick := false
var _lean_walk := Vector2.ZERO  # speed along the surface, on two arms or more
var _lean_turn_t := 0.0  # swinging round a corner

# Going round a corner
var _corner_from := Vector2.ZERO  # where from...
var _corner_via := Vector2.ZERO
var _corner_to := Vector2.ZERO  # ...and where to, on the next surface
var _corner_away := Vector2.ZERO  # pointing off that surface
var _corner_slick := false
var _corner_t := 0.0
var _corner_time := 0.0

# Between two surfaces
var span_axis := Vector2.RIGHT  # from one to the other: RIGHT for walls, DOWN for ceiling and floor
var span_lo := 0.0  # where they are along that axis
var span_hi := 0.0
var _span_phase := 0.0  # where we are in the swing

@onready var _player: Player = get_parent()


func _ready() -> void:
	_spike_query.collision_mask = Player.LAYER_HAZARDS
	_spike_query.collide_with_areas = true
	_spike_query.collide_with_bodies = false


## This arm holds on to the surface we're on (or that it pulled us to).
func plant(arm: Arm) -> void:
	arm.state = Arm.State.ATTACHED
	if not arm.grappling:
		arm.surface = surface_dir()
		arm.anchor = _surface_below(arm.surface, Vector2.ZERO)
		if not arm.anchor.is_finite():
			arm.anchor = _player.global_position + arm.surface * absf(arm.surface.dot(_player.body_size * 0.5))
	arm.grappling = false
	arm.on_hook = false
	arm.planting = false
	arm.foot_to = arm.anchor
	arm.foot_t = 1.0
	arm.normal = Vector2.ZERO  # makes it take its first step right away
	if arm not in arms:
		arms.append(arm)
	_lost_t = 0.0
	down_spent = true


## This one lets go; without any left we can't lean out or hang between surfaces.
func unplant(arm: Arm) -> void:
	arms.erase(arm)
	if arm.state == Arm.State.ATTACHED:
		arm.state = Arm.State.RETRACT
		arm.cd = minf(arm.cd, _player.tentacle_recovery)
	if arms.is_empty():
		_player._turned = Vector2.ZERO
		if _player.state in [State.LEAN, State.SPAN, State.CORNER]:
			_player.state = State.NORMAL


## All of them.
func let_go() -> void:
	for arm: Arm in arms.duplicate():
		unplant(arm)


## Which way the surface we're on (or leaning out from) is, or zero.
func surface_dir() -> Vector2:
	match _player.state:
		State.CLING:
			return Vector2(_player._wall_dir, 0)
		State.CEILING:
			return Vector2.UP
		State.LEAN:
			return -lean_away
		State.NORMAL:
			return Vector2.DOWN if _player.is_on_floor() else Vector2.ZERO
	return Vector2.ZERO


## Pointing into the surface you're on (down on the ground, toward your wall, up
## on a ceiling)? Then that's where the next arm plants itself. Otherwise zero.
func plant_direction() -> Vector2:
	var surface := surface_dir()
	return surface if _player._pointing().dot(surface) > 0.0 else Vector2.ZERO


## The surface next to us where a tentacle could hold on, `offset` along from us,
## or Vector2.INF if there is none (spikes don't count).
func _surface_below(surface: Vector2, offset: Vector2) -> Vector2:
	_foot_ray.collision_mask = Player.SOLID | (Player.LAYER_ONEWAY if surface == Vector2.DOWN else 0)
	_foot_ray.from = _player.global_position + offset
	var reach := _player.span_reach + 20.0 if _player.state == State.SPAN else _player.lean_reach + absf(surface.dot(_player.body_size * 0.5)) + 44.0
	_foot_ray.to = _foot_ray.from + surface * reach
	var hit := _player.get_world_2d().direct_space_state.intersect_ray(_foot_ray)
	if hit.is_empty() or hit["normal"] == Vector2.ZERO:
		return Vector2.INF
	_spike_query.position = hit["position"] - surface * 6.0
	if not _player.get_world_2d().direct_space_state.intersect_point(_spike_query, 1).is_empty():
		return Vector2.INF
	_below_slick = Player.is_slick(hit["collider"])
	return hit["position"]


# ---------------------------------------------------------------- their steps

## Tentacles planted on the ground, wall or ceiling we're on. They step along
## with us, pulling us forward: every one makes us faster. They let go when their
## key is pressed again, we get knocked off, or we leave the surface.
func update(delta: float) -> void:
	speed_mult = move_toward(speed_mult, 1.0 + _player.grip_speed_bonus * arms.size(), 4.0 * delta)
	if _player.state == State.SPAN:
		_update_span_feet(delta)
		return
	if _player.state == State.CORNER or (_player.state == State.LEAN and _lean_turn_t > 0.0):
		for arm in arms:
			arm.move_foot(delta / 0.1, 12.0)
		return
	if arms.is_empty() or _player.state == State.HEALING or (_player.state == State.LEAN and arms.size() < 2):
		return  # leaning out on one arm: it stays where it is
	if _player.state not in [State.NORMAL, State.CLING, State.CEILING, State.LEAN]:
		let_go()
		return
	var surface := surface_dir()
	if surface == Vector2.ZERO:
		_lost_t += delta
		if _lost_t > 0.1:
			let_go()
		return
	_lost_t = 0.0
	var along := Vector2.DOWN if surface.x != 0.0 else Vector2.RIGHT
	var speed := _player.velocity.dot(along)
	var heading := signf(speed) if absf(speed) > 30.0 else 0.0
	var spread := 1.5 if _player.state == State.LEAN else 1.0  # longer steps on stretched arms
	for i in arms.size():
		var arm := arms[i]
		arm.surface = surface
		var at := (arm.foot_to - _player.global_position).dot(along)
		var rest: float = [14.0, -16.0, 30.0, -32.0][i % 4] * spread
		var step := arm.normal != -surface or absf(at) > 60.0 * spread  # round a corner, or left behind
		if heading == 0.0:
			step = step or absf(at - rest) > 12.0 * spread
		else:
			step = step or at * heading < (-14.0 - 7.0 * i) * spread  # not all at once
			rest = heading * (24.0 * spread + absf(speed) * FOOT_STEP_TIME)
		if step and arm.foot_t >= 1.0:
			_step_to(arm, surface, along * rest)
		arm.move_foot(delta / FOOT_STEP_TIME, 9.0)


## The arms on both surfaces: one side reaches ahead while the other holds.
func _update_span_feet(delta: float) -> void:
	var along := span_axis.orthogonal().abs()
	var speed := _player.velocity.dot(along)
	var heading := signf(speed) if absf(speed) > 30.0 else 0.0
	var stride := _span_stride(absf(speed))
	for side: float in [-1.0, 1.0]:
		var these := _arms_toward(span_axis * side)
		for i in these.size():
			var arm := these[i]
			var at := (arm.foot_to - _player.global_position).dot(along)
			var turn := fposmod(_span_phase + (0.0 if side > 0.0 else PI) - i * 0.9, TAU) < PI * 0.5
			var rest := -8.0 + 18.0 * i
			var step := absf(at) > stride * 0.75
			if heading == 0.0:
				step = step or absf(at - rest) > 14.0
			else:
				step = step or (turn and at * heading < stride * 0.1)
				rest = heading * stride * 0.5
			if step and arm.foot_t >= 1.0:
				_step_to(arm, span_axis * side, along * rest)
			arm.move_foot(delta / 0.11, 12.0)


## Lift a planted arm over to a new spot, `offset` along the surface from us, or as
## near to that as there's something to hold. If there's nothing it stays put.
func _step_to(arm: Arm, surface: Vector2, offset: Vector2) -> void:
	arm.normal = -surface
	for part: float in [1.0, 0.5, 1.6, 0.0, -0.6, -1.2]:
		var spot := _surface_below(surface, offset * part)
		if spot.is_finite():
			arm.foot_from = arm.anchor
			arm.foot_to = spot
			arm.foot_t = 0.0
			return


## One arm after the other reaches round the corner.
func _turn_feet(at: Vector2, surface: Vector2, dir: Vector2) -> void:
	for i in arms.size():
		var arm := arms[i]
		arm.surface = -dir
		arm.normal = dir
		arm.foot_from = arm.anchor
		arm.foot_to = at + surface * (8.0 + 7.0 * i)
		arm.foot_t = -0.4 * i


# ---------------------------------------------------------------- leaning out

## Out from the surface we're on; `away` points off it.
func start_lean(away: Vector2) -> void:
	_player.state = State.LEAN
	_lean_home = _player.global_position
	lean_away = away
	_lean_walk = Vector2.ZERO
	_lean_turn_t = 0.0
	if away.x != 0.0:
		_player.facing = int(away.x)


## Leaning out from a wall, ceiling or the ground with a tentacle still planted on it. Hold
## away from it to move out (up/down or left/right too), as far as lean_reach; let
## go and it draws you back in. Everything works while you're out here.
## Slick surfaces have no hold for your body, so there you always dangle like this,
## and on one arm you can't climb.
func state_lean(delta: float) -> void:
	if arms.is_empty():
		_player.state = State.NORMAL
		return
	var ix := _player._input_x()
	var iy := _player._input_y()
	_player._turn_to(ix)
	_player._refresh_air_moves()
	var turning := _lean_turn_t > 0.0
	if turning:
		_lean_turn_t -= delta
		if absf((_player.global_position - _lean_home).dot(lean_away.orthogonal())) < 9.0:
			_lean_turn_t = 0.0
	elif _surface_below(-lean_away, Vector2.ZERO).is_finite():
		_lean_slick = _below_slick
	var weak := _lean_slick and arms.size() < 2 and lean_away.x != 0.0  # one arm on a slick wall

	if _player._jump_buffer_t > 0.0:
		let_go()
		_player.state = State.NORMAL
		if lean_away == Vector2.DOWN:
			_player._jump_buffer_t = 0.0
			_player.velocity = Vector2(ix * _player.run_speed * 0.5, 60.0)  # off a ceiling: just drop, like letting go of it
		elif lean_away == Vector2.UP:
			_player.velocity.x = ix * _player.run_speed
			_player._jump_off()
		else:
			_player._jump_off_wall(lean_away.x, SLICK_JUMP if weak else 1.0)
		return
	if _player._tapped("dash") and _player._try_dash():
		return
	_player._use_arms()

	var pointing := Vector2(ix, iy)
	var out := pointing.limit_length(1.0) * _player.lean_reach
	if turning:
		_lean_walk = Vector2.ZERO
		out = lean_away * maxf(pointing.dot(lean_away) * _player.lean_reach, 16.0)  # wide enough to clear the corner
	elif arms.size() >= 2:
		# Enough arms to walk on: along the surface you keep going
		var along := lean_away.orthogonal().abs()
		_walk_leaning(along * pointing.dot(along), delta)
		if _player.state != State.LEAN:
			return
		out = lean_away * maxf(pointing.dot(lean_away), 0.0) * _lean_room(along * signf(pointing.dot(along)))
	var into := minf(out.dot(lean_away), 0.0)
	out -= lean_away * into  # pressing toward the surface just brings you back
	if weak:
		out.y = maxf(out.y, 0.0)
	var rest := lean_away * (SLICK_REST if _lean_slick and lean_away != Vector2.UP else 0.0)
	var speed := _player.lean_speed * (_player.eat_move_mult if _player.carrying.is_eating() else 1.0)
	var want := ((_lean_home + (rest if out.dot(lean_away) < SLICK_REST else Vector2.ZERO) + out - _player.global_position) * 9.0).limit_length(speed) + _lean_walk
	_player.velocity = _player.velocity.lerp(want, 1.0 - exp(-13.0 * delta))  # springy

	if out.dot(lean_away) > 0.0 or _lean_slick and lean_away != Vector2.UP:
		return
	if lean_away == Vector2.DOWN:
		if _player._touching_ceiling():
			_player._enter_ceiling()
	elif lean_away == Vector2.UP:
		if _player._surface_kind(Vector2(0.0, 2.0)) != Player.Surface.NONE:
			_player.state = State.NORMAL
	elif _player._touching_wall(-int(lean_away.x)):
		_player._enter_cling(-int(lean_away.x))


## Moves the spot we're leaning out from along the surface, up and down its steps
## and over gaps the arms can reach across. Stops where it ends.
func _walk_leaning(dir: Vector2, delta: float) -> void:
	var speed := _player.run_speed
	if lean_away.x != 0.0:
		speed = _player.climb_up_speed if dir.y < 0.0 else _player.climb_down_speed
	elif lean_away == Vector2.DOWN:
		speed = _player.ceiling_speed
	speed *= (1.0 if _lean_slick else speed_mult) * _player._holder_speed_mult()  # slick: it takes two arms just to move
	_lean_walk = Vector2.ZERO
	var along := lean_away.orthogonal().abs()
	var surface := -lean_away
	var next := _player.global_position.dot(along) + dir.dot(along) * speed * delta
	var under := _surface_below(surface, along * (next - _player.global_position.dot(along)))
	if not under.is_finite():
		if _player._input_x() * lean_away.x < 0.0 and _surface_below(surface, Vector2(0.0, LEAN_OVERHANG + 8.0)).is_finite():
			# At the top of a wall, pushing toward the ledge
			if not _try_corner_leaning(Vector2.UP):
				_hop_onto_ledge()
			return
		if dir == Vector2.ZERO:
			return
		for ahead: float in [32.0, 64.0, 96.0]:
			if _surface_below(surface, dir * ahead).is_finite():
				_lean_walk = dir * speed  # across a gap
				break
		if _lean_walk == Vector2.ZERO and _try_corner_leaning(dir):
			return
		if _lean_walk == Vector2.ZERO and _surface_below(surface, -dir * LEAN_OVERHANG).is_finite():
			_lean_walk = dir * speed  # out over the edge a little
		if _lean_walk != Vector2.ZERO:
			_lean_home += along * (next - _lean_home.dot(along))
		elif dir.y < 0.0 and _player._input_x() * lean_away.x <= 0.0:
			_hop_onto_ledge()  # climbed past the top
		return
	_lean_walk = dir * speed
	var depth := under.dot(lean_away) + absf(lean_away.dot(_player.body_size * 0.5))
	if dir != Vector2.ZERO:
		_lean_home = along * next + lean_away * depth
	else:
		_lean_home += lean_away * (depth - _lean_home.dot(lean_away))


## Off the top of a wall.
func _hop_onto_ledge() -> void:
	_player.state = State.NORMAL
	_player.velocity = Vector2(-lean_away.x * 190.0, -_player.ledge_pop_velocity)
	_player._control_lock_t = 0.2


## How far out there's room for us just ahead: ducks under (or in past) things.
func _lean_room(dir: Vector2) -> float:
	var along := lean_away.orthogonal().abs()
	var base := along * _player.global_position.dot(along) + lean_away * _lean_home.dot(lean_away) + dir * 16.0
	for part: float in [1.0, 0.8, 0.6, 0.4, 0.2]:
		if _player._free_at(base + lean_away * _player.lean_reach * part):
			return _player.lean_reach * part
	return _player.lean_reach  # something solid the whole way: no use ducking


# ---------------------------------------------------------------- round corners

## The surface we're on (toward `surface`) ends in an outside corner within `ahead`
## in direction `dir`? Where it is, and where we'd be on the next side. `level` is
## how far away along `surface` the surface lies. Empty if there's no way round.
func _find_corner(surface: Vector2, dir: Vector2, level: float, ahead: float) -> Dictionary:
	if dir != Vector2.UP and not Game.has(Abilities.WALL_CLING):
		return {}  # round there is a wall or a ceiling, and we can't hold on to those yet
	var here := dir * _player.global_position.dot(dir)
	_foot_ray.collision_mask = Player.SOLID
	_foot_ray.hit_from_inside = true  # (starting inside the ground means no corner yet)
	_foot_ray.from = here + dir * (ahead + 1.0) + surface * (level + 6.0)
	_foot_ray.to = _foot_ray.from - dir * (ahead + 70.0)
	var hit := _player.get_world_2d().direct_space_state.intersect_ray(_foot_ray)
	_foot_ray.hit_from_inside = false
	if hit.is_empty() or dir.dot(hit["normal"]) < 0.7:
		return {}
	var edge: float = (hit["position"] as Vector2).dot(dir)
	var to := dir * (edge + absf(dir.dot(_player.body_size * 0.5)) + 0.6) + surface * (level + 14.0)
	if not _player._free_at(to) or _player._hazard_nearby(to):
		return {}
	return {"at": dir * edge + surface * level, "to": to, "slick": Player.is_slick(hit["collider"])}


## Tentacles carry us round the corner onto the next side, if there's one here.
func try_corner(surface: Vector2, dir: Vector2, ahead: float) -> bool:
	var level := _player.global_position.dot(surface) + absf(surface.dot(_player.body_size * 0.5))
	var corner := _find_corner(surface, dir, level, ahead)
	if corner.is_empty():
		return false
	var out := dir * absf(dir.dot(_player.body_size * 0.5)) - surface * absf(surface.dot(_player.body_size * 0.5))
	_corner_from = _player.global_position
	_corner_to = corner["to"]
	_corner_away = dir
	_corner_slick = corner["slick"]
	# Swings out far enough to clear the corner on the way
	var middle: Vector2 = corner["at"] + out + (dir - surface) * 7.0
	_corner_via = middle * 2.0 - (_corner_from + _corner_to) * 0.5
	var speed := clampf(absf(_player.velocity.dot(dir)), 150.0, 420.0)
	_corner_time = (_corner_from.distance_to(middle) + middle.distance_to(_corner_to)) / speed
	_corner_t = 0.0
	_player._can_cut_jump = false
	_player._push_t = 0.0
	_player._turned = dir
	_player.state = State.CORNER
	_turn_feet(corner["at"], surface, dir)
	return true


## The same while leaning out on two arms or more: we're further out, so it's
## enough to lean from the next side instead.
func _try_corner_leaning(dir: Vector2) -> bool:
	var surface := -lean_away
	var corner := _find_corner(surface, dir, _lean_home.dot(surface) + absf(surface.dot(_player.body_size * 0.5)), 2.0)
	if corner.is_empty():
		return false
	for down: float in [0.0, 40.0, 80.0]:
		if _player._hazard_nearby(corner["to"] + dir * _player.lean_reach * 0.5 + surface * down):
			return false  # not into a spike pit
	var holding_away := _player._pointing().dot(lean_away) > 0.0
	_player._turned = lean_away if holding_away else dir
	lean_away = dir
	_lean_home = corner["to"]
	_lean_slick = corner["slick"]
	_lean_walk = Vector2.ZERO
	_lean_turn_t = 0.7
	_turn_feet(corner["at"], surface, dir)
	return true


## On the way round a corner, in a curve.
func state_corner(delta: float) -> void:
	_player._refresh_air_moves()
	if arms.is_empty():
		_player.state = State.NORMAL
		return
	if _player._tapped("dash") and _player._try_dash():
		return
	_corner_t = minf(_corner_t + delta / _corner_time, 1.0)
	var a := _corner_from.lerp(_corner_via, _corner_t)
	var b := _corner_via.lerp(_corner_to, _corner_t)
	_player.velocity = ((a.lerp(b, _corner_t) - _player.global_position) / delta).limit_length(700.0)
	var is_there := _player.global_position.distance_to(_corner_to) <= 6.0
	if _corner_t < 1.0 or not is_there and _corner_time > 0.0:
		if _corner_t >= 1.0:
			_corner_time -= delta  # something's in the way: don't wait forever
		return
	_player.velocity = Vector2.ZERO
	_player.global_position = _corner_to if _player._free_at(_corner_to) and _player.global_position.distance_to(_corner_to) < 6.0 else _player.global_position
	if _corner_slick and _corner_away != Vector2.UP:
		start_lean(_corner_away)
	elif _corner_away == Vector2.UP:
		_player.state = State.NORMAL
	elif _corner_away == Vector2.DOWN:
		_player._enter_ceiling()
	else:
		_player._enter_cling(-int(_corner_away.x))


# ---------------------------------------------------------------- between two surfaces

## Can an arm hitting a surface with this normal hold us between it and an
## opposite one we already have hold of?
func can_span(normal: Vector2) -> bool:
	if not Game.has(Abilities.WALL_CLING):
		return false
	if _player.state == State.SPAN:
		return absf(normal.dot(span_axis)) > 0.7
	return _arms_toward(normal).size() > 0


## Arms that have hold of the surface on this side of us.
func _arms_toward(side: Vector2) -> Array[Arm]:
	var out: Array[Arm] = []
	for arm in _player._arms:
		var holding := arm in arms or (arm.grappling and not arm.on_hook and arm.state == Arm.State.ATTACHED)
		if holding and arm.surface.dot(side) > 0.7:
			out.append(arm)
	return out


## Got hold of a second surface, opposite the first: hang between them.
func start_span(arm: Arm, point: Vector2, normal: Vector2) -> void:
	if _player.state != State.SPAN:
		span_axis = Vector2.RIGHT if absf(normal.x) > 0.7 else Vector2.DOWN
	for a: Arm in _arms_toward(-span_axis) + _arms_toward(span_axis):
		a.grappling = false
		if a not in arms:
			arms.append(a)
			a.normal = -a.surface
			a.foot_to = a.anchor
			a.foot_t = 1.0
	for a in _player._arms:
		if a.grappling and a.state == Arm.State.ATTACHED:  # it's on something else: no use for it now
			a.grappling = false
			a.state = Arm.State.RETRACT
	arm.state = Arm.State.ATTACHED
	arm.on_hook = false
	arm.grappling = false
	arm.surface = -normal
	arm.normal = normal
	arm.anchor = point
	arm.foot_to = point
	arm.foot_t = 1.0
	arms.append(arm)
	if _player.state == State.SPAN:
		return
	for a: Arm in arms.duplicate():
		if absf(a.surface.dot(span_axis)) < 0.7:
			unplant(a)  # was on something else
	_player.state = State.SPAN
	_span_phase = 0.0
	_player._can_cut_jump = false
	_player._push_t = 0.0
	_find_span_surfaces()


## Looks for both surfaces next to us; false for a side means it ended.
func _find_span_surfaces() -> Array[bool]:
	var found: Array[bool] = [false, false]
	var along := span_axis.orthogonal().abs()
	# (Ceilings and floors: the arms reach over small gaps too.)
	var spots: Array[float] = [0.0, 14.0, -14.0]
	if span_axis == Vector2.DOWN:
		spots.append_array([45.0, -45.0])
	for i in 2:
		for offset in spots:
			var at := _surface_below(span_axis * (-1.0 if i == 0 else 1.0), along * offset)
			if at.is_finite():
				found[i] = true
				if i == 0:
					span_lo = at.dot(span_axis)
				else:
					span_hi = at.dot(span_axis)
				break
	return found


## Strung between two walls, or ceiling and floor, with an arm on each. Up/down
## (between ceiling and floor: left/right) moves along them, arm over arm,
## swinging from side to side; the other two keys move over toward either one.
## Let go with one side and the other pulls you to its surface.
func state_span(delta: float) -> void:
	var ix := _player._input_x()
	var iy := _player._input_y()
	var walls := span_axis == Vector2.RIGHT
	var along := span_axis.orthogonal().abs()
	var move := float(iy if walls else ix)
	var toward := float(ix if walls else iy)
	var found := _find_span_surfaces()
	for i in 2:
		if not found[i]:
			for arm in _arms_toward(span_axis * (-1.0 if i == 0 else 1.0)):
				unplant(arm)
	var lo := _arms_toward(-span_axis).size() > 0
	var hi := _arms_toward(span_axis).size() > 0
	var half := absf(span_axis.dot(_player.body_size * 0.5))
	if not lo and not hi:
		_player.state = State.NORMAL
		if walls and not found[0] and not found[1] and iy < 0:
			_player.velocity.y = -_player.ledge_pop_velocity  # out of the top
		return
	if lo != hi:
		var side := -1.0 if lo else 1.0
		start_lean(-span_axis * side)
		_lean_home = along * _player.global_position.dot(along) + span_axis * ((span_lo if lo else span_hi) - side * half)
		return
	_player._turn_to(ix)
	_player._refresh_air_moves()

	if _player._jump_buffer_t > 0.0:
		let_go()
		_player.state = State.NORMAL
		_player.velocity.x = ix * _player.run_speed
		_player._jump_off(_player.wall_jump_lift)
		return
	if _player._tapped("dash") and _player._try_dash():
		return
	_player._use_arms()
	if _player.state != State.SPAN:
		return
	if walls and iy > 0 and _player.is_on_floor():
		_player.state = State.NORMAL
		return

	var speed := _player.run_speed
	if walls:
		speed = _player.climb_up_speed if iy < 0 else _player.climb_down_speed
	speed *= _player._holder_speed_mult()  # no bonus for planted arms: it takes two just to hang here
	var pace := move * speed
	if move != 0.0:
		# Each arm in turn hauls us along and over to its side
		_span_phase += TAU * speed * delta / _span_stride(speed)
		pace *= 1.0 + 0.3 * cos(_span_phase * 2.0)
	pace = lerpf(_player.velocity.dot(along), pace, 1.0 - exp(-18.0 * delta))
	var room := maxf((span_hi - span_lo) * 0.5 - half - 2.0, 0.0)
	var sway := sin(_span_phase) * minf(_player.span_sway, room) if move != 0.0 else 0.0
	var want := clampf((span_lo + span_hi) * 0.5 + toward * room * 0.7 + sway, span_lo + half, maxf(span_hi - half, span_lo + half))
	_player.velocity = along * pace + span_axis * clampf((want - _player.global_position.dot(span_axis)) * 16.0, -320.0, 320.0)


## Distance covered in one full swing, there and back: longer when you're fast.
func _span_stride(speed: float) -> float:
	return 70.0 + speed * 0.18
