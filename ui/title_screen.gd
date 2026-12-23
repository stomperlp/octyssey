extends Control
## The title screen: what the game starts with. Rough for now. The look is all in
## title_screen.tscn.

@onready var _buttons: Control = $Buttons
@onready var _continue: Button = $Buttons/Continue
@onready var _new_game: Button = $Buttons/NewGame
@onready var _load: Button = $Buttons/Load
@onready var _settings: Button = $Buttons/Settings
@onready var _quit: Button = $Buttons/Quit
@onready var _note: Label = $Buttons/Note
@onready var _octopus: Node2D = $Octopus
@onready var _slots: SaveSlots = $Slots

var _save := {}
var _t := 0.0


func _ready() -> void:
	SaveFile.adopt_old()
	_look_at_saves()
	for button: Button in [_continue, _new_game, _load, _settings, _quit]:
		button.focus_entered.connect(_show_note.bind(button))
		button.mouse_entered.connect(button.grab_focus)
	_continue.pressed.connect(Game.continue_game)
	_new_game.pressed.connect(func() -> void: _open_slots(_new_game, maxi(SaveFile.first_free(), 1)))
	_load.pressed.connect(func() -> void: _open_slots(_load, maxi(SaveFile.latest(), 1)))
	_settings.pressed.connect(_open_settings)
	_quit.pressed.connect(get_tree().quit)
	Settings.reloaded.connect(_fit)
	_fit()
	(_continue if _continue.visible else _new_game).grab_focus()


func _fit() -> void:
	_buttons.scale = Vector2.ONE * GuiScale.amount()


func _process(delta: float) -> void:
	_t += delta
	_octopus.position.y = 330.0 + sin(_t * 1.1) * 10.0
	_octopus.rotation = sin(_t * 0.7) * 0.04


func _look_at_saves() -> void:
	_save = SaveFile.read_slot(maxi(SaveFile.latest(), 1))
	_continue.visible = not _save.is_empty()
	_load.visible = range(1, SaveFile.SLOTS + 1).any(SaveFile.is_taken)


func _open_slots(from: Button, slot: int) -> void:
	for thing: CanvasItem in [_buttons, _octopus, $Name, $Subtitle]:
		thing.visible = false
	_slots.open(slot)
	await _slots.closed
	for thing: CanvasItem in [_buttons, _octopus, $Name, $Subtitle]:
		thing.visible = true
	_look_at_saves()
	(from if from.visible else _new_game).grab_focus()


func _open_settings() -> void:
	var menu := Game.get_node("SettingsMenu") as SettingsMenu
	menu.open()
	await menu.closed
	if is_inside_tree():
		_settings.grab_focus()


func _show_note(button: Button) -> void:
	_note.text = ""
	if button == _continue:
		_note.text = "%s, %s played" % [_save.get("room", "?"), Game.time_text(_save.get("played", 0))]
	elif button == _new_game and SaveFile.first_free() == 0:
		_note.text = "All eight arms are full. Delete one first."
