class_name PauseMenu
extends CanvasLayer
## Escape while playing: go on, change settings or leave. Lives under Game.

const DIM := Color(0.62, 0.7, 0.78)

var _box := VBoxContainer.new()
var _saved := Label.new()
var _leave_buttons := {}  # button -> what it usually says
var _sure: Button = null  # pressed once already


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var back := ColorRect.new()
	back.color = Color(0.02, 0.05, 0.09, 0.85)
	back.position = -GuiScale.SCREEN
	back.size = GuiScale.SCREEN * 3.0
	add_child(back)
	_box.theme = SettingsMenu.THEME
	_box.position = Vector2(490, 210)
	_box.custom_minimum_size.x = 300
	_box.add_theme_constant_override("separation", 12)
	add_child(_box)
	var title := Label.new()
	title.text = "Paused"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	_box.add_child(title)
	_add("Go on", close)
	_add("Settings", _open_settings)
	_leave_buttons[_add("Quit to the title screen", _leave.bind(Game.to_title))] = "Quit to the title screen"
	_leave_buttons[_add("Quit the game", _leave.bind(get_tree().quit))] = "Quit the game"
	_saved.modulate = DIM
	_saved.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_saved.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # or the box grows to one side
	_box.add_child(_saved)
	GuiScale.add(self, GuiScale.SCREEN * 0.5)
	Game.leaving.connect(close)


func open() -> void:
	if visible or get_tree().paused or not Game.is_playing() or Game.is_travelling():
		return
	visible = true
	get_tree().paused = true
	_calm_down()
	_saved.text = Game.last_saved_text()
	(_box.get_child(1) as Button).grab_focus()


func close() -> void:
	if visible:
		visible = false
		get_tree().paused = false


func _add(text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(on_press)
	button.mouse_entered.connect(button.grab_focus)
	button.focus_exited.connect(_calm_down)
	_box.add_child(button)
	return button


func _open_settings() -> void:
	var settings := get_parent().get_node("SettingsMenu") as SettingsMenu
	settings.open()
	await settings.closed
	if visible:
		(_box.get_child(2) as Button).grab_focus()


## What isn't saved is lost, so ask twice.
func _leave(how: Callable) -> void:
	var button := get_viewport().gui_get_focus_owner() as Button
	if button != null and _sure != button:
		_sure = button
		button.text = "Really? Press again"
		return
	how.call()


func _calm_down() -> void:
	_sure = null
	for button: Button in _leave_buttons:
		button.text = _leave_buttons[button]


func _unhandled_input(event: InputEvent) -> void:
	if visible:
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			close()
	elif event.is_action_pressed("pause"):
		open()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and Settings.get_value("general", "pause_in_background", false):
		open()
