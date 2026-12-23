class_name ShockWave
extends Node2D
## Runs along the floor from where something heavy came down (see Radula). Jump over it.
## Its origin is on the floor.

const HEIGHT := 34.0
const COLOR := Color(0.75, 0.8, 0.95, 0.9)

var speed := 400.0  ## negative: to the left
var left := 0.0  ## where the room ends
var right := 0.0
var _t := 0.0


func _ready() -> void:
	add_to_group(Hitbox.GROUP)


func hitboxes() -> Array[Hitbox]:
	return [Hitbox.box(global_position - Vector2(0, HEIGHT * 0.375), Vector2(18, HEIGHT * 0.75))]


func _physics_process(delta: float) -> void:
	_t += delta
	position.x += speed * delta
	queue_redraw()
	if global_position.x < left or global_position.x > right:
		queue_free()
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	if hitboxes()[0].touches(player.hurtbox):
		player.take_damage(1, global_position - Vector2(signf(speed) * 20.0, 0.0), self)


func blocked(_at: Vector2) -> void:
	queue_free()


func _draw() -> void:
	var way := signf(speed)
	var tall := HEIGHT * minf(1.0, _t * 8.0) * (0.9 + 0.1 * sin(_t * 40.0))
	draw_colored_polygon(PackedVector2Array([Vector2(-way * 34.0, 0), Vector2(-way * 12.0, -tall * 0.55), Vector2(way * 4.0, -tall), Vector2(way * 9.0, -tall * 0.4), Vector2(way * 12.0, 0)]), COLOR)
