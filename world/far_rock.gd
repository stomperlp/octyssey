@tool
class_name FarRock
extends Node2D
## A rock far away in the background, a bit lighter than the water. Only for looks. The origin
## is at its foot. `look` gives you another one of the same size.

const SHAPE: Array[Vector2] = [Vector2(-1, 0), Vector2(-0.7, 0.35), Vector2(-0.5, 0.4), Vector2(-0.35, 0.75), Vector2(-0.1, 1),
	Vector2(0.15, 0.95), Vector2(0.3, 0.6), Vector2(0.65, 0.45), Vector2(0.8, 0.2), Vector2(1, 0)]

@export var size := Vector2(300, 800):
	set(value):
		size = value
		queue_redraw()
@export_range(0, 50) var look := 0:
	set(value):
		look = value
		queue_redraw()
@export var color := Color(0.1, 0.24, 0.33, 0.55):
	set(value):
		color = value
		queue_redraw()


func _draw() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = look + 5
	var side := 1.0 if random.randf() < 0.5 else -1.0
	var points := PackedVector2Array()
	for point in SHAPE:
		var off := Vector2(random.randf_range(-0.07, 0.07), random.randf_range(-0.06, 0.06)) if point.y > 0.0 else Vector2.ZERO
		points.append(Vector2((point.x + off.x) * side * size.x * 0.5, -maxf(point.y + off.y, 0.02 if point.y > 0.0 else 0.0) * size.y))
	draw_colored_polygon(points, color)
