class_name ThingIcon
extends Control
## Shows a picture of anything in the game world (an enemy, a pebble, a snack...).
##
## To give something real art: select its scene's root node and set `icon` in the
## Inspector. While `icon` is empty, a little portrait is drawn from the thing's
## own Polygon2D shapes (its "Visual" node), so new things show up by themselves.

const MAX_ZOOM := 2.2  # so tiny things stay a bit smaller than big ones

var texture: Texture2D
var _shapes: Array[PackedVector2Array] = []
var _colors: Array[Color] = []


## Takes the picture; the thing can change or disappear afterwards.
func show_thing(thing: Node2D) -> void:
	texture = thing.get("icon") as Texture2D
	_shapes.clear()
	_colors.clear()
	if texture == null and thing.has_node("Visual"):
		_collect(thing.get_node("Visual"), Transform2D.IDENTITY)
	show()
	queue_redraw()


func _collect(part: Node2D, xform: Transform2D) -> void:
	if part is Polygon2D and (part as Polygon2D).polygon.size() >= 3:
		_shapes.append(xform * (part as Polygon2D).polygon)
		_colors.append((part as Polygon2D).color)
	for child in part.get_children():
		if child is Node2D and (child as Node2D).visible:
			_collect(child, xform * (child as Node2D).transform)


func _draw() -> void:
	if texture != null:
		var fit := minf(size.x / texture.get_width(), size.y / texture.get_height())
		var drawn := texture.get_size() * fit
		draw_texture_rect(texture, Rect2((size - drawn) * 0.5, drawn), false)
		return
	if _shapes.is_empty():
		return
	var box := Rect2(_shapes[0][0], Vector2.ZERO)
	for shape in _shapes:
		for point in shape:
			box = box.expand(point)
	var zoom := minf(MAX_ZOOM, minf(size.x / maxf(box.size.x, 1.0), size.y / maxf(box.size.y, 1.0)))
	draw_set_transform(size * 0.5 - box.get_center() * zoom, 0.0, Vector2.ONE * zoom)
	for i in _shapes.size():
		draw_colored_polygon(_shapes[i], _colors[i])
