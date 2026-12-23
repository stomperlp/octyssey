class_name HitboxDebug
extends Node2D
## Debug overlay (F6 by default): the actual hitboxes and nothing else.
##   red     hurts you right now
##   white   hurts others right now: your slash, a thrown rock
##   pink    your tentacle, while it's looking for something to grab
##   green   you
##   orange  can be hit
## Red, white and pink come from the same areas the game checks (see Hitbox), the others
## from the real collision shapes. Does nothing while hidden.

const KIND_COLORS := {
	Hitbox.Kind.HURTS_YOU: Color(1.0, 0.2, 0.25),
	Hitbox.Kind.YOURS: Color.WHITE,
	Hitbox.Kind.TENTACLE: Color(1.0, 0.45, 0.8),
}
const YOU := Color(0.3, 1.0, 0.4)
const TARGET := Color(1.0, 0.65, 0.2)
const REFRESH_TIME := 0.25  # how often to look for new shapes in the level

var _shapes: Array[CollisionShape2D] = []
var _refresh_t := 0.0


func _ready() -> void:
	z_index = 100
	visible = Debug.hitboxes
	Debug.hitboxes_toggled.connect(func() -> void: visible = Debug.hitboxes)


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = REFRESH_TIME
		_shapes.clear()
		for node in get_parent().find_children("*", "CollisionShape2D", true, false):
			if _color_of(node.get_parent()) != Color.TRANSPARENT:
				_shapes.append(node as CollisionShape2D)
	queue_redraw()


func _draw() -> void:
	for node in _shapes:
		if not is_instance_valid(node) or node.disabled or node.shape == null:
			continue
		var body := node.get_parent() as CollisionObject2D
		if body.collision_layer != 0 and (body.is_visible_in_tree() or body is Player):
			_draw_shape(node.shape, node.global_transform, _color_of(body))
	for hitbox in live():
		_draw_shape(hitbox.shape, hitbox.place, KIND_COLORS[hitbox.kind])


## Everything in this level that hits right now.
func live() -> Array[Hitbox]:
	var all: Array[Hitbox] = []
	for thing in get_tree().get_nodes_in_group(Hitbox.GROUP):
		if get_parent().is_ancestor_of(thing):
			all.append_array(thing.call("hitboxes"))
	all.sort_custom(func(a: Hitbox, b: Hitbox) -> bool: return a.kind > b.kind)  # red on top
	return all


## Transparent: it neither hits nor can be hit.
func _color_of(body: Node) -> Color:
	if body is Player:
		return YOU
	if body is Spikes:
		return KIND_COLORS[Hitbox.Kind.HURTS_YOU]
	if body is PhysicsBody2D and (body.has_method("take_hit") or body is Breakable):
		return TARGET
	return Color.TRANSPARENT


func _draw_shape(shape: Shape2D, place: Transform2D, color: Color) -> void:
	var outline := place * _outline(shape)
	if outline.size() < 3:
		return
	draw_colored_polygon(outline, Color(color, 0.15))
	outline.append(outline[0])
	draw_polyline(outline, color, 1.5)


func _outline(shape: Shape2D) -> PackedVector2Array:
	var points := PackedVector2Array()
	if shape is RectangleShape2D:
		var half := (shape as RectangleShape2D).size * 0.5
		points = [-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]
	elif shape is ConvexPolygonShape2D:
		points = (shape as ConvexPolygonShape2D).points
	elif shape is CircleShape2D or shape is CapsuleShape2D:
		var radius: float = shape.get("radius")
		var straight := (shape as CapsuleShape2D).height * 0.5 - radius if shape is CapsuleShape2D else 0.0
		for i in 32:
			var out := Vector2.from_angle(TAU * (i + 0.5) / 32.0)
			points.append(out * radius + Vector2(0, straight * signf(out.y)))
	return points
