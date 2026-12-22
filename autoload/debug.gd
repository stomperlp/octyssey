extends CanvasLayer
## Everything for testing the game (autoloaded as "Debug"). Hidden until you press
## its key (F1): a small panel in the corner that lists the debug keys and every
## ability and tool there is. While it's open, the number keys give or take them.
## The keys are in settings.cfg under [debug_keys]. Exported release builds have none
## of this.

signal hitboxes_toggled

const WIDTH := 236.0
const ON := Color(0.75, 1.0, 0.8)
const OFF := Color(0.55, 0.58, 0.66)

var _rows: Array[Label] = []
var _keys: Label


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = OS.is_debug_build() and Settings.get_value("debug", "show_panel", false)
	set_process_unhandled_input(OS.is_debug_build())
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -WIDTH - 12.0
	panel.offset_right = -12.0
	panel.offset_top = 12.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.modulate.a = 0.85
	add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	panel.add_child(list)
	for what in Unlocks.all():
		_rows.append(_add_line(list))
	_keys = _add_line(list)
	_keys.modulate = OFF
	Game.unlocks_changed.connect(_refresh)
	Settings.reloaded.connect(_refresh)
	_refresh()


func _add_line(list: Control) -> Label:
	var line := Label.new()
	line.add_theme_font_size_override("font_size", 13)
	list.add_child(line)
	return line


func _refresh() -> void:
	var all := Unlocks.all()
	for i in all.size():
		_rows[i].text = " %d  %s" % [i + 1, Unlocks.title(all[i])]
		_rows[i].modulate = ON if Game.has(all[i]) else OFF
	_keys.text = " %s hitboxes   %s restart\n %s reload settings   %s close" % [
		Settings.keys_text("debug_hitboxes"), Settings.keys_text("debug_restart"),
		Settings.keys_text("debug_reload"), Settings.keys_text("debug_panel")]


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("debug_panel"):
		visible = not visible
	elif event.is_action_pressed("debug_hitboxes"):
		hitboxes_toggled.emit()
	elif event.is_action_pressed("debug_reload"):
		Settings.load_settings()
	elif event.is_action_pressed("debug_restart"):
		Game.restart()
	elif visible and event is InputEventKey:
		var i := (event as InputEventKey).physical_keycode - KEY_1
		if i >= 0 and i < mini(_rows.size(), 9):
			var what := Unlocks.all()[i]
			Game.set_unlocked(what, not Game.has(what))
