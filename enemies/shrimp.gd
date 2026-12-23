class_name Shrimp
extends Creature
## Tiny shrimp that gets around in hops: it flattens itself, then flicks its tail and shoots off
## in an arc. Toward you, if it sees you. Between two hops it just sits there.

@export var hop := Vector2(150, 230)  ## how fast it takes off, sideways and up
@export var rest_time := 1.1  ## between two hops...
@export var tell_time := 0.35  ## ...the last bit of it flattened, so you see it coming
@export var notice := Vector2(260, 130)

var _rest_t := randf_range(0.4, 1.2)


func _think(delta: float) -> void:
	if not is_on_floor() or _held or _thrown or _knock_t > 0.0:
		return
	_rest_t -= delta * grip_mult()
	if _rest_t > tell_time:
		return
	if _player_within(notice):
		_dir = _player_side()
	if _rest_t <= 0.0:
		_rest_t = rest_time + randf() * 0.5
		if not _lands_well():
			_dir = -_dir
		if _lands_well():
			velocity = Vector2(hop.x * _dir, -hop.y)


## No wall in the way, and ground without spikes over there.
func _lands_well() -> bool:
	if test_move(global_transform.translated(Vector2(0, -10)), Vector2(_dir * 40.0, 0.0)):
		return false
	for far: float in [60.0, 120.0]:
		_floor_query.from = global_position + Vector2(_dir * far, -8.0)
		_floor_query.to = _floor_query.from + Vector2(0.0, 120.0)
		var ground := get_world_2d().direct_space_state.intersect_ray(_floor_query)
		if ground.is_empty():
			return false
		_hazard_query.position = (ground["position"] as Vector2) - Vector2(0, 5)
		if not get_world_2d().direct_space_state.intersect_point(_hazard_query, 1).is_empty():
			return false
	return true


func _walk_speed() -> float:
	return 0.0


func _walk(_speed_now: float, delta: float) -> void:
	velocity.x = Water.ease_to(velocity.x, 0.0, 12.0 if is_on_floor() and velocity.y >= 0.0 else 0.3, delta)


func _animate(delta: float) -> void:
	var low := is_on_floor() and _rest_t < tell_time
	var shape := Vector2(1.25, 0.6) if low else Vector2.ONE if is_on_floor() else Vector2(1.15, 0.9)
	visual.scale = visual.scale.lerp(Vector2(shape.x * _dir, shape.y), 1.0 - exp(-20.0 * delta))
	visual.position.y = lerpf(visual.position.y, 3.0 if low else 0.0, 1.0 - exp(-20.0 * delta))
	visual.rotation = 0.0 if is_on_floor() else clampf(velocity.y * 0.002, -0.6, 0.6) * _dir
