class_name PlayerCamera
extends Camera2D
## Looks a little ahead of the octopus, or halfway to something else worth seeing (see
## Player.watch), or where you want to look (hold the look key), and shakes when something hits hard. How far it can go is up to the Level.

const SHAKE_FADE := 30.0  # px per second
const LOOK := Vector2(430.0, 220.0)  # how far you can look, in px. You stay on the screen
const LOOK_PACE := 5.0

var _shake := 0.0

@onready var _player: Player = get_parent()


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount * Settings.get_value("general", "screen_shake", 1.0))


func follow(delta: float) -> void:
	var look := Vector2(_player.facing * 40.0 + clampf(_player.velocity.x * 0.1, -30.0, 30.0),
			clampf((_player.velocity.y - 150.0) * 0.15, 0.0, 70.0))  # peek down on long falls
	if _player.watch != Vector2.INF:
		look = (_player.watch - _player.global_position) * (1.0 if _player.in_scene else 0.5)
	elif _player.looking:
		look = _player.look_way() * LOOK / maxf(zoom.x, 0.1) * 1.25  # (further if you see more anyway)
	position = position.lerp(look, minf(1.0, (LOOK_PACE if _player.looking else 2.5) * delta))
	if _shake > 0.0:
		offset = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
		_shake = maxf(0.0, _shake - SHAKE_FADE * delta)
	else:
		offset = Vector2.ZERO
