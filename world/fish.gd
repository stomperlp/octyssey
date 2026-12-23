class_name Fish
extends Snack
## A regular little fish. Swims back and forth around where it was placed. Snatch it
## with a tentacle and eat it for ink. Other things may be after it too: the eel heals
## itself with them. Comes back after respawn_time.

@export var speed := 42.0  ## how fast it swims
@export var roam_distance := 90.0  ## swims this far to either side

var hunted := false  ## something's coming for it: it panics
var _dir := 1.0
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
	return visible and not is_held()


func get_eaten() -> int:
	hunted = false
	return super()


func _physics_process(delta: float) -> void:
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
