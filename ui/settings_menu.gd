class_name SettingsMenu
extends CanvasLayer
## All settings, in tabs. One of these lives under Game; the title screen and the pause
## menu open it. Everything applies right away and is kept in user://settings.cfg (see
## Settings). To add a setting: give it a default in settings.cfg and a line in
## _build_general, _build_video or wherever it belongs.

signal closed

const THEME := preload("res://ui/menu_theme.tres")
const DIM := Color(0.62, 0.7, 0.78)
const WAIT_TIME := 5.0  # to press a key for a new binding
const CONTROL_WIDTH := 340.0
const ACTION_NAMES := {
	&"move_left": "Left", &"move_right": "Right", &"move_up": "Up, use", &"move_down": "Down",
	&"jump": "Jump, float", &"dash": "Ink dash", &"arm_1": "Arm 1", &"arm_2": "Arm 2", &"arm_3": "Arm 3",
	&"arm_4": "Arm 4", &"heal": "Heal (hold)", &"map": "Map", &"bag": "Bag", &"menu": "Tools",
	&"tab_left": "Tab left", &"tab_right": "Tab right", &"pause": "Pause",
	&"debug_panel": "Debug panel", &"debug_menu": "Teleport and all this", &"debug_fly": "Fly through walls", &"debug_info": "Numbers",
	&"debug_hitboxes": "Hitboxes", &"debug_invulnerable": "Invulnerable",
	&"debug_store": "Store this moment", &"debug_load": "Load it", &"debug_stop": "Stop the game", &"debug_step": "Go on by one frame",
	&"debug_slower": "Slower", &"debug_faster": "Faster",
	&"debug_zoom_in": "Closer", &"debug_zoom_out": "Further away", &"debug_zoom_reset": "Normal zoom", &"debug_hud": "Hide the HUD",
	&"debug_reload": "Reload settings.cfg (panel open)", &"debug_restart": "Restart the room (panel open)", &"debug_kill_all": "Kill all (panel open)",
}
const RESOLUTIONS := ["960x540", "1280x720", "1600x900", "1920x1080", "2560x1440", "3840x2160"]

var _root := MarginContainer.new()
var _tabs := TabContainer.new()
var _hint := Label.new()
var _rows: VBoxContainer  # of the tab being built
var _keys_of: Array[Array] = []  # per tab, the [section, key] pairs on it
var _refreshers: Array[Callable] = []  # one per control: show what's set now
var _waiting := {}  # the binding that's waiting for a key
var _wait_t := 0.0
var _paused_it := false  # opened right from the game


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var back := ColorRect.new()
	back.color = Color(0.02, 0.05, 0.09, 0.97)
	back.size = GuiScale.SCREEN * 2.0
	add_child(back)
	_root.theme = THEME
	for side: String in ["left", "right"]:
		_root.add_theme_constant_override("margin_" + side, 60)
	for side: String in ["top", "bottom"]:
		_root.add_theme_constant_override("margin_" + side, 24)
	add_child(_root)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_root.add_child(column)
	var title := Label.new()
	title.text = "Settings"
	title.add_theme_font_size_override("font_size", 28)
	column.add_child(title)
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_tabs)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	column.add_child(bottom)
	_hint.modulate = DIM
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bottom.add_child(_hint)
	bottom.add_child(_button("Reset this tab", func() -> void: Settings.reset(_keys_of[_tabs.current_tab])))
	bottom.add_child(_button("Back", close))

	_build_general()
	_build_keyboard()
	_build_gamepad()
	_build_sound()
	_build_video()
	if OS.is_debug_build():
		_build_teleport()
		_build_debug()
	_tabs.tab_changed.connect(func(_tab: int) -> void: _say_usual())
	Settings.reloaded.connect(_refresh)
	Game.unlocks_changed.connect(_refresh)
	Debug.changed.connect(_refresh)
	Game.leaving.connect(close)


func open() -> void:
	visible = true
	_say_usual()
	_refresh()
	_tabs.get_tab_bar().grab_focus()


## Right from the game, without the pause menu, at this tab.
func open_from_game(tab: String) -> void:
	if not Game.can_pause():
		return
	open()
	for i in _tabs.get_tab_count():
		if _tabs.get_tab_title(i) == tab:
			_tabs.current_tab = i
	get_tree().paused = true
	_paused_it = true


func close() -> void:
	if visible:
		_stop_waiting()
		visible = false
		if _paused_it:
			_paused_it = false
			get_tree().paused = false
		closed.emit()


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
	scroll.custom_minimum_size.x = 400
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


## A button for every gate and save hole there is.
func _build_teleport() -> void:
	_tab("Teleport")
	_text("Straight to any gate or save hole. You keep what you have.")
	for room in DebugPlaces.rooms():
		var about := DebugPlaces.look_into(room)
		_heading(about["title"])
		var places: Array[Array] = []
		for spot: String in about["spots"]:
			places.append([about["spots"][spot], Debug.teleport.bind(room, spot)])
		_buttons(places, true)


func _build_debug() -> void:
	_tab("Debug")
	for entry: Array in [["Debug panel", "show_panel", &"visible"], ["Hitboxes", "show_hitboxes", &"hitboxes"], ["Invulnerable", "invulnerable", &"invulnerable"]]:
		_toggle(entry[0], "debug", entry[1], func(on: bool) -> void: Debug.set(entry[2], on), func() -> bool: return Debug.get(entry[2]))
	_heading("Until you close the game")
	for what: StringName in Debug.SWITCHES:
		_cheat(Debug.SWITCHES[what], what)
	_heading("Do it now")
	_buttons([["Heal and fill up ink", Debug.heal], ["Pearls and scrap", Debug.pay], ["Unlock everything", Game.unlock_everything],
		["Kill all", Debug.kill_all], ["Bosses are back", Debug.revive_bosses], ["Restart the room", Game.restart]], true)
	_buttons([["New game", Game.new_game], ["Reload settings.cfg", Debug.reload]])
	_heading("Moments to go back to (the first one has its own keys)")
	for slot in range(1, DebugStates.SLOTS + 1):
		_moment(slot)
	_key_header("You have it now", "New games start with it")
	for what in Unlocks.all():
		var row := _row(Unlocks.title(what))
		var now := _switch(row, func(on: bool) -> void: Game.set_unlocked(what, on))
		var section := "tools" if Unlocks.fits_arm(what) else "abilities"
		var start := _switch(row, func(on: bool) -> void: Settings.change(section, what, on))
		_keys_of[-1].append([section, String(what)])
		_refreshers.append(func() -> void:
			now.disabled = not Game.is_playing()
			_show_switch(now, Game.has(what) and Game.is_playing())
			_show_switch(start, Settings.get_value(section, what, false)))
	_heading("Keys")
	for action in Settings.DEBUG_ACTIONS:
		_binding_row(action, [["debug_keys", 0], ["debug_keys", 1]])


# ---------------------------------------------------------------- building blocks

func _tab(title: String) -> void:
	var scroll := _scrolling()
	scroll.name = title
	_tabs.add_child(scroll)
	_keys_of.append([])


## Something that scrolls. New rows go in there from now on.
func _scrolling() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 16)  # keeps clear of the scroll bar
	scroll.add_child(margin)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 8)
	margin.add_child(_rows)
	return scroll


func _row(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_rows.add_child(row)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	row.add_child(label)
	return row


func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.modulate = DIM
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(label)
	return label


func _heading(text: String) -> void:
	_text("\n" + text).add_theme_font_size_override("font_size", 15)


## Titles above two pairs of columns.
func _key_header(left: String, right: String) -> void:
	var row := _row("")
	for text: String in [left, right]:
		var label := Label.new()
		label.text = text
		label.modulate = DIM
		label.custom_minimum_size.x = 258
		row.add_child(label)


func _button(text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(on_press)
	button.mouse_entered.connect(button.grab_focus)
	return button


## `playing`: they only work while you play.
func _buttons(entries: Array, playing := false) -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 8)
	_rows.add_child(row)
	for entry: Array in entries:
		var button := _button(entry[0], entry[1])
		row.add_child(button)
		if playing:
			_refreshers.append(func() -> void: button.disabled = not Game.is_playing())


## A switch in Debug that isn't kept in the settings.
func _cheat(text: String, what: StringName) -> void:
	var button := CheckButton.new()
	button.toggled.connect(func(on: bool) -> void: Debug.set(what, on))
	button.mouse_entered.connect(button.grab_focus)
	_row(text).add_child(button)
	_refreshers.append(func() -> void: _show_switch(button, Debug.get(what)))


func _moment(slot: int) -> void:
	var row := _row("")
	var label := row.get_child(0) as Label
	var keep := _button("Store", Debug.store.bind(slot))
	var back := _button("Load", Debug.load_state.bind(slot))
	row.add_child(keep)
	row.add_child(back)
	_refreshers.append(func() -> void:
		label.text = "%d   %s" % [slot, DebugStates.text(slot)]
		keep.disabled = not Game.is_playing()
		back.disabled = not Game.is_playing() or DebugStates.read(slot).is_empty())


## `now`: whether it's on right now, if that isn't always what the settings say.
func _toggle(text: String, section: String, key: String, also := Callable(), now := Callable()) -> void:
	var row := _row(text)
	var button := CheckButton.new()
	button.toggled.connect(func(on: bool) -> void:
		Settings.change(section, key, on)
		if also.is_valid():
			also.call(on))
	button.mouse_entered.connect(button.grab_focus)
	row.add_child(button)
	_keys_of[-1].append([section, key])
	_refreshers.append(func() -> void: _show_switch(button, now.call() if now.is_valid() else Settings.get_value(section, key)))


## In words too: a switch that's off is hard to see on the dark background.
func _show_switch(button: CheckButton, on: bool) -> void:
	button.set_pressed_no_signal(on)
	button.text = "On" if on else "Off"


func _switch(row: Control, on_toggle: Callable) -> CheckButton:
	var holder := HBoxContainer.new()
	holder.custom_minimum_size.x = 258
	row.add_child(holder)
	var button := CheckButton.new()
	button.toggled.connect(on_toggle)
	button.custom_minimum_size.x = 100
	button.mouse_entered.connect(button.grab_focus)
	holder.add_child(button)
	return button


func _slider(text: String, section: String, key: String, least := 0.0, most := 1.0) -> void:
	var row := _row(text)
	var slider := HSlider.new()
	slider.min_value = least
	slider.max_value = most
	slider.step = 0.05
	slider.custom_minimum_size = Vector2(CONTROL_WIDTH - 70.0, 24)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.mouse_entered.connect(slider.grab_focus)
	row.add_child(slider)
	var amount := Label.new()
	amount.custom_minimum_size.x = 60
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(amount)
	# The highlight for sliders: they have no frame of their own
	slider.focus_entered.connect(func() -> void: amount.modulate = Color(0.96, 0.66, 0.85))
	slider.focus_exited.connect(func() -> void: amount.modulate = Color.WHITE)
	slider.value_changed.connect(func(value: float) -> void: Settings.change(section, key, snappedf(value, 0.01)))
	_keys_of[-1].append([section, key])
	_refreshers.append(func() -> void:
		slider.set_value_no_signal(Settings.get_value(section, key))
		amount.text = "%d %%" % roundi(slider.value * 100.0))


func _choice(text: String, section: String, key: String, choices: Array) -> ChoiceButton:
	var button := ChoiceButton.new()
	button.choices = choices
	button.custom_minimum_size.x = CONTROL_WIDTH
	button.chosen.connect(func(value: Variant) -> void: Settings.change(section, key, value))
	button.mouse_entered.connect(button.grab_focus)
	_row(text).add_child(button)
	_keys_of[-1].append([section, key])
	_refreshers.append(func() -> void: button.show_value(Settings.get_value(section, key)))
	return button


# ---------------------------------------------------------------- keys and buttons

## `slots`: [section, slot] for each button in the row.
func _binding_row(action: StringName, slots: Array) -> void:
	var row := _row(ACTION_NAMES[action])
	for place: Array in slots:
		var button := Button.new()
		button.custom_minimum_size.x = 124
		button.add_theme_font_size_override("font_size", 15)
		button.clip_text = true
		button.set_meta("binding", {"section": place[0], "action": String(action), "slot": place[1]})
		button.pressed.connect(_wait_for_input.bind(button))
		button.mouse_entered.connect(button.grab_focus)
		row.add_child(button)
		if [place[0], String(action)] not in _keys_of[-1]:
			_keys_of[-1].append([place[0], String(action)])
		_refreshers.append(func() -> void:
			var bound := Settings.inputs(place[0], action)
			button.text = Settings.label_of(bound[place[1]]) if place[1] < bound.size() else "–")


## Someone clicked a button on the drawing.
func _go_to_action_of(input_name: String) -> void:
	for button: Button in _tabs.get_current_tab_control().find_children("*", "Button", true, false):
		var binding: Dictionary = button.get_meta("binding", {})
		if not binding.is_empty() and Settings.inputs("gamepad", binding["action"]).find(input_name) == binding["slot"]:
			button.grab_focus()
			return


func _wait_for_input(button: Button) -> void:
	_waiting = button.get_meta("binding").duplicate()
	_waiting["button"] = button
	_wait_t = WAIT_TIME
	button.text = "..."
	_hint.text = "Press a %s for \"%s\".   Escape: never mind   Delete: none" % [
		"button on the gamepad" if _waiting["section"] == "gamepad" else "key", ACTION_NAMES[StringName(_waiting["action"])]]


func _stop_waiting() -> void:
	_waiting = {}
	_refresh()


func _process(delta: float) -> void:
	if not _waiting.is_empty():
		_wait_t -= delta
		if _wait_t <= 0.0:
			_say_usual()
			_stop_waiting()


## Comes before everything else, so the key we're waiting for doesn't do anything.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _waiting.is_empty():
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			close()
		elif event.is_action_pressed("ui_page_down") or _is_button(event, JOY_BUTTON_RIGHT_SHOULDER):
			_turn_page(1)
		elif event.is_action_pressed("ui_page_up") or _is_button(event, JOY_BUTTON_LEFT_SHOULDER):
			_turn_page(-1)
		return
	if event is InputEventMouse:
		if event is InputEventMouseButton and event.is_pressed():
			_say_usual()
			_stop_waiting()  # (clicking somewhere else)
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and (not event.is_pressed() or event.is_echo()):
		return
	var on_pad: bool = _waiting["section"] == "gamepad"
	if event is InputEventKey:
		var code := (event as InputEventKey).physical_keycode
		if code == KEY_ESCAPE:
			_say_usual()
			_stop_waiting()
			return
		if code == KEY_DELETE:
			Settings.unbind(_waiting["section"], _waiting["action"], _waiting["slot"])
			_say_usual()
			_stop_waiting()
			return
		if on_pad:
			return
	elif not on_pad or (event is InputEventJoypadButton and not event.is_pressed()):
		return
	var input_name := Settings.name_of(event)
	if input_name == "":
		return  # a stick that's barely moved, or a key without a name
	var loser := Settings.bind(_waiting["section"], _waiting["action"], _waiting["slot"], input_name)
	_say_usual()
	if loser != "":
		var left := Settings.names_text(_waiting["section"], loser) if not on_pad else "/".join(Settings.inputs("gamepad", loser))
		_hint.text = "%s was used for \"%s\", which is now on %s." % [Settings.label_of(input_name), ACTION_NAMES[StringName(loser)],
			left if left not in ["", "?"] else "nothing"]
	_stop_waiting()


func _is_button(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and event.is_pressed() and (event as InputEventJoypadButton).button_index == button


func _turn_page(by: int) -> void:
	get_viewport().set_input_as_handled()
	_tabs.current_tab = posmod(_tabs.current_tab + by, _tabs.get_tab_count())
	_tabs.get_tab_bar().grab_focus()


# ---------------------------------------------------------------- keeping up

func _say_usual() -> void:
	_hint.text = "Page Up/Down: other tab    Escape: back"


func _refresh() -> void:
	if not visible:
		return
	# Everything's laid out for the size that's left once it's scaled up
	scale = Vector2.ONE * GuiScale.amount()
	_root.size = GuiScale.SCREEN / GuiScale.amount()
	for refresh in _refreshers:
		refresh.call()
	if not _waiting.is_empty():
		(_waiting["button"] as Button).text = "..."
