@tool
class_name Current
extends Node2D
## A stream: water that moves, and takes along whatever is in it (you, creatures, pebbles,
## snacks). You keep your own speed in it, and the stream's comes on top. So one that blows
## up at 400 carries you, because you only sink at about 245, but not if you dive (Fast fall).
## From TEARS on it's so strong that nobody can hold on to a wall or the ground in it. Only
## rings hold.
## It comes out of its origin and blows up. Turn it to blow somewhere else. Where two of
## them overlap, both push. Walls don't stop it: make it as long as it should be.

const TEARS := 300.0
const FADES_OVER := 96.0
const COLOR := Color(0.62, 0.88, 1.0)

@export var size := Vector2(128, 320):  ## how wide it is, and how far it reaches
	set(value):
		size = value.max(Vector2(32, 32))
		queue_redraw()
@export var speed := 400.0:  ## in px per second. Under 245 you can still sink through it
	set(value):
		speed = value
		queue_redraw()

static var _all: Array[Current] = []  # in the room right now


func _enter_tree() -> void:
	if not Engine.is_editor_hint():
		_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


## How the water moves at this point.
static func at(point: Vector2) -> Vector2:
	var flow := Vector2.ZERO
	for current in _all:
		if current.reaches(point):
			flow += current.flow() * current.strength(point)
	return flow


func reaches(point: Vector2) -> bool:
	return Rect2(-size.x * 0.5, -size.y, size.x, size.y).has_point(to_local(point))


## 1, but less and less near its end: whoever is carried there comes to rest instead of
## bobbing up and down.
func strength(point: Vector2) -> float:
	return clampf((to_local(point).y + size.y) / FADES_OVER, 0.0, 1.0)


func flow() -> Vector2:
	return -global_transform.y.normalized() * speed


# Placeholder art: streaks that drift along (see current.gdshader)
func _draw() -> void:
	var left := -size.x * 0.5
	(material as ShaderMaterial).set_shader_parameter("size", size)
	(material as ShaderMaterial).set_shader_parameter("speed", speed)
	draw_colored_polygon(PackedVector2Array([Vector2(left, 0), Vector2(-left, 0), Vector2(-left, -size.y), Vector2(left, -size.y)]), COLOR,
		PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]))
