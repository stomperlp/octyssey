class_name GuiScale
extends Node
## Put one of these under a CanvasLayer (GuiScale.add) and everything on it grows and
## shrinks with the GUI size from the settings, staying where it is around `pivot`.

const SCREEN := Vector2(1280, 720)

var pivot := Vector2.ZERO


static func add(layer: CanvasLayer, around := Vector2.ZERO) -> void:
	var node := GuiScale.new()
	node.pivot = around
	layer.add_child(node)


static func amount() -> float:
	return clampf(Settings.get_value("display", "gui_scale", 1.0), 0.5, 2.0)


func _ready() -> void:
	Settings.reloaded.connect(_apply)
	_apply()


func _apply() -> void:
	var layer := get_parent() as CanvasLayer
	layer.scale = Vector2.ONE * amount()
	layer.offset = pivot * (1.0 - amount())
