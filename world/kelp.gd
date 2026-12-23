@tool
class_name Kelp
extends Node2D
## Seaweed in the background: a few long leaves that hardly move. Only for looks. The origin
## is on the floor.

const COLOR := Color(0.13, 0.4, 0.34)

@export var height := 160.0:
	set(value):
		height = value
		queue_redraw()
@export var leaves := 3:
	set(value):
		leaves = value
		queue_redraw()

var _t := randf() * TAU
var _until_drawn := 0.0


## Slow enough to be drawn ten times a second. Not at all when nobody sees it.
func _process(delta: float) -> void:
	_t += delta
	_until_drawn -= delta
	if _until_drawn <= 0.0 and not Engine.is_editor_hint():
		_until_drawn = 0.1
		var view := get_viewport_transform() * global_transform
		if get_viewport_rect().grow(height * 1.3).has_point(view.origin):
			queue_redraw()


func _draw() -> void:
	for i in leaves:
		var tall := height * (1.0 - 0.18 * ((i * 2) % 3))
		var foot := (i - (leaves - 1) * 0.5) * 13.0
		var line := PackedVector2Array()
		for step in 9:
			var up := step / 8.0
			line.append(Vector2(foot + sin(_t * 0.5 + i * 1.7 + up * 3.0) * 9.0 * up + sin(up * 6.0 + i) * 5.0, -tall * up))
		draw_polyline(line, COLOR.darkened(0.12 * i), 7.0)
