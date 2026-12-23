class_name Slug
extends Creature
## Sea slug that crawls along whatever it's on: over edges, up walls and along ceilings, all
## the way around. Place it near a surface, it finds its own way there. Knocked or pulled off
## it sinks to the ground and goes on from there.

const FIND_REACH := 60.0  # it looks this far for something to sit on
const SNUG := 6.0  # how far below its belly the ground may be

@export var roam := 0.0  ## turns around this far from where it sat down. 0: goes all the way round

var _went := 0.0  # how far that is right now, to the left or right
var _up := Vector2.UP  # away from what it's on
var _stuck := false
var _settled := false  # looked for something to sit on
var _behind := Vector2.ZERO  # how far the picture still has to catch up, after a corner
var _look_t := randf() * TAU
var _surface_query := PhysicsRayQueryParameters2D.new()


func _ready() -> void:
	super()
	_surface_query.collision_mask = Player.SOLID | Player.LAYER_BREAKABLE


## Onto the nearest surface.
func _settle() -> void:
	_settled = true
	var best := FIND_REACH
	for down: Vector2 in [Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT]:
		var found := _feel(global_position, down, FIND_REACH)
		if not found.is_empty() and global_position.distance_to(found["position"]) < best:
			best = global_position.distance_to(found["position"])
			_sit(found["position"], -down)


func _sit(at: Vector2, up: Vector2) -> void:
	_up = up
	if not _stuck:
		_went = 0.0
	_stuck = true
	velocity = Vector2.ZERO
	global_position = at + up * _half.y


func _feel(from: Vector2, way: Vector2, reach: float) -> Dictionary:
	_surface_query.from = from
	_surface_query.to = from + way * reach
	return get_world_2d().direct_space_state.intersect_ray(_surface_query)


func _on_foot(delta: float) -> void:
	if not _settled:
		_settle()
	if _stuck and not _thrown and _stagger_t <= 0.0:
		_crawl(speed * grip_mult() * delta)
		return
	_stuck = false
	super(delta)
	if is_on_floor() and not _thrown and _stagger_t <= 0.0 and _knock_t <= 0.0:
		var ground := _feel(global_position, Vector2.DOWN, _half.y + SNUG)
		if not ground.is_empty():  # (not on a plank)
			_sit(ground["position"], Vector2.UP)


func _crawl(step: float) -> void:
	_went += step * _dir
	if roam > 0.0 and absf(_went) > roam and signf(_went) == _dir:
		_dir = -_dir
	var before := global_position
	var along := Vector2(-_up.y, _up.x) * _dir
	var ahead := _feel(global_position, along, _half.y + step)
	if _spikes_at(global_position + along * (_half.y + 8.0) - _up * (_half.y - 4.0)):
		_dir = -_dir
	elif not ahead.is_empty():
		var corner: Vector2 = ahead["position"] - along * _half.y
		if _feel(ahead["position"] - along, -along, _half.y * 2.0).is_empty() and _feel(corner, _up, _half.y * 2.0).is_empty():
			_sit(ahead["position"], -along)  # up the wall
		else:
			_dir = -_dir  # too narrow in there, or no way on: it would never get out again
	else:
		global_position += along * step
		var ground := _feel(global_position, -_up, _half.y + SNUG)
		if not ground.is_empty():
			global_position = ground["position"] + _up * _half.y
		else:
			# Around the edge: the side of what we were on is right behind us, just below
			var side := _feel(global_position - _up * (_half.y + 3.0), -along, _half.y * 2.0)
			if side.is_empty():
				_stuck = false
			elif not _feel(side["position"] + along, along, _half.y * 2.0).is_empty():
				global_position = before
				_dir = -_dir
			else:
				_sit(side["position"], along)
	_behind += before - global_position


func _spikes_at(point: Vector2) -> bool:
	_hazard_query.position = point
	return not get_world_2d().direct_space_state.intersect_point(_hazard_query, 1).is_empty()


func take_hit(damage: int, dir: Vector2) -> void:
	_stuck = false
	super(damage, dir)


func grab() -> void:
	_stuck = false
	super()


## Slides around corners instead of jumping, and ripples as it goes.
func _animate(delta: float) -> void:
	_look_t += delta * 7.0
	_behind = _behind.lerp(Vector2.ZERO, 1.0 - exp(-14.0 * delta)) if _stuck else Vector2.ZERO
	visual.position = _behind.limit_length(24.0)
	var turn := _up.angle() + PI * 0.5 if _stuck else 0.0
	visual.rotation = lerp_angle(visual.rotation, turn, 1.0 - exp(-14.0 * delta))
	visual.scale = Vector2((1.0 + 0.07 * sin(_look_t)) * _dir, 1.0 - 0.07 * sin(_look_t))
