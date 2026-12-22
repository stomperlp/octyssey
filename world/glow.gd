@tool
class_name Glow
extends Node2D
## Something that glows in dark rooms (see Level.darkness): a little glowing plant. In a
## bright room it's just the plant. Its origin is on the floor (turn it for walls).

@export var reach := 150.0  ## how far its light goes
@export var color := Color(0.45, 0.95, 0.85)

static var _texture: GradientTexture2D

var _t := randf() * TAU
var _light: PointLight2D


func _ready() -> void:
	$Visual.modulate = color
	if not Engine.is_editor_hint():
		_light = light(reach, color, 0.9)
		_light.position = Vector2(0, -14)
		add_child(_light)


func _process(delta: float) -> void:
	if _light != null:
		_t += delta
		_light.energy = 0.9 + 0.1 * sin(_t * 1.3)


## A soft round light.
static func light(radius: float, tint: Color, strength: float) -> PointLight2D:
	if _texture == null:
		_texture = GradientTexture2D.new()
		_texture.fill = GradientTexture2D.FILL_RADIAL
		_texture.fill_from = Vector2(0.5, 0.5)
		_texture.fill_to = Vector2(1.0, 0.5)
		_texture.width = 128
		_texture.height = 128
		_texture.gradient = Gradient.new()
		_texture.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
		_texture.gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var out := PointLight2D.new()
	out.texture = _texture
	out.texture_scale = radius / 64.0
	out.color = tint
	out.energy = strength
	return out
