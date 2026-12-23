class_name WallPrints
extends Node2D
## Round marks that suckers leave on a wall when a crowd has climbed it, so you see
## which way they went once they're gone. Goes straight up from this node.

const COLOR := Color(0.95, 0.72, 0.85, 0.5)
const EVERY := 15.0  # one pair of marks this far apart
const APPEAR_TIME := 9.0  # they show up from the bottom to the top

var height := 0.0
var _shown := 0.0  # how far up


## `at_once` when the crowd has long been through.
func climb(how_high: float, at_once := false) -> void:
	height = how_high
	_shown = height if at_once else 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if _shown < height:
		_shown = minf(height, _shown + height / APPEAR_TIME * delta)
		queue_redraw()


func _draw() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 3
	for i in int(_shown / EVERY):
		for k in 2:
			var at := Vector2(random.randf_range(-13.0, -2.0), -(i + random.randf()) * EVERY)
			var faint := random.randf_range(0.35, 1.0)
			draw_arc(at, random.randf_range(2.0, 3.6), 0.0, TAU, 10, Color(COLOR, COLOR.a * faint), 1.3)
