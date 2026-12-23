class_name InkBlob
extends Node2D
## A blob of ink that flies straight on and hurts you when it hits (see Radula).

const RADIUS := 10.0
const COLOR := Color(0.2, 0.07, 0.3)
const RIM := Color(0.75, 0.35, 0.95)

var velocity := Vector2.ZERO
var area := Rect2()  ## it bursts at the edge of this
var _t := 0.0


func _physics_process(delta: float) -> void:
	_t += delta
	global_position += velocity * delta
	queue_redraw()
	var player := get_tree().get_first_node_in_group("player") as Player
	if player != null:
		var gap := (player.global_position - global_position).abs() - player.body_size * 0.5
		if maxf(gap.x, 0.0) ** 2 + maxf(gap.y, 0.0) ** 2 < (RADIUS * 0.8) ** 2 and not player.is_untouchable():
			player.take_damage(1, global_position, self)
			_burst()
			return
	if not area.has_point(global_position):
		_burst()


## The shield stops it.
func blocked(_at: Vector2) -> void:
	pass


func _burst() -> void:
	Puff.pop(get_parent(), global_position, COLOR.lightened(0.15), 12, Vector2(5, 5))
	queue_free()


func _draw() -> void:
	var wobble := 1.0 + 0.12 * sin(_t * 20.0)
	draw_circle(Vector2.ZERO, RADIUS * wobble + 2.0, RIM)
	draw_circle(Vector2.ZERO, RADIUS * wobble, COLOR)
