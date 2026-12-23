class_name Dialog
extends CanvasLayer
## Someone says something, and you may get to answer. Pauses the game meanwhile.
##   var answer: int = await Dialog.say(self, "Kresnek", ["You again.", "What now?"], ["Fight", "Leave"])
## Up/down picks an answer, jump or an arm goes on (the mouse works too). The result is
## which answer it was, or -1 if there were none to choose from.

const WIDTH := 640.0
const LETTERS_PER_SECOND := 55.0

signal _done(answer: int)

var _lines: Array = []
var _choices: Array = []
var _at := 0
var _over := false
var _result := -1
var _closing := 0  # frames left: so the key that closes it isn't also a jump
var _text := Label.new()
var _more := Label.new()
var _answers := VBoxContainer.new()


static func say(from: Node, who: String, lines: Array, choices: Array = []) -> int:
	var dialog := Dialog.new()
	dialog._lines = lines
	dialog._choices = choices
	from.add_child(dialog)
	dialog._build(who)
	from.get_tree().paused = true
	dialog._show_line()
	var answer: int = await dialog._done
	dialog.get_tree().paused = false
	dialog._over = true  # (by the time it's gone, the next one may have paused again)
	dialog.queue_free()
	return answer


## If something else ends it (a restart, say), the game still goes on.
func _exit_tree() -> void:
	if not _over:
		get_tree().paused = false


func _build(who: String) -> void:
	layer = 40
	GuiScale.add(self, Vector2(640, 0))
	process_mode = Node.PROCESS_MODE_ALWAYS
	var panel := PanelContainer.new()
	panel.position = Vector2(640.0 - WIDTH * 0.5, 80.0)
	panel.custom_minimum_size = Vector2(WIDTH, 0)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.03, 0.05, 0.09, 0.94)
	back.border_color = Color(0.4, 0.5, 0.6)
	back.set_border_width_all(2)
	back.set_corner_radius_all(6)
	back.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override("panel", back)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title := Label.new()
	title.text = who
	title.modulate = Color(0.98, 0.85, 0.35)
	title.add_theme_font_size_override("font_size", 16)
	column.add_child(title)
	_text.custom_minimum_size = Vector2(WIDTH - 36.0, 52)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 19)
	column.add_child(_text)
	column.add_child(_answers)
	_more.text = "[%s]" % Settings.keys_text("jump").get_slice("/", 0)
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_more.modulate = Color(0.6, 0.68, 0.76)
	_more.add_theme_font_size_override("font_size", 14)
	column.add_child(_more)
	for i in _choices.size():
		var button := Button.new()
		button.text = _choices[i]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 18)
		button.mouse_entered.connect(button.grab_focus)
		button.pressed.connect(_answer.bind(i))
		_answers.add_child(button)


func _show_line() -> void:
	_text.text = _lines[_at]
	_text.visible_ratio = 0.0
	_answers.visible = false
	_more.visible = true


func _is_last() -> bool:
	return _at == _lines.size() - 1


func _process(delta: float) -> void:
	if _closing > 0:
		_closing -= 1
		if _closing == 0:
			_done.emit(_result)
		return
	if _at >= _lines.size():
		return
	if _text.visible_ratio < 1.0:
		var speed: float = Settings.get_value("general", "text_speed", 1.0)
		_text.visible_ratio += delta * LETTERS_PER_SECOND * speed / maxf(_text.text.length(), 1.0) if speed > 0.0 else 1.0
		if _pressed():
			_text.visible_ratio = 1.0
	elif _is_last() and not _choices.is_empty():
		_choose()
	elif _pressed():
		_at += 1
		if _at < _lines.size():
			_show_line()
		else:
			_close(-1)


func _choose() -> void:
	if not _answers.visible:
		_answers.visible = true
		_more.visible = false
		(_answers.get_child(0) as Button).grab_focus()
		return
	var focused := get_viewport().gui_get_focus_owner()
	var i := _answers.get_children().find(focused)
	if i < 0:
		i = 0
	if Input.is_action_just_pressed("move_down"):
		i += 1
	if Input.is_action_just_pressed("move_up"):
		i -= 1
	i = posmod(i, _choices.size())
	(_answers.get_child(i) as Button).grab_focus()
	if _pressed():
		_answer(i)


func _answer(i: int) -> void:
	if _at < _lines.size():
		_at = _lines.size()
		_close(i)


func _close(answer: int) -> void:
	_result = answer
	_closing = 3


func _pressed() -> bool:
	return Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("ui_accept") or Player.ARM_ACTIONS.any(func(arm: StringName) -> bool: return Input.is_action_just_pressed(arm))


## The keys are handled above. Stop Godot's own menu navigation from reacting too.
func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
