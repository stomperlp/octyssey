class_name SettingsMenu
extends TabMenu
## All settings. One of these lives under Game; the title screen and the pause menu open
## it. To add a setting: give it a default in settings.cfg and a line in _build_general,
## _build_video or wherever it belongs. Nothing for testing in here: that's DebugMenu.

const ACTION_NAMES := {
	&"move_left": "Left", &"move_right": "Right", &"move_up": "Up, use", &"move_down": "Down",
	&"jump": "Jump, float", &"dash": "Ink dash", &"arm_1": "Arm 1", &"arm_2": "Arm 2", &"arm_3": "Arm 3",
	&"arm_4": "Arm 4", &"throw_tool": "Throw tool", &"heal": "Heal (hold)", &"look": "Look (hold)", &"map": "Map", &"bag": "Bag", &"menu": "Tools", &"achievements": "Achievements",
	&"tab_left": "Tab left", &"tab_right": "Tab right", &"pause": "Pause",
}
const RESOLUTIONS := ["960x540", "1280x720", "1600x900", "1920x1080", "2560x1440", "3840x2160"]


func _init() -> void:
	title = "Settings"


func _build() -> void:
	_names.merge(ACTION_NAMES)
	_build_general()
	_build_keyboard()
	_build_gamepad()
	_build_sound()
	_build_video()


# ---------------------------------------------------------------- the tabs

func _build_general() -> void:
	_tab("General")
	_slider("Screen shake", "general", "screen_shake")
	_toggle("Freeze for a moment on hits", "general", "hit_freeze")
	_choice("Dialog speed", "general", "text_speed", [["Slow", 0.5], ["Normal", 1.0], ["Fast", 2.5], ["All at once", 0.0]])
	_toggle("Pause when you switch to another window", "general", "pause_in_background")
	_toggle("Show frames per second", "general", "show_fps")


func _build_keyboard() -> void:
	_tab("Keyboard")
	for action in Settings.GAMEPLAY_ACTIONS:
		_binding_row(action, [["keyboard", 0], ["keyboard", 1]])


## The gamepad stays in view while the list next to it scrolls.
func _build_gamepad() -> void:
	var column := VBoxContainer.new()
	column.name = "Gamepad"
	column.add_theme_constant_override("separation", 10)
	_tabs.add_child(column)
	_keys_of.append([])
	var halves := HBoxContainer.new()
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	halves.add_theme_constant_override("separation", 20)
	column.add_child(halves)
	var view := GamepadView.new()
	view.names = ACTION_NAMES
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.clicked.connect(_go_to_action_of)
	halves.add_child(view)
	var scroll := _scrolling()
	scroll.custom_minimum_size.x = 416
	halves.add_child(scroll)
	for action in Settings.GAMEPLAY_ACTIONS:
		_binding_row(action, [["gamepad", 0], ["gamepad", 1]])
	_rows = column
	_slider("How far to push a stick", "gamepad", "deadzone", 0.1, 0.9)


func _build_sound() -> void:
	_tab("Sound")
	_slider("Everything", "audio", "master")
	_slider("Music", "audio", "music")
	_slider("Effects", "audio", "effects")
	_text("There's nothing to hear yet, but these already work.")


func _build_video() -> void:
	_tab("Video")
	_toggle("Fullscreen", "display", "fullscreen")
	var sizes := RESOLUTIONS.map(func(r: String) -> Array: return [r.replace("x", " × "), r])
	var resolution := _choice("Resolution", "display", "resolution", sizes)
	_refreshers.append(func() -> void:
		resolution.disabled = Settings.get_value("display", "fullscreen", false)
		if resolution.disabled:
			resolution.text = "the whole screen")
	_toggle("Wait for the screen (VSync)", "display", "vsync")
	_choice("Most frames per second", "display", "max_fps", [["no limit", 0], ["30", 30], ["60", 60], ["120", 120], ["144", 144], ["240", 240]])
	_choice("GUI size", "display", "gui_scale", [["75 %", 0.75], ["100 %", 1.0], ["125 %", 1.25], ["150 %", 1.5]])


## Someone clicked a button on the drawing.
func _go_to_action_of(input_name: String) -> void:
	for button: Button in _tabs.get_current_tab_control().find_children("*", "Button", true, false):
		var binding: Dictionary = button.get_meta("binding", {})
		if not binding.is_empty() and Settings.inputs("gamepad", binding["action"]).find(input_name) == binding["slot"]:
			button.grab_focus()
			return
