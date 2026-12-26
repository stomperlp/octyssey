class_name TabMenu
extends CanvasLayer
## A menu in tabs over the whole screen, and everything that can be on them: switches,
## sliders, choices, buttons, keys to change. What's on it says _build in SettingsMenu and
## DebugMenu. What's set here applies right away and is kept in user://settings.cfg (see
## Settings).

signal closed

const THEME := preload("res://ui/menu_theme.tres")
const DIM := Color(0.62, 0.7, 0.78)
const WAIT_TIME := 5.0  # to press a key for a new binding
const CONTROL_WIDTH := 340.0

static var _names := {}  # action -> what it's called, of every menu there is

var title := ""

var _root := MarginContainer.new()
var _tabs := TabContainer.new()
var _hint := Label.new()
var _reset := Button.new()
var _rows: VBoxContainer  # of the tab being built
var _keys_of: Array[Array] = []  # per tab, the [section, key] pairs on it
var _refreshers: Array[Callable] = []  # one per control: show what's set now
var _waiting := {}  # the binding that's waiting for a key
var _wait_t := 0.0
var _paused_it := false  # opened right from the game
var _came_from: Control  # had the focus before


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
	var heading := Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 28)
	column.add_child(heading)
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_tabs)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	column.add_child(bottom)
	_hint.modulate = DIM
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bottom.add_child(_hint)
	_reset.text = "Reset this tab"
	_reset.pressed.connect(func() -> void: Settings.reset(_keys_of[_tabs.current_tab]))
	_reset.mouse_entered.connect(_reset.grab_focus)
	bottom.add_child(_reset)
	bottom.add_child(_button("Back", close))

	_build()
	_tabs.tab_changed.connect(func(_tab: int) -> void: _say_usual())
	Settings.reloaded.connect(_refresh)
	Game.unlocks_changed.connect(_refresh)
	Game.leaving.connect(close)


## The tabs. Call _names.merge with the names of the actions on them.
func _build() -> void:
	pass


func open() -> void:
	_came_from = get_viewport().gui_get_focus_owner()
	visible = true
	_say_usual()
	_refresh()
	_tabs.get_tab_bar().grab_focus()


func close() -> void:
	if visible:
		_stop_waiting()
		visible = false
		if _paused_it:
			_paused_it = false
			get_tree().paused = false
		if is_instance_valid(_came_from) and _came_from.is_visible_in_tree():
			_came_from.grab_focus()
		closed.emit()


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
	var row := _row(_names[action])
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


func _wait_for_input(button: Button) -> void:
	_waiting = button.get_meta("binding").duplicate()
	_waiting["button"] = button
	_wait_t = WAIT_TIME
	button.text = "..."
	_hint.text = "Press a %s for \"%s\".   Escape: never mind   Delete: none" % [
		"button on the gamepad" if _waiting["section"] == "gamepad" else "key", _names[StringName(_waiting["action"])]]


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
		_hint.text = "%s was used for \"%s\", which is now on %s." % [Settings.label_of(input_name), _names[StringName(loser)],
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
	_reset.visible = not _keys_of[_tabs.current_tab].is_empty()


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
