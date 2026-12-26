@tool
class_name Distance
extends Node2D
## The reef far away behind everything: rows of rocks, arches and corals that move slower than
## what's near, so it looks deep. One node is one row; use two or three. Only for looks.
## The origin is where they stand: in the middle of the room, and so far below it that you
## never see their feet.

@export var width := 20000.0:  ## of the room
	set(value):
		width = value
		queue_redraw()
@export_range(0.05, 1.0, 0.05) var nearness := 0.3:  ## how much it moves: 0 not at all, 1 like everything else
	set(value):
		nearness = value
		queue_redraw()
@export var tall := 900.0:  ## the highest of them, in px
	set(value):
		tall = value
		queue_redraw()
@export var color := Color(0.09, 0.24, 0.35):
	set(value):
		color = value
		queue_redraw()
@export_range(0, 50) var look := 0:
	set(value):
		look = value
		queue_redraw()

## How much darker it gets on the way down, and over how many px (up from where it's darkest).
@export_range(0.0, 1.0, 0.05) var dims := 0.0
@export var dims_over := 2000.0
@export var darkest_at := 4000.0  ## y of the camera

var _home := Vector2.ZERO


func _ready() -> void:
	_home = position
	set_process(not Engine.is_editor_hint())


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera != null:
		var middle := camera.get_screen_center_position()
		position = _home + (middle - _home) * (1.0 - nearness)
		var dim := dims * smoothstep(darkest_at - dims_over, darkest_at, middle.y)
		self_modulate = Color(1.0 - dim, 1.0 - dim, 1.0 - dim * 0.55)  # blue goes last


func _draw() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = look + 11
	var half := width * 0.5 * nearness + 1300.0  # (so there's still something at both ends)
	var x := -half
	while x < half:
		var wide := random.randf_range(0.18, 0.5) * tall
		var high := random.randf_range(0.25, 1.0) * tall
		match random.randi() % 5:
			0, 1:
				_rock(random, x, wide, high)
			2:
				_arch(random, x, wide * 1.7, high * 0.7)
			3:
				_plates(random, x, wide, high)
			4:
				_fingers(random, x, wide, high * 0.6)
		x += wide * random.randf_range(0.7, 1.9)


## A rough column, narrower at the top.
func _rock(random: RandomNumberGenerator, x: float, wide: float, high: float) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var steps := 9
	for i in steps + 1:
		var up := i / float(steps)
		var half := wide * 0.5 * (1.0 - up * 0.62)
		left.append(Vector2(x - half * random.randf_range(0.8, 1.2), -high * up))
		right.append(Vector2(x + half * random.randf_range(0.8, 1.2), -high * up - random.randf_range(0.0, 0.03) * high))
	right.reverse()
	draw_colored_polygon(left + right, color)


func _arch(random: RandomNumberGenerator, x: float, wide: float, high: float) -> void:
	var thick := wide * random.randf_range(0.16, 0.26)
	var line := PackedVector2Array()
	for i in 13:
		var angle := PI + PI * i / 12.0
		line.append(Vector2(x + cos(angle) * wide * 0.5, sin(angle) * high - random.randf_range(0.0, thick * 0.3)))
	line.insert(0, Vector2(x - wide * 0.55, 20))
	line.append(Vector2(x + wide * 0.55, 20))
	draw_polyline(line, color, thick)
	draw_circle(line[7], thick * 0.62, color)


## A stalk with plates, like a huge table coral.
func _plates(random: RandomNumberGenerator, x: float, wide: float, high: float) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(x - wide * 0.14, 0), Vector2(x - wide * 0.06, -high), Vector2(x + wide * 0.06, -high), Vector2(x + wide * 0.16, 0)]), color)
	for i in 3:
		var up := -high * (1.0 - i * 0.27)
		var half := wide * random.randf_range(0.3, 0.62) * (1.0 + i * 0.12)
		var off := x + random.randf_range(-0.15, 0.15) * wide
		draw_colored_polygon(PackedVector2Array([Vector2(off - half, up), Vector2(off - half * 0.8, up - high * 0.03), Vector2(off + half * 0.85, up - high * 0.03),
				Vector2(off + half, up), Vector2(off + half * 0.3, up + high * 0.07), Vector2(off - half * 0.35, up + high * 0.06)]), color)


func _fingers(random: RandomNumberGenerator, x: float, wide: float, high: float) -> void:
	for i in 5:
		var foot := x + (i - 2) * wide * 0.17
		var tip := Vector2(foot + (i - 2) * wide * 0.1, -high * random.randf_range(0.5, 1.0))
		draw_line(Vector2(foot, 10), tip, color, wide * 0.13)
		draw_circle(tip, wide * 0.065, color)
