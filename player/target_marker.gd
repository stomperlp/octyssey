class_name TargetMarker
extends Node2D
## Corner brackets around whatever a free tentacle would grab right now, using the
## same choice the real grab uses. Grey: it's on its guard, a tentacle would slip off.

const WARY_COLOR := Color(0.6, 0.62, 0.7, 0.7)
const GRAB_COLOR := Color(1.0, 0.6, 0.85, 0.9)

var grab_target: Node2D
var _box := Rect2()
var _alpha := 0.0
var _t := 0.0


func _ready() -> void:
	top_level = true
	z_index = 5


func _physics_process(delta: float) -> void:
	_t += delta
	var target := grab_target if is_instance_valid(grab_target) else null
	var fade := 0.45 if target is Snack else 1.0
	_alpha = move_toward(_alpha, fade if target != null else 0.0, delta * 8.0)
	if target != null:
		var half := Vector2(9, 9)
		if target.has_method("half_size"):
			half = target.call("half_size")
		half += Vector2.ONE * (5.0 + sin(_t * 6.0))
		var box := Rect2(target.global_position - half, half * 2.0)
		if _alpha < 0.2:
			_box = box  # appears on the target instead of flying in from the last one
		var follow := 1.0 - exp(-28.0 * delta)
		_box.position = _box.position.lerp(box.position, follow)
		_box.size = _box.size.lerp(box.size, follow)
	queue_redraw()


func _draw() -> void:
	if _alpha > 0.0:
		var base := WARY_COLOR if is_instance_valid(grab_target) and grab_target is Creature and (grab_target as Creature).is_wary() else GRAB_COLOR
		var color := Color(base, base.a * _alpha)
		var arm := minf(7.0, _box.size.x * 0.3)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var at := _box.position + _box.size * corner
			var inward := Vector2.ONE - corner * 2.0
			draw_polyline(PackedVector2Array([at + Vector2(inward.x * arm, 0), at, at + Vector2(0, inward.y * arm)]), color, 2.0)
