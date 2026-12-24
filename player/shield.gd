class_name Shield
extends Node2D
## The shell shield: the tool that blocks hits (see Tools), and the shell you see of it. Its
## numbers are on the Player node, under "Shield".

const State := Player.State

var is_up := false
var direction := Vector2.RIGHT  # where it blocks
var rest_t := 0.0  # it just blocked: further hits are free
var broken_t := 0.0  # knocked aside: it can't be raised
var _held := false  # its key was down last time we looked

@onready var _player: Player = get_parent()


func tick(delta: float) -> void:
	rest_t -= delta
	broken_t -= delta


## Physics all but stands still during a hit freeze; the shield shouldn't.
func _process(_delta: float) -> void:
	if Engine.time_scale < Game.speed:
		update()


## Up for as long as its arm's key is held. Pressing it always wins at once: it
## cuts a slash, dash or heal short, and faces the way you're holding. One tool at
## a time: no slashing from behind it (bare tentacles are fine).
func update() -> void:
	var held := false
	for arm in _player._arms:
		if arm.tool == Tools.SHIELD and _player._pressed(arm.action):
			held = true
	var pressed := held and not _held
	_held = held
	var can_raise := broken_t <= 0.0 and not _player.carrying.is_eating()
	if pressed and can_raise:
		_player.slash.cancel()
		if _player.state == State.DASH:
			_player.state = State.NORMAL
			_player.velocity = _player.velocity.limit_length(_player.run_speed)
		elif _player.state == State.HEALING:
			_player.state = _player._heal_return
		if _player.state == State.NORMAL and _player._input_x() != 0:
			_player.facing = _player._input_x()
	is_up = held and can_raise and _player.slash.active_t <= 0.0 \
			and _player.state in [State.NORMAL, State.CLING, State.CEILING, State.LEAN, State.SPAN]
	if _player.state == State.CLING:
		direction = Vector2(-_player._wall_dir, 0)  # nothing can hit us through the wall
	else:
		direction = Vector2.UP if _player._input_y() < 0 else Vector2(_player.facing, 0)
	visible = is_up
	rotation = direction.angle()


func covers(source_pos: Vector2) -> bool:
	return is_up and (source_pos - _player.global_position).dot(direction) > 0.0


## `attacker` gets told, so it can be dazed.
func block(amount: int, attacker: Node) -> void:
	if rest_t > 0.0:
		return
	rest_t = _player.shield_rest
	var cost := _player.shield_ink_cost * amount
	if _player.ink < cost:
		# Out of ink: it still stops this hit, but the shell is knocked aside
		broken_t = _player.shield_break_time
		_player.make_safe(0.5)
		_player.ink_denied.emit()
		_player.shake(8.0)
	_player.add_ink(-cost)
	if direction.x != 0.0 and _player.state == State.NORMAL:
		_player.velocity.x = -direction.x * _player.shield_recoil
		_player._control_lock_t = 0.1
	modulate = Color(3, 3, 3)
	_player.visual.squash(Vector2(0.85, 1.12))
	Game.hit_stop(0.08)
	_player.shake(5.0)
	if attacker != null and attacker.has_method("blocked"):
		attacker.call("blocked", _player.global_position)


## The flash of a blocked hit wears off.
func fade(delta: float) -> void:
	modulate = modulate.lerp(Color.WHITE, minf(1.0, 10.0 * delta))
