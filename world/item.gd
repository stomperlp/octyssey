class_name Item
extends StaticBody2D
## Something to take with you: scrap metal, pearls, an ability or a tool. Not solid, and
## walking over it does nothing: a bare tentacle has to grab it, and reels it in. What you
## get then is up to _take. The origin is in its middle.

signal taken

const REEL_SPEED := 700.0

@export var icon: Texture2D  ## shown in the arm's slot when grabbed; empty = drawn from its shapes

var hold_point := Vector2.ZERO  # where the arm wants it
var reachable := true:
	set(value):
		reachable = value
		collision_layer = Player.LAYER_ITEMS if reachable else 0

var _held := false
var _home := Vector2.ZERO


func _ready() -> void:
	collision_mask = 0
	reachable = reachable
	_home = position


func _physics_process(delta: float) -> void:
	if _held:
		global_position = global_position.move_toward(hold_point, REEL_SPEED * delta)


## What it's worth to whoever pulled it in.
func _take(_by: Player) -> void:
	pass


func take(by: Player) -> void:
	release_hold()
	_take(by)
	taken.emit()


func grab() -> void:
	_held = true
	hold_point = global_position


## Dropped on the way: it's back where it was.
func release_hold() -> void:
	_held = false
	position = _home


func is_held() -> bool:
	return _held


func half_size() -> Vector2:
	return ($CollisionShape2D as CollisionShape2D).shape.get_rect().size * 0.5


## Comes straight to you instead of being carried around, like food does.
func can_be_eaten() -> bool:
	return true


## For things that are only there once per saved game.
func _fact() -> StringName:
	return StringName("took %s %s" % [owner.scene_file_path.get_file() if owner != null else "", name])
