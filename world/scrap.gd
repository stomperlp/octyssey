class_name Scrap
extends Area2D
## Something to make things from, lying around (see Materials): touch it and it's yours,
## once per saved game. It glows a little. Its origin is on the floor.

const TINT := Color(1.0, 0.72, 0.42)
const SHAPE: PackedVector2Array = [Vector2(-9, 0), Vector2(-7, -5), Vector2(-3, -4), Vector2(-1, -9), Vector2(4, -7), Vector2(5, -3), Vector2(10, -2), Vector2(8, 0)]
const METAL := Color(0.55, 0.52, 0.52)

@export var gives := Materials.SCRAP
@export var amount := 1

var _t := randf() * TAU

@onready var _shine: Polygon2D = $Shine


## To put next to a number.
static func icon() -> Node2D:
	var piece := Polygon2D.new()
	piece.polygon = SHAPE
	piece.color = METAL.lightened(0.25)
	return piece


func _ready() -> void:
	collision_layer = 0
	collision_mask = Player.LAYER_PLAYER
	if Game.recall(_fact(), false):
		queue_free()
		return
	var light := Glow.light(60.0, TINT, 0.7)
	light.position = Vector2(0, -5)
	add_child(light)
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_t += delta
	_shine.modulate.a = 0.35 + 0.3 * sin(_t * 2.2)


func _on_body_entered(body: Node2D) -> void:
	if body is Player and not is_queued_for_deletion():
		Game.remember(_fact(), true)
		Game.gain_material(gives, amount)
		Puff.pop.call_deferred(get_parent(), global_position + Vector2(0, -5), TINT, 14, Vector2(8, 4))
		queue_free()


func _fact() -> StringName:
	return StringName("took %s %s" % [owner.scene_file_path.get_file() if owner != null else "", name])
