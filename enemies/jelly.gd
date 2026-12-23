class_name Jelly
extends Crawler
## Jellyfish that rises in pulses and sinks again, always in the same place. The threads below
## it sting. Its bell doesn't: land on top and it throws you up, higher than you can jump.

const BELL := Vector2(40, 14)  # the part you bounce on, at its top
const RISE_TIME := 0.5  # of each pulse
const PULSE_TIME := 1.5

@export var bounce_height := 235.0
@export var travel := 70.0  ## it goes this far up and down

var _pulse_t := randf() * PULSE_TIME
var _rising := true
var _squash := 0.0

@onready var _threads: Node2D = $Visual/Threads


func _swim_velocity() -> Vector2:
	_pulse_t = fmod(_pulse_t + get_physics_process_delta_time(), PULSE_TIME)
	var off := global_position.y - _home.y
	if off < -travel * 0.5:
		_rising = false
	elif off > travel * 0.5:
		_rising = true
	var sideways := (_home.x - global_position.x) * 1.5
	if not _rising:
		return Vector2(sideways, speed * 0.6)
	return Vector2(sideways, -speed * 2.2 if _pulse_t < RISE_TIME else speed * 0.2)


func _swim_response() -> float:
	return 3.5


func _think(_delta: float) -> void:
	if _held or not is_instance_valid(_player) or _player.velocity.y <= 0.0 or _player.is_hidden() or _player.in_scene:
		return
	var feet := _player.global_position + Vector2(0, _player.body_size.y * 0.5)
	var bell := Rect2(global_position + Vector2(-BELL.x * 0.5, -_half.y - 6.0), BELL)
	if bell.grow_individual(_player.body_size.x * 0.4, 0.0, _player.body_size.x * 0.4, 0.0).has_point(feet):
		_player.bounce(bounce_height)
		velocity.y = 160.0  # gives way
		_squash = 1.0


func _animate(delta: float) -> void:
	_squash = Water.ease_to(_squash, 0.0, 6.0, delta)
	var pulse := sin(minf(_pulse_t / RISE_TIME, 1.0) * PI) if _rising else 0.0
	visual.scale = Vector2(1.0 - 0.14 * pulse + 0.3 * _squash, 1.0 + 0.14 * pulse - 0.35 * _squash)
	var i := 0
	for thread: Line2D in _threads.get_children():
		i += 1
		for p in range(1, thread.get_point_count()):
			thread.set_point_position(p, Vector2(sin(_bob_t * 1.4 + i * 1.3 + p * 0.8) * 1.3 * p, 8.0 * p * (1.0 + 0.2 * pulse)))
