class_name GuiScale
extends Node
## Put one of these under a CanvasLayer (GuiScale.add) and everything on it grows and
## shrinks with the GUI size from the settings, staying where it is around `pivot`.
## `most`: what fills the whole screen already can't get any bigger without being cut off.

const SCREEN := Vector2(1280, 720)

var pivot := Vector2.ZERO
var most := INF


static func add(layer: CanvasLayer, around := Vector2.ZERO, at_most := INF) -> void:
	var node := GuiScale.new()
	node.pivot = around
	node.most = at_most
	layer.add_child(node)


static func amount() -> float:
	return clampf(Settings.get_value("display", "gui_scale", 1.0), 0.5, 2.0)


func _ready() -> void:
	Settings.reloaded.connect(_apply)
	_apply()


func _apply() -> void:
	var layer := get_parent() as CanvasLayer
	var size := minf(amount(), most)
	layer.scale = Vector2.ONE * size
	layer.offset = pivot * (1.0 - size)
