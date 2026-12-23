class_name Anemone
extends Creature
## Sea anemone. Never moves, can't be killed, and stings whatever touches it. But hit it (a
## slash, or throw something in) and it pulls its arms in for a while: then it's soft, and
## throws you up when you land on it.

@export var closed_time := 4.0
@export var bounce_height := 210.0

var _closed_t := 0.0
var _look_t := randf() * TAU
var _squash := 0.0

@onready var _arms: Node2D = $Visual/Arms


func is_closed() -> bool:
	return _closed_t > 0.0


func take_hit(_damage: int, _direction: Vector2) -> void:
	_closed_t = closed_time
	_flash_t = 0.12
	Puff.pop(get_parent(), global_position, visual.color, 6, _half * 0.6)


func prick(player: Player) -> void:
	if not is_closed():
		player.take_damage(contact_damage, global_position, self)


func _think(delta: float) -> void:
	_closed_t -= delta
	_bar_root.visible = false
	if is_closed() and _landed_on(Rect2(global_position + Vector2(-_half.x, -_half.y - 6.0), Vector2(_half.x * 2.0, 16.0))):
		_player.bounce(bounce_height)
		_squash = 1.0


func _walk_speed() -> float:
	return 0.0


func _touch_hurts() -> bool:
	return not is_closed()


func _animate(delta: float) -> void:
	_look_t += delta * 1.6
	_squash = Water.ease_to(_squash, 0.0, 6.0, delta)
	var out := 1.0 if not is_closed() else 0.25 + 0.2 * smoothstep(0.7, 0.0, _closed_t) * absf(sin(_closed_t * 20.0))
	visual.scale = Vector2(1.0 + 0.25 * _squash, 1.0 - 0.3 * _squash)
	_arms.scale = _arms.scale.lerp(Vector2(1.0, out), 1.0 - exp(-14.0 * delta))
	var i := 0
	for arm: Node2D in _arms.get_children():
		i += 1
		arm.rotation = sin(_look_t + i * 0.8) * 0.16
