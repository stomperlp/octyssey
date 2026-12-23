@tool
class_name Coral
extends StaticBody2D
## A big coral. As solid as rock: stand on it, climb it, hang from it. Pick a form and a size;
## `look` gives you another one of the same kind. The origin is at its foot, in the middle.
## Turn it upside down with `hanging`, and it grows from the ceiling.
##   branches   a trunk with arms to both sides
##   table      a stalk with a wide plate on top
##   tubes      columns side by side, each of another height
##   brain      a round lump

enum Form { BRANCHES, TABLE, TUBES, BRAIN }

const THICK := 32.0  # nothing's thinner than this, so you can climb around all of it
const COLORS: Array[Color] = [Color(0.86, 0.38, 0.5), Color(0.9, 0.55, 0.3), Color(0.6, 0.42, 0.78), Color(0.82, 0.72, 0.36)]

@export var form := Form.BRANCHES:
	set(value):
		form = value
		queue_redraw()
@export var size := Vector2(160, 192):  ## all of it, in px
	set(value):
		size = value.max(Vector2(THICK, THICK))
		queue_redraw()
@export_range(0, 50) var look := 0:  ## the same kind, but another one
	set(value):
		look = value
		queue_redraw()
@export_enum("pink", "orange", "violet", "yellow") var tint := 0:
	set(value):
		tint = value
		queue_redraw()
@export var hanging := false:
	set(value):
		hanging = value
		queue_redraw()


func _ready() -> void:
	collision_layer = Player.LAYER_WORLD
	collision_mask = 0
	if Engine.is_editor_hint():
		return
	for part in parts():
		var shape := RectangleShape2D.new()
		shape.size = part.size
		var collision := CollisionShape2D.new()
		collision.shape = shape
		collision.position = part.get_center()
		add_child(collision)


## The boxes it's made of: what's solid is what you see.
func parts() -> Array[Rect2]:
	var random := RandomNumberGenerator.new()
	random.seed = look + 7
	var out: Array[Rect2] = []
	var wide := size.x
	var tall := size.y
	match form:
		Form.BRANCHES:
			out.append(Rect2(-THICK * 0.5, -tall, THICK, tall))
			var side := 1.0 if random.randf() < 0.5 else -1.0
			var y := -tall + THICK * random.randf_range(0.8, 1.6)
			while y < -THICK * 2.2:
				var reach := wide * 0.5 * random.randf_range(0.7, 1.0)
				out.append(Rect2(minf(0.0, side * reach), y, reach, THICK))
				var up := THICK * random.randf_range(0.6, 1.3)
				var tip := side * (reach - THICK * 0.5)
				out.append(Rect2(tip - THICK * 0.5, y - up, THICK, up + THICK))
				side = -side
				y += THICK * random.randf_range(2.2, 3.0)
		Form.TABLE:
			out.append(Rect2(-THICK * 0.6, -tall + THICK * 0.5, THICK * 1.2, tall - THICK * 0.5))
			out.append(Rect2(-wide * 0.5, -tall, wide, THICK))
		Form.TUBES:
			var count := maxi(roundi(wide / 40.0), 1)
			var each := wide / count
			for i in count:
				var high := tall * (1.0 if i == look % count else random.randf_range(0.35, 0.85))
				out.append(Rect2(-wide * 0.5 + i * each, -high, each, high))
		Form.BRAIN:
			out.append(Rect2(-wide * 0.5, -tall * 0.55, wide, tall * 0.55))
			out.append(Rect2(-wide * 0.38, -tall * 0.82, wide * 0.76, tall * 0.82))
			out.append(Rect2(-wide * 0.22, -tall, wide * 0.44, tall))
	if hanging:
		for i in out.size():
			out[i].position.y = -out[i].end.y
	return out


func _draw() -> void:
	var color := COLORS[tint]
	var random := RandomNumberGenerator.new()
	random.seed = look + 3
	var box := StyleBoxFlat.new()
	box.anti_aliasing = false
	var boxes := parts()
	box.set_corner_radius_all(9)
	box.bg_color = color.darkened(0.35)
	for part in boxes:
		draw_style_box(box, part)
	box.bg_color = color
	for part in boxes:
		draw_style_box(box, part.grow_individual(-3.0, -3.0, -3.0, -3.0))
	for part in boxes:
		if form == Form.TUBES:
			var mouth := part.end.y - 9.0 if hanging else part.position.y + 9.0
			draw_circle(Vector2(part.get_center().x, mouth), part.size.x * 0.26, color.darkened(0.55))
		for i in int(part.get_area() / 420.0):
			var at := part.position + Vector2(random.randf_range(0.15, 0.85), random.randf_range(0.15, 0.85)) * part.size
			if form == Form.BRAIN:
				draw_arc(at, random.randf_range(5.0, 10.0), random.randf() * TAU, random.randf() * TAU + 2.5, 8, color.darkened(0.22), 2.5)
			elif form != Form.TUBES or at.y > part.position.y + 22.0:
				draw_circle(at, 1.8, color.lightened(0.4))
