class_name Fish
extends Snack
## A regular little fish. Swims back and forth around where it was placed. Snatch it
## with a tentacle and eat it for ink. Other things may be after it too: the eel heals
## itself with them. Comes back after respawn_time.
## With a big jar nearby (a Pot that's a `shelter`) it's shy: when you get close it slips in
## and only peeks out until you've gone. Take the jar, or break it, and it shoots out.

const SHY := 150.0  # px. An arm reaches it from a bit closer than that, so be quick
const CALM := 230.0  # it comes out again once you're this far away...
const WAIT := 1.6  # ...for this many seconds
const SHELTER_REACH := 340.0
const DASH_SPEED := 210.0
const STARTLED := 2.2  # seconds in which it doesn't find a shelter
const PEEK := 5.0  # px inside the jar...
const DEEP := 26.0  # ...and when you're right in front of it

@export var speed := 42.0  ## how fast it swims
@export var roam_distance := 90.0  ## swims this far to either side

var hunted := false  ## something's coming for it: it panics
var _dir := 1.0
var _shelter: Pot
var _inside := false
var _calm_t := 0.0
var _startled_t := 0.0
var _look_t := 0.0
var _flight := Vector2.ZERO
var _swim_t := 0.0
var _wall_ray := PhysicsRayQueryParameters2D.new()

@onready var _tail: Node2D = $Visual/Tail


func _ready() -> void:
	super()
	add_to_group("fish")
	_wall_ray.collision_mask = Player.LAYER_WORLD | Player.LAYER_SLICK
	_dir = [-1.0, 1.0].pick_random()


## Still there for the taking?
func is_about() -> bool:
	return visible and not is_held() and not _inside


func get_eaten() -> int:
	hunted = false
	_startled_t = 0.0
	return super()


func _physics_process(delta: float) -> void:
	if not is_held() and _hides(delta):
		return
	super(delta)
	_swim_t += delta * (26.0 if hunted or is_held() else 9.0)
	_tail.scale.x = 1.0 + 0.35 * sin(_swim_t)
	_visual.rotation = sin(_swim_t * 0.7) * (0.3 if hunted or is_held() else 0.06)
	if is_held():
		return
	var from_home := position.x - _home.x
	if absf(from_home) > roam_distance:
		_dir = -signf(from_home)
	_wall_ray.from = global_position
	_wall_ray.to = global_position + Vector2(_dir * 26.0, 0.0)
	if not get_world_2d().direct_space_state.intersect_ray(_wall_ray).is_empty():
		_dir = -_dir
	position.x += _dir * speed * (1.5 if hunted else 1.0) * delta
	_visual.scale = Vector2(move_toward(_visual.scale.x, _dir, delta * 8.0), 1.0)


# ---------------------------------------------------------------- hiding

## Is it on its way into a jar, in it, or shooting out of it? Then it does nothing else.
func _hides(delta: float) -> bool:
	_startled_t -= delta
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return false
	var gap := global_position.distance_to(player.global_position)
	if _inside:
		_stay_inside(player, delta)
		return true
	if _startled_t > 0.0:
		_flight = Water.drag(_flight, 1.2, delta)
		_go(_flight * delta, delta)
		return true
	if gap > SHY:
		return false
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.3
		_shelter = _find_shelter()
	if not is_instance_valid(_shelter) or not _shelter.is_quiet():
		return false
	var way := _shelter.mouth() - global_position
	_go(way.limit_length(DASH_SPEED * delta), delta)
	if way.length() < 6.0:
		_inside = true
		_calm_t = 0.0
		collision_layer = 0  # nobody gets at it in there
		z_index = -2
	return true


func _stay_inside(player: Player, delta: float) -> void:
	if not is_instance_valid(_shelter) or not _shelter.is_quiet():
		_shoot_out(player)
		return
	var gap := _shelter.global_position.distance_to(player.global_position)
	global_position = global_position.lerp(_shelter.mouth(DEEP if gap < 80.0 else PEEK), minf(1.0, 8.0 * delta))
	_visual.global_rotation = _shelter.global_rotation - PI * 0.5
	_visual.scale = Vector2(0.8, 0.8)
	_calm_t = _calm_t + delta if gap > CALM else 0.0
	if _calm_t > WAIT:
		_come_out()


## Its hiding place is gone: away from here.
func _shoot_out(player: Player) -> void:
	_come_out()
	_startled_t = STARTLED
	_flight = ((global_position - player.global_position).normalized() + Vector2(0, -0.5)).normalized() * DASH_SPEED * 1.5
	Puff.bubbles(get_parent(), global_position, 6)


func _come_out() -> void:
	_inside = false
	_shelter = null
	_drift = Vector2.ZERO
	collision_layer = Player.LAYER_SNACKS
	z_index = -1
	_visual.scale = Vector2(_dir, 1.0)
	_visual.rotation = 0.0


func _find_shelter() -> Pot:
	var best: Pot = null
	var best_gap := SHELTER_REACH
	for pot: Pot in get_tree().get_nodes_in_group(Pot.SHELTERS):
		var gap := pot.mouth().distance_to(global_position)
		if gap < best_gap and pot.is_quiet() and _is_free(pot.mouth()):
			best_gap = gap
			best = pot
	return best


func _is_free(to: Vector2) -> bool:
	_wall_ray.from = global_position
	_wall_ray.to = to
	return get_world_2d().direct_space_state.intersect_ray(_wall_ray).is_empty()


## In a hurry. It doesn't swim into walls.
func _go(step: Vector2, delta: float) -> void:
	if _startled_t > 0.0 and not _is_free(global_position + step.normalized() * (step.length() + 14.0)):
		_flight = Vector2.ZERO
		return
	global_position += step
	_swim_t += delta * 26.0
	_tail.scale.x = 1.0 + 0.35 * sin(_swim_t)
	if absf(step.x) > 0.1:
		_dir = signf(step.x)
		_visual.scale = Vector2(_dir, 1.0)
	_visual.rotation = 0.0
