class_name ChoiceButton
extends Button
## Goes through a list of choices: left and right, or press for the next one.

signal chosen(value: Variant)

var choices: Array = []  # [text, value] pairs
var _at := 0


func _ready() -> void:
	pressed.connect(_step.bind(1))


func show_value(value: Variant) -> void:
	_at = -1
	for i in choices.size():
		if choices[i][1] == value:
			_at = i
	text = "‹  %s  ›" % (choices[_at][0] if _at >= 0 else str(value))


func _gui_input(event: InputEvent) -> void:
	for way: Array in [["ui_left", -1], ["ui_right", 1]]:
		if event.is_action_pressed(way[0]):
			_step(way[1])
			accept_event()


func _step(by: int) -> void:
	if not disabled:
		_at = posmod(maxi(_at, 0) + by, choices.size())
		chosen.emit(choices[_at][1])
