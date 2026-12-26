class_name Squeezing
extends Node
## Slipping into holes, through to the next one, and out again (the ability SQUEEZE; the
## holes themselves are in world/hole.gd). You also rest in one at a save point. Its numbers
## are on the Player node, under "Holes".

const LONG_WAY := 2600.0  # px, about three seconds
const State := Player.State
const REACH := Vector2(24, 32)  # how close to a hole you have to be, sideways and up/down
const AIM_TIME := 0.05  # inside a hole: time to press a second key for a diagonal
const PUFF_COLOR := Color(0.16, 0.07, 0.24)

var inside: Hole = null  # the one we're in
var heading_for: Hole = null  # the one we're squeezing through to
var inside_t := 0.0
var cooldown := 0.0  # before we can go in again
var _near: Hole = null  # we could go in there right now
var _waiting := false  # in there until we move: resting, or where the game starts
var _wait_ready := false  # no direction held any more since then
var _aim := Vector2.ZERO
var _aim_t := 0.0

@onready var _player: Player = get_parent()


## The hole we could slip into right now lights up.
func look_for_holes() -> void:
	var closest: Hole = null
	if Game.has(Abilities.SQUEEZE) and cooldown <= 0.0 and not _player.carrying.is_eating() \
			and _player.state in [State.NORMAL, State.CLING, State.CEILING, State.LEAN, State.SPAN, State.HANG]:
		var shortest := INF
		for hole: Hole in get_tree().get_nodes_in_group("holes"):
			var distance := _distance_to(hole)
			if distance < shortest and hole.leads_somewhere():
				shortest = distance
				closest = hole
	if closest == _near:
		return
	if is_instance_valid(_near):
		_near.hint(false)
	_near = closest
	if _near != null:
		_near.hint(true)


## How far it is to where we'd slip in, or INF if that's out of reach.
func _distance_to(hole: Hole) -> float:
	var way := hole.global_position + hole.out * Hole.RADIUS * 1.2 - _player.global_position
	return way.length() if absf(way.x) <= REACH.x and absf(way.y) <= REACH.y else INF


## Up was pressed. At a hole we don't fit through, or that leads nowhere, it shows that we tried.
func try_enter() -> void:
	if _near != null:
		enter(_near)
		return
	if cooldown > 0.0 or _player.state not in [State.NORMAL, State.CLING]:
		return
	for hole: Hole in get_tree().get_nodes_in_group("holes"):
		if _distance_to(hole) < INF:
			cooldown = 0.3
			hole.refuse()
			return


## Inside, nothing can touch us and we can't do anything either.
func enter(hole: Hole) -> void:
	_player.tentacles.cancel()
	for arm in _player._arms:
		arm.vanish()
	_near = null
	_player.state = State.IN_HOLE
	_player.velocity = Vector2.ZERO
	_player._push_t = 0.0
	_player._drop_t = 0.0
	_player.slash.active_t = 0.0
	_player.slash.fade_t = 0.0
	_player._jump_buffer_t = 0.0
	_player.collision_layer = 0
	_player.collision_mask = 0
	_player.visual.visible = false
	_aim = Vector2(_player._key_x(), _player._key_y())  # what's held down already doesn't count
	_aim_t = INF
	_puff()
	_arrive(hole)
	if _goes_elsewhere():
		return
	var others := hole.connected()
	for other in others:
		other.hint(others.size() > 1)
	if others.size() == 1:
		_squeeze_to(others[0])


## Look out for as long as you like, a direction brings you out. (Only one you press from
## now on, not one you're still holding.) For resting, and where the game starts.
func wait_in(hole: Hole) -> void:
	enter(hole)
	_waiting = true
	_wait_ready = false


func _arrive(hole: Hole) -> void:
	inside = hole
	heading_for = null
	inside_t = 0.0  # a new breath at every hole
	_player.global_position = hole.global_position
	hole.hint(false)
	hole.peek(true)


## The hole we're in leads to another level, so off we go.
func _goes_elsewhere() -> bool:
	if inside.target_level == "":
		return false
	Game.travel(inside.target_level, inside.target_gate, _player)
	return true


func _come_to(hole: Hole) -> void:
	_arrive(hole)
	if not _goes_elsewhere() and inside.connected().size() == 1:
		leave()


## A long way is a moment of darkness: nobody wants to see all of the room rush past.
func _squeeze_to(hole: Hole) -> void:
	inside.peek(false)
	inside.hint(hole.connected().size() > 1)
	if _player.global_position.distance_to(hole.global_position) < LONG_WAY:
		heading_for = hole
		return
	Game.blink(func() -> void:
		_come_to(hole)
		_player.camera.reset_smoothing())


## Point at another hole to go there, jump to come out. There isn't enough air in
## there to stay for long.
func state_in_hole(delta: float) -> void:
	_player.velocity = Vector2.ZERO
	_player._refresh_air_moves()
	inside_t += delta
	if heading_for != null:
		_player.global_position = _player.global_position.move_toward(heading_for.global_position, _player.hole_speed * delta)
		if _player.global_position == heading_for.global_position:
			_come_to(heading_for)
		return
	var aim := Vector2(_player._key_x(), _player._key_y())
	if _waiting:
		if aim == Vector2.ZERO:
			_wait_ready = not Game.is_travelling()
		elif _wait_ready:
			leave()
		return
	if _player._jump_buffer_t > 0.0 or inside_t >= _player.hole_max_time:
		leave()
		return
	if aim != _aim:
		_aim = aim
		_aim_t = 0.0
	_aim_t += delta
	if aim != Vector2.ZERO and is_finite(_aim_t) and _aim_t >= AIM_TIME:
		_aim_t = INF  # once for each press
		var next := inside.towards(aim)
		if next != null:
			_squeeze_to(next)


## Pops out where there's room: into the room from a wall, upward otherwise.
func leave() -> void:
	var hole := inside
	var out := hole.out
	var spot := hole.global_position
	for far in range(0, 80, 4):
		spot = hole.global_position + (out if out != Vector2.ZERO else Vector2.UP) * far
		if _player._free_at(spot):
			break
	inside = null
	heading_for = null
	_waiting = false
	hole.peek(false)
	for other in hole.connected():
		other.hint(false)
	cooldown = _player.hole_cooldown
	_player.global_position = spot
	_player.collision_layer = Player.LAYER_PLAYER
	_player.collision_mask = Player.GROUND
	_player.visual.visible = true
	_player.state = State.NORMAL
	_player.make_safe(_player.hole_exit_grace)
	_player._can_cut_jump = false
	_player.velocity.x = out.x * _player.hole_exit_speed if out.x != 0.0 else _player._key_x() * _player.run_speed
	if hole.step_out:
		_player.velocity.x = 0.0
		_player.move_and_collide(Vector2(0, Hole.RADIUS))
	elif out.y <= 0.0 and _player._key_y() <= 0:
		_player._start_push(_player._jump_velocity * _player.hook_jump_lift)
	_player._jump_buffer_t = 0.0
	if _player.velocity.x != 0.0 or _player._key_x() != 0:
		_player.facing = 1 if _player.velocity.x + _player._key_x() > 0.0 else -1
	_puff(spot)
	_player.visual.squash(Vector2(0.6, 1.4))


func _puff(at := _player.global_position) -> void:
	Puff.pop(_player.get_parent(), at, PUFF_COLOR, 12, _player.body_size * 0.4)
