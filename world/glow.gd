@tool
class_name Glow
extends Node2D
## Something that glows in dark rooms (see Level.darkness): a clump of little glowing
## mushrooms. In a bright room it's just those. Its origin is on the floor (turn it for walls).
## A slash or a tentacle lashing through it bursts the caps. The stems stay and glow a
## little, so nowhere goes pitch dark, and next time you come in it has grown back.

const MIDDLE := Vector2(0, -14)
const RADIUS := 14.0
const STUMP_GLOW := 0.35  # of its light is left once it's cut
const FADE_TIME := 0.5

@export var reach := 150.0  ## how far its light goes
@export var color := Color(0.45, 0.95, 0.85)  ## of the plant and its light

static var _texture: GradientTexture2D

var _t := randf() * TAU
var _light: PointLight2D
var _strength := 1.0

var is_cut := false

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	_visual.modulate = color
	if not Engine.is_editor_hint():
		_light = light(reach, color, 0.9)
		_light.position = MIDDLE
		add_child(_light)
		add_to_group("mushrooms")


func _process(delta: float) -> void:
	if _light != null:
		_t += delta
		_light.energy = (0.9 + 0.1 * sin(_t * 1.3)) * _strength
		_visual.skew = 0.06 * sin(_t * 0.9)  # sways in the water, just barely


func cut() -> void:
	if is_cut:
		return
	is_cut = true
	for cap: String in ["Cap1", "Cap2", "Cap3"]:
		(_visual.get_node(cap) as CanvasItem).visible = false
	Puff.pop(get_parent(), to_global(MIDDLE + Vector2(0, -4)), color, 18, Vector2(11, 6))
	create_tween().tween_property(self, "_strength", STUMP_GLOW, FADE_TIME)


## A slash: everything in this box is cut.
static func cut_in(tree: SceneTree, box: Rect2) -> void:
	for clump: Glow in tree.get_nodes_in_group("mushrooms"):
		var middle := clump.to_global(MIDDLE)
		if middle.distance_to(middle.clamp(box.position, box.end)) < RADIUS:
			clump.cut()


## A tentacle: everything on the way is.
static func cut_along(tree: SceneTree, from: Vector2, to: Vector2) -> void:
	for clump: Glow in tree.get_nodes_in_group("mushrooms"):
		var middle := clump.to_global(MIDDLE)
		if middle.distance_to(Geometry2D.get_closest_point_to_segment(middle, from, to)) < RADIUS:
			clump.cut()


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
