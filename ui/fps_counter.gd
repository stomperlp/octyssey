class_name FpsCounter
extends Label
## Frames per second, in the bottom right corner. Turned on in the settings.


func _ready() -> void:
	position = Vector2(1200, 694)
	size = Vector2(72, 20)
	horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", 14)
	Settings.reloaded.connect(_refresh)
	_refresh()


func _refresh() -> void:
	visible = Settings.get_value("general", "show_fps", false)
	set_process(visible)


func _process(_delta: float) -> void:
	text = "%d fps" % Engine.get_frames_per_second()
