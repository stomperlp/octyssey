extends Node
## All settings (autoloaded as "Settings", before "Game"). settings.cfg has the
## defaults. What's changed in the settings menu goes into user://settings.cfg, which
## wins over it.

signal reloaded  ## something may have changed: look again

const STICK_COUNTS := 0.5  # how far a stick has to be pushed to count as playing with a gamepad

const PROJECT_PATH := "res://settings.cfg"

const GAMEPLAY_ACTIONS: Array[StringName] = [
	&"move_left", &"move_right", &"move_up", &"move_down",
	&"jump", &"dash", &"arm_1", &"arm_2", &"arm_3", &"arm_4", &"throw_tool", &"heal", &"look",
	&"map", &"bag", &"menu", &"achievements", &"tab_left", &"tab_right", &"pause",
]
const DEBUG_ACTIONS: Array[StringName] = [
	&"debug_panel", &"debug_menu", &"debug_fly", &"debug_info", &"debug_hitboxes", &"debug_invulnerable",
	&"debug_store", &"debug_load", &"debug_stop", &"debug_step", &"debug_slower", &"debug_faster",
	&"debug_zoom_in", &"debug_zoom_out", &"debug_zoom_reset", &"debug_hud",
	&"debug_reload", &"debug_restart", &"debug_kill_all",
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

## The same names Godot uses for buses (default_bus_layout.tres).
const VOLUMES := {"master": &"Master", "music": &"Music", "effects": &"Effects"}
## Moving around in menus works with the movement keys too.
const MENU_ACTIONS := {
	&"ui_up": &"move_up", &"ui_down": &"move_down", &"ui_left": &"move_left", &"ui_right": &"move_right",
}
const WRITE_DELAY := 0.4  # so dragging a slider doesn't write the file all the time

var on_gamepad := false  ## what you touched last
var user_path := "user://settings.cfg"
var for_tests := false  # those need the debug tools, whatever settings.cfg says

var _project := ConfigFile.new()  # settings.cfg: the defaults
var _user := ConfigFile.new()  # what you changed in the settings menu
var _write_t := 0.0
var _shown_resolution := "1280x720"  # what the window starts out as
var _menu_events := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action: StringName in MENU_ACTIONS:
		_menu_events[action] = InputMap.action_get_events(action)
	for pair: Array in [[&"ui_accept", JOY_BUTTON_A], [&"ui_cancel", JOY_BUTTON_B]]:
		var button := InputEventJoypadButton.new()
		button.button_index = pair[1]
		InputMap.action_add_event(pair[0], button)
	SafeFile.bring_along(OS.get_data_dir().path_join("godot/app_userdata/Octopus Metroidvania"))
	load_settings()


## Is there anything for testing: the debug menu, the panel, their keys? (See Debug.)
func is_debug_on() -> bool:
	return OS.is_debug_build() and (for_tests or get_value("debug", "enabled", false))


func _process(delta: float) -> void:
	if _write_t > 0.0:
		_write_t -= delta
		if _write_t <= 0.0:
			_write()


func _exit_tree() -> void:
	_flush()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_flush()


func load_settings() -> void:
	_flush()
	_project = ConfigFile.new()
	var err := _project.load(PROJECT_PATH)
	if err != OK:
		push_warning("Couldn't read %s (error %d); using built-in defaults." % [PROJECT_PATH, err])
	_user = ConfigFile.new()
	if FileAccess.file_exists(user_path) and _user.load(user_path) != OK:
		push_warning("Couldn't read %s; using the defaults." % user_path)
		_user = ConfigFile.new()
	_apply()


func get_value(section: String, key: String, default: Variant = null) -> Variant:
	var usual: Variant = _project.get_value(section, key, default)
	var yours: Variant = _user.get_value(section, key, usual)
	return yours if usual == null or _same_kind(yours, usual) else usual


## Change a setting for good. Only what's different from settings.cfg is kept.
func change(section: String, key: String, value: Variant) -> void:
	_put(section, key, value)
	_apply()


## Back to what settings.cfg says. `keys`: pairs of [section, key].
func reset(keys: Array) -> void:
	for pair: Array in keys:
		_put(pair[0], pair[1], _project.get_value(pair[0], pair[1], null))
	_apply()


func _put(section: String, key: String, value: Variant) -> void:
	_write_t = WRITE_DELAY
	if value == null or value == _project.get_value(section, key, null):
		if _user.has_section_key(section, key):
			_user.erase_section_key(section, key)
	else:
		_user.set_value(section, key, value)


## Someone may have edited the file by hand.
func _same_kind(a: Variant, b: Variant) -> bool:
	var numbers := [TYPE_INT, TYPE_FLOAT]
	var lists := [TYPE_STRING, TYPE_ARRAY]
	return typeof(a) == typeof(b) or (typeof(a) in numbers and typeof(b) in numbers) or (typeof(a) in lists and typeof(b) in lists)


func _flush() -> void:
	if _write_t > 0.0:
		_write()


func _write() -> void:
	_write_t = 0.0
	var err := SafeFile.store(_user.encode_to_text(), user_path)
	if err != OK:
		push_warning("Couldn't save the settings: %s" % error_string(err))


func _apply() -> void:
	_apply_controls()
	_apply_display()
	_apply_volume()
	reloaded.emit()


# ---------------------------------------------------------------- keys

## What an action is bound to, by the names settings.cfg uses.
func inputs(section: String, action: String) -> PackedStringArray:
	return _as_list(get_value(section, action, []))


## Bind an input to an action, in place of the one it has in that slot. Whatever used it
## before gets that one in exchange. Returns the action that was, or "".
func bind(section: String, action: String, slot: int, input_name: String) -> String:
	var list := inputs(section, action)
	var old := list[slot] if slot < list.size() else ""
	var loser := ""
	for other: Array in _bindable(section):
		var theirs := inputs(other[0], other[1])
		var at := theirs.find(input_name)
		if at < 0:
			continue
		if other[1] != action:
			loser = other[1]
		if old != "" and old != input_name:
			theirs[at] = old
		else:
			theirs.remove_at(at)
		_put(other[0], other[1], Array(theirs))
	list = inputs(section, action)  # (it may have been in the other slot)
	if slot < list.size():
		list[slot] = input_name
	else:
		list.append(input_name)
	_put(section, action, Array(list))
	_apply()
	return loser


func unbind(section: String, action: String, slot: int) -> void:
	var list := inputs(section, action)
	if slot < list.size():
		list.remove_at(slot)
		_put(section, action, Array(list))
		_apply()


## Everything that shares its inputs with this section, as [section, action].
func _bindable(section: String) -> Array:
	var game := GAMEPLAY_ACTIONS.map(func(a: StringName) -> Array: return ["gamepad" if section == "gamepad" else "keyboard", String(a)])
	if section == "gamepad":
		return game
	if not is_debug_on():
		return game
	return game + DEBUG_ACTIONS.map(func(a: StringName) -> Array: return ["debug_keys", String(a)])


## The settings.cfg name for a key or button that was just pressed, or "".
func name_of(event: InputEvent) -> String:
	if event is InputEventKey:
		var code := (event as InputEventKey).physical_keycode
		if code == KEY_NONE:
			code = (event as InputEventKey).keycode
		var key_name := OS.get_keycode_string(code)
		return key_name if code != KEY_NONE and OS.find_keycode_from_string(key_name) == code else ""
	if event is InputEventJoypadButton:
		var found: Variant = JOY_BUTTONS.find_key((event as InputEventJoypadButton).button_index)
		return found if found != null else ""
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		for axis: String in JOY_AXES:
			if JOY_AXES[axis][0] == motion.axis and motion.axis_value * JOY_AXES[axis][1] > 0.6:
				return axis
	return ""


## What's printed on that key. (Bindings go by position, so they have the names of an
## English keyboard: what's Z there may be Y on yours.)
func label_of(input_name: String) -> String:
	for long: Array in [["LeftStick", "LS "], ["RightStick", "RS "], ["DPad", "D-pad "], ["LStick", "LS press"], ["RStick", "RS press"]]:
		if input_name.begins_with(long[0]):
			return input_name.replace(long[0], long[1])
	var code := OS.find_keycode_from_string(input_name)
	if DisplayServer.get_name() == "headless" or code == KEY_NONE or input_name in JOY_BUTTONS:
		return input_name
	var label := OS.get_keycode_string(DisplayServer.keyboard_get_label_from_physical(code))
	return label if label != "" else input_name


## Hints on the screen name the buttons of whatever you touched last.
func _input(event: InputEvent) -> void:
	var motion := event as InputEventJoypadMotion
	if event is InputEventMouseMotion or (motion != null and absf(motion.axis_value) < STICK_COUNTS):
		return
	var pad := motion != null or event is InputEventJoypadButton
	if pad != on_gamepad:
		on_gamepad = pad
		reloaded.emit()


## What to press for an action, for on-screen hints, e.g. "Space/Z", or "A" on a gamepad.
func keys_text(action: String) -> String:
	if StringName(action) in DEBUG_ACTIONS:
		return names_text("debug_keys", action)
	return names_text("gamepad" if on_gamepad else "keyboard", action)


func names_text(section: String, action: String) -> String:
	var names := Array(inputs(section, action)).map(label_of)
	return "/".join(names) if not names.is_empty() else "?"


func _apply_controls() -> void:
	var deadzone: float = get_value("gamepad", "deadzone", 0.3)
	for action in GAMEPLAY_ACTIONS:
		_reset_action(action, deadzone)
		_add_keys(action, inputs("keyboard", action))
		_add_pad(action, inputs("gamepad", action))
	for action in DEBUG_ACTIONS:
		_reset_action(action, deadzone)
		if is_debug_on():
			_add_keys(action, inputs("debug_keys", action))
	for action: StringName in MENU_ACTIONS:
		InputMap.action_erase_events(action)
		for event: InputEvent in _menu_events[action] + InputMap.action_get_events(MENU_ACTIONS[action]):
			InputMap.action_add_event(action, event)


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


# ---------------------------------------------------------------- video and sound

func _apply_display() -> void:
	Engine.max_fps = get_value("display", "max_fps", 0)
	if DisplayServer.get_name() == "headless":
		return
	var fullscreen: bool = get_value("display", "fullscreen", false)
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	var was_fullscreen := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if fullscreen != was_fullscreen:
		DisplayServer.window_set_mode(mode)
	var resolution: String = get_value("display", "resolution", "1280x720")
	if not fullscreen and (resolution != _shown_resolution or was_fullscreen):
		_shown_resolution = resolution
		var size := size_of(resolution)
		DisplayServer.window_set_size(size)
		var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)
	var vsync := DisplayServer.VSYNC_ENABLED if get_value("display", "vsync", true) else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != vsync:
		DisplayServer.window_set_vsync_mode(vsync)


## "1280x720" as a size.
func size_of(resolution: String) -> Vector2i:
	var size := Vector2i(int(resolution.get_slice("x", 0)), int(resolution.get_slice("x", 1)))
	return size if size.x >= 320 and size.y >= 180 else Vector2i(1280, 720)


func _apply_volume() -> void:
	for key: String in VOLUMES:
		var bus := AudioServer.get_bus_index(VOLUMES[key])
		var volume: float = clampf(get_value("audio", key, 1.0), 0.0, 1.0)
		if bus >= 0:
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))
			AudioServer.set_bus_mute(bus, volume <= 0.0)


## A setting can be a single "Key" or a list ["Key", "Other"].
func _as_list(value: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if value is String:
		out.append(value)
	elif value is Array or value is PackedStringArray:
		for v: Variant in value:
			out.append(str(v))
	return out
