@tool
class_name WideView
extends Node2D
## A place that's seen from further away: while the octopus is in here, the camera backs off.
## For somewhere that should feel large, like where you come out of the cave. The origin is
## in the middle.

@export var size := Vector2(1200, 800):
	set(value):
		size = value
		queue_redraw()
@export_range(0.5, 1.25, 0.05) var zoom := 0.85  ## smaller: further away. 1.25 is normal
@export_range(0.3, 6.0, 0.1) var pace := 1.1  ## how quickly it gets there

var _normal := Vector2.ZERO
var _away := false  # the camera isn't back to normal yet


func _ready() -> void:
	set_physics_process(not Engine.is_editor_hint())


func _physics_process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null or player.camera.has_meta(&"zoom_was"):  # (somebody's zooming with the debug keys)
		return
	if _normal == Vector2.ZERO:
		_normal = player.camera.zoom
	var inside := Rect2(size * -0.5, size).has_point(to_local(player.global_position))
	if not inside and not _away:
		return
	_away = true
	var to := Vector2.ONE * zoom if inside else _normal
	player.camera.zoom = player.camera.zoom.lerp(to, minf(1.0, pace * delta))
	if not inside and player.camera.zoom.distance_to(_normal) < 0.005:
		player.camera.zoom = _normal
		_away = false


func _draw() -> void:
	if Engine.is_editor_hint():
		draw_rect(Rect2(size * -0.5, size), Color(0.6, 0.85, 1.0, 0.5), false, 6.0)
