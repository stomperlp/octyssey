class_name Scrap
extends Item
## Something to make things from, lying around (see Materials): pull it in with a tentacle,
## once per saved game. It glows a little.

const TINT := Color(1.0, 0.72, 0.42)
const SHAPE: PackedVector2Array = [Vector2(-9, 5), Vector2(-7, 0), Vector2(-3, 1), Vector2(-1, -4), Vector2(4, -2), Vector2(5, 2), Vector2(10, 3), Vector2(8, 5)]
const METAL := Color(0.55, 0.52, 0.52)

@export var gives := Materials.SCRAP
@export var amount := 1

var _t := randf() * TAU

@onready var _shine: Polygon2D = $Visual/Shine


## To put next to a number.
static func picture() -> Node2D:
	var piece := Polygon2D.new()
	piece.polygon = SHAPE
	piece.color = METAL.lightened(0.25)
	return piece


func _ready() -> void:
	super()
	if Game.recall(_fact(), false):
		reachable = false
		queue_free()
		return
	var light := Glow.light(60.0, TINT, 0.7)
	add_child(light)


func _process(delta: float) -> void:
	_t += delta
	_shine.modulate.a = 0.35 + 0.3 * sin(_t * 2.2)


func _take(by: Player) -> void:
	Game.remember(_fact(), true)
	Game.gain_material(gives, amount)
	Puff.pop(by.get_parent(), by.global_position, TINT, 14, Vector2(8, 4))
	queue_free()
