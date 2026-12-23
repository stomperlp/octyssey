class_name SaveSlots
extends Control
## The eight saved games, one at the end of each arm (part of the title screen). An empty
## one starts a new game, the others go on where you rested.

signal closed

const CARD := Vector2(236, 92)
const MIDDLE := Vector2(640, 346)
const SPREAD := Vector2(430, 250)
const ARM := preload("res://ui/textures/tentacle.png")
const HEAD := preload("res://ui/textures/octopus_head.png")
## Where the direction keys go from each one: left, up, right, down.
const NEXT := [[0, 1, 1, 7], [0, 1, 2, 0], [1, 2, 3, 3], [2, 2, 3, 4], [5, 3, 4, 5], [6, 4, 4, -1], [7, 7, 5, -1], [7, 0, 6, 6]]
const EMPTY := "Empty"
const BUSY_ARM := Color.WHITE
const EMPTY_ARM := Color(0.5, 0.5, 0.62)

var _cards: Array[Button] = []
var _arms: Array[Sprite2D] = []
var _note := Label.new()
var _delete := Button.new()
var _back := Button.new()
var _picked := 1
var _sure := false


func _ready() -> void:
	visible = false
	for i in SaveFile.SLOTS:
		var way := Vector2.from_angle(-PI * 0.875 + i * PI * 0.25)  # clockwise from the left
		var at := MIDDLE + way * SPREAD
		var arm := Sprite2D.new()
		arm.texture = ARM
		var to := at - MIDDLE
		arm.position = MIDDLE + to * 0.5
		arm.rotation = to.angle() + PI * 0.5
		arm.scale = Vector2(1.3, to.length() / ARM.get_height())
		add_child(arm)
		_arms.append(arm)
	var head := Sprite2D.new()
	head.texture = HEAD
	head.position = MIDDLE
	add_child(head)
	for i in SaveFile.SLOTS:
		var card := Button.new()
		card.name = "Slot%d" % (i + 1)
		card.size = CARD
		card.position = _arms[i].position * 2.0 - MIDDLE - CARD * 0.5
		card.clip_text = true
		card.add_theme_font_size_override("font_size", 17)
		card.focus_entered.connect(_pick.bind(i + 1))
		card.mouse_entered.connect(card.grab_focus)
		card.pressed.connect(_choose.bind(i + 1))
		add_child(card)
		_cards.append(card)
	_note.position = Vector2(240, 652)
	_note.size = Vector2(560, 44)
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_note)
	for button: Button in [_delete, _back]:
		button.size = Vector2(130, 44)
		button.position = Vector2(830 if button == _delete else 980, 652)
		button.mouse_entered.connect(button.grab_focus)
		add_child(button)
	_delete.name = "Delete"
	_delete.text = "Delete"
	_delete.pressed.connect(_delete_picked)
	_back.name = "Back"
	_back.text = "Back"
	_back.pressed.connect(close)
	for i in SaveFile.SLOTS:
		for side in 4:
			var next: int = NEXT[i][side]
			_cards[i].set_focus_neighbor([SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM][side], (_cards[next] if next >= 0 else _delete).get_path())


## `slot`: the one to start on.
func open(slot: int) -> void:
	visible = true
	_refresh()
	_cards[clampi(slot, 1, SaveFile.SLOTS) - 1].grab_focus()


func close() -> void:
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible or Game.is_travelling():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event is InputEventKey and event.is_pressed() and not event.is_echo() and (event as InputEventKey).physical_keycode == KEY_DELETE:
		get_viewport().set_input_as_handled()
		_delete_picked()


func _refresh() -> void:
	for i in SaveFile.SLOTS:
		var data := SaveFile.read_slot(i + 1)
		var text := EMPTY
		if not data.is_empty():
			text = "%s\n%s" % [data.get("room", "?"), Game.time_text(data.get("played", 0))]
			if data.get("pearls", 0) > 0:
				text += ",  %d pearls" % data["pearls"]
		elif SaveFile.is_taken(i + 1):
			text = "Damaged"
		_cards[i].text = text
		_cards[i].modulate.a = 1.0 if SaveFile.is_taken(i + 1) else 0.7
		_arms[i].modulate = BUSY_ARM if SaveFile.is_taken(i + 1) else EMPTY_ARM
	_pick(_picked)


func _pick(slot: int) -> void:
	# Only the one you're on offers a new game, so it's clear they're eight places for one
	for i in SaveFile.SLOTS:
		if not SaveFile.is_taken(i + 1):
			_cards[i].text = "New game" if i + 1 == slot else EMPTY
	_picked = slot
	_sure = false
	_delete.text = "Delete"
	_delete.disabled = not SaveFile.is_taken(slot)
	if not SaveFile.is_taken(slot):
		_note.text = "Arm %d is free" % slot
	elif SaveFile.read_slot(slot).is_empty():
		_note.text = "Arm %d: this save is damaged and can't be read" % slot
	else:
		_note.text = "Arm %d: go on from here" % slot


func _choose(slot: int) -> void:
	if not SaveFile.is_taken(slot):
		Game.new_game(slot)
	elif not SaveFile.read_slot(slot).is_empty():
		Game.continue_game(slot)


## Asks once.
func _delete_picked() -> void:
	if not SaveFile.is_taken(_picked):
		return
	if not _sure:
		_sure = true
		_delete.text = "Sure?"
		_note.text = "Delete arm %d for good? Press again." % _picked
		return
	SaveFile.erase(_picked)
	_refresh()
	_cards[_picked - 1].grab_focus()
