class_name Scrap
extends Item
## Something to make things from, lying around (see Materials). It glows a little.

const TINT := Color(1.0, 0.72, 0.42)
const SHAPE: PackedVector2Array = [Vector2(-9, 5), Vector2(-7, 0), Vector2(-3, 1), Vector2(-1, -4), Vector2(4, -2), Vector2(5, 2), Vector2(10, 3), Vector2(8, 5)]
const METAL := Color(0.55, 0.52, 0.52)

@export var gives := Materials.SCRAP  ## which material, see Materials
@export var amount := 1  ## how many of it
@export var light_reach := 60.0  ## how far it glows in a dark room

var _t := randf() * TAU

@onready var _shine: Polygon2D = $Visual/Shine


## To put next to a number.
static func picture() -> Node2D:
	var piece := Polygon2D.new()
	piece.polygon = SHAPE
	piece.color = METAL.lightened(0.25)
	return piece


func _ready() -> void:
	if not Materials.INFO.has(gives):
		push_error("%s gives \"%s\", which isn't something to make things from (see Materials)" % [name, gives])
		queue_free()
		return
	super()
	add_child(Glow.light(light_reach, TINT, 0.7))


func _process(delta: float) -> void:
	_t += delta
	_shine.modulate.a = 0.35 + 0.3 * sin(_t * 2.2)


func _take(by: Player) -> void:
	Game.gain_material(gives, amount)
	Puff.pop(by.get_parent(), by.global_position, TINT, 14, Vector2(8, 4))
