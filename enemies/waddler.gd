class_name Waddler
extends Crawler
## Like the crawler, but once it spots you it waddles toward you. It won't
## follow you off ledges, into walls or onto spikes; it waits at the edge.

@export var chase_speed := 120.0
@export var aggro_range := Vector2(320, 120)  ## how far it notices you (sideways, up/down)
@export var waddle_rate := 14.0  ## rocking speed of the walk animation

var _waddle := 0.0
var _chasing := false
var _player: Player


func _walk_speed() -> float:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
	_chasing = false
	if _player != null and is_on_floor() and not _player.is_hidden():
		var to := _player.global_position - global_position
		if absf(to.x) < aggro_range.x and absf(to.y) < aggro_range.y:
			_chasing = true
			if absf(to.x) > 4.0:
				_dir = 1 if to.x > 0.0 else -1
			# Waddle after you, but stop at ledges, walls and spikes
			return 0.0 if _blocked_ahead() or absf(to.x) <= 4.0 else chase_speed
	return super._walk_speed()


func _animate(delta: float) -> void:
	var moving := absf(velocity.x) > 5.0 and not _held
	if moving:
		_waddle += delta * waddle_rate * (1.4 if _chasing else 1.0)
		visual.rotation = sin(_waddle) * 0.2
		visual.position.y = -absf(sin(_waddle)) * 2.5
	else:
		visual.rotation = lerpf(visual.rotation, 0.0, minf(1.0, 10.0 * delta))
		visual.position.y = 0.0
