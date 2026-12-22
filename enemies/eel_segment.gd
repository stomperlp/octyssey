class_name EelSegment
extends AnimatableBody2D
## One piece of the eel: the head, a body piece or the tail. Hitting any of them
## hurts the eel. What a tentacle does with it is up to `grip`:
##   BITES     (head) you pull yourself right into its jaws
##   CARRIES   (tail) you hang on and get dragged along, and can slash away at it
##   SLIPPERY  (body) the tentacle slides off
## Its look and size are edited in eel.tscn.

enum Grip { SLIPPERY, BITES, CARRIES }

@export var grip := Grip.SLIPPERY

var velocity := Vector2.ZERO  # worked out by the eel; whoever hangs on moves along with it
var out := true  # not inside a hole

@onready var eel: Eel = get_parent()
@onready var shape: CollisionShape2D = $CollisionShape2D
@onready var visual: Node2D = $Visual


func _ready() -> void:
	collision_layer = Player.LAYER_ENEMIES
	collision_mask = 0
	sync_to_physics = false


## Called by slashes and by rocks that hit.
func take_hit(damage: int, _dir: Vector2) -> void:
	eel.take_damage(damage)


func set_out(on: bool) -> void:
	out = on
	visible = on
	set_solid(on)


func set_solid(on: bool) -> void:
	collision_layer = Player.LAYER_ENEMIES if on else 0


# ---------------------------------------------------------------- tentacle API
# (what Player needs to pull itself to something and hang on, see _state_latch)

func grab() -> void:
	pass


func is_slippery() -> bool:
	return grip == Grip.SLIPPERY


func slip() -> void:
	eel.squirm()


## You got here: the head bites, the tail lets you.
func latched_on(player: Player) -> void:
	if grip == Grip.BITES:
		eel.bite_grabber(player)


func can_hang_on() -> bool:
	return out and eel.is_out()


func half_size() -> Vector2:
	var size := (shape.shape as RectangleShape2D).size * 0.5
	var turn := absf(sin(global_rotation))
	return size.lerp(Vector2(size.y, size.x), turn)


func drawn_rect(_side := 0) -> Rect2:
	return Rect2(-half_size(), half_size() * 2.0)


func set_arms(_count: int) -> void:
	pass


func stagger(_duration: float) -> void:
	pass


func is_pinned() -> bool:
	return false


func can_be_carried() -> bool:
	return false
