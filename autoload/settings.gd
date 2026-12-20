extends Node
## Loads settings.cfg (controls, display, debug, starting abilities) and applies it.
## Autoloaded as "Settings", before "Game". A user://settings.cfg, if present,
## overrides individual values (for players of an exported build).

signal reloaded

const PROJECT_PATH := "res://settings.cfg"
const USER_PATH := "user://settings.cfg"

const GAMEPLAY_ACTIONS: Array[StringName] = [
	&"move_left", &"move_right", &"move_up", &"move_down",
	&"jump", &"attack", &"dash", &"tentacle_1", &"tentacle_2", &"heal", &"throw",
]
const DEBUG_ACTIONS: Array[StringName] = [
	&"debug_toggle_cling", &"debug_toggle_dash", &"debug_toggle_help",
	&"debug_toggle_tentacle", &"debug_reload_settings", &"debug_restart",
	&"debug_toggle_hitboxes", &"debug_toggle_float",
]

const JOY_BUTTONS := {
	"A": JOY_BUTTON_A, "B": JOY_BUTTON_B, "X": JOY_BUTTON_X, "Y": JOY_BUTTON_Y,
	"LB": JOY_BUTTON_LEFT_SHOULDER, "RB": JOY_BUTTON_RIGHT_SHOULDER,
	"Back": JOY_BUTTON_BACK, "Start": JOY_BUTTON_START,
	"LStick": JOY_BUTTON_LEFT_STICK, "RStick": JOY_BUTTON_RIGHT_STICK,
	"DPadUp": JOY_BUTTON_DPAD_UP, "DPadDown": JOY_BUTTON_DPAD_DOWN,
	"DPadLeft": JOY_BUTTON_DPAD_LEFT, "DPadRight": JOY_BUTTON_DPAD_RIGHT,
}
const JOY_AXES := {
	"LeftStickLeft": [JOY_AXIS_LEFT_X, -1.0], "LeftStickRight": [JOY_AXIS_LEFT_X, 1.0],
	"LeftStickUp": [JOY_AXIS_LEFT_Y, -1.0], "LeftStickDown": [JOY_AXIS_LEFT_Y, 1.0],
	"RightStickLeft": [JOY_AXIS_RIGHT_X, -1.0], "RightStickRight": [JOY_AXIS_RIGHT_X, 1.0],
	"RightStickUp": [JOY_AXIS_RIGHT_Y, -1.0], "RightStickDown": [JOY_AXIS_RIGHT_Y, 1.0],
	"LT": [JOY_AXIS_TRIGGER_LEFT, 1.0], "RT": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
}

var _cfg := ConfigFile.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()


func load_settings() -> void:
	_cfg = ConfigFile.new()
	var err := _cfg.load(PROJECT_PATH)
	if err != OK:
		push_warning("Couldn't read %s (error %d); using built-in defaults." % [PROJECT_PATH, err])
	var user_cfg := ConfigFile.new()
	if user_cfg.load(USER_PATH) == OK:
		for section in user_cfg.get_sections():
			for key in user_cfg.get_section_keys(section):
				_cfg.set_value(section, key, user_cfg.get_value(section, key))
	_apply_controls()
	_apply_display()
	reloaded.emit()


func get_value(section: String, key: String, default: Variant = null) -> Variant:
	return _cfg.get_value(section, key, default)


## The keyboard keys bound to an action, for on-screen hints, e.g. "Space/Z".
func keys_text(action: String) -> String:
	var names := _as_list(_cfg.get_value("keyboard", action, _cfg.get_value("debug_keys", action, [])))
	return "/".join(names) if not names.is_empty() else "?"


func _apply_controls() -> void:
	var deadzone: float = _cfg.get_value("gamepad", "deadzone", 0.3)
	for action in GAMEPLAY_ACTIONS:
		_reset_action(action, deadzone)
		_add_keys(action, _cfg.get_value("keyboard", action, []))
		_add_pad(action, _cfg.get_value("gamepad", action, []))
	for action in DEBUG_ACTIONS:
		_reset_action(action, deadzone)
		_add_keys(action, _cfg.get_value("debug_keys", action, []))


func _reset_action(action: StringName, deadzone: float) -> void:
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
		InputMap.action_set_deadzone(action, deadzone)
	else:
		InputMap.add_action(action, deadzone)


func _add_keys(action: StringName, value: Variant) -> void:
	for key_name in _as_list(value):
		var code := OS.find_keycode_from_string(key_name)
		if code == KEY_NONE:
			push_warning("settings.cfg: unknown key \"%s\" for %s" % [key_name, action])
			continue
		var e := InputEventKey.new()
		e.physical_keycode = code
		InputMap.action_add_event(action, e)


func _add_pad(action: StringName, value: Variant) -> void:
	for input_name in _as_list(value):
		if JOY_BUTTONS.has(input_name):
			var b := InputEventJoypadButton.new()
			b.button_index = JOY_BUTTONS[input_name]
			InputMap.action_add_event(action, b)
		elif JOY_AXES.has(input_name):
			var m := InputEventJoypadMotion.new()
			m.axis = JOY_AXES[input_name][0]
			m.axis_value = JOY_AXES[input_name][1]
			InputMap.action_add_event(action, m)
		else:
			push_warning("settings.cfg: unknown gamepad input \"%s\" for %s" % [input_name, action])


func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var fullscreen: bool = _cfg.get_value("display", "fullscreen", false)
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	var vsync: bool = _cfg.get_value("display", "vsync", true)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)


## A setting can be a single "Key" or a list ["Key", "Other"].
func _as_list(value: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if value is String:
		out.append(value)
	elif value is Array:
		for v in value:
			out.append(str(v))
	return out
