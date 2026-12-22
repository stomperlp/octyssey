extends Control
## The title screen: what the game starts with. Rough for now. The look is all in
## title_screen.tscn.

@onready var _buttons: Control = $Buttons
@onready var _continue: Button = $Buttons/Continue
@onready var _new_game: Button = $Buttons/NewGame
@onready var _settings: Button = $Buttons/Settings
@onready var _quit: Button = $Buttons/Quit
@onready var _note: Label = $Buttons/Note
@onready var _octopus: Node2D = $Octopus

var _save := {}
var _sure := false
var _t := 0.0


func _ready() -> void:
	_save = SaveFile.read()
	_continue.visible = not _save.is_empty()
	for button: Button in [_continue, _new_game, _settings, _quit]:
		button.focus_entered.connect(_show_note.bind(button))
		button.mouse_entered.connect(button.grab_focus)
	_continue.pressed.connect(Game.continue_game)
	_new_game.pressed.connect(_start_new_game)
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


func _start_new_game() -> void:
	if not _save.is_empty() and not _sure:
		_sure = true
		_note.text = "Your old save is replaced the first time you save. Press again to start."
		return
	Game.new_game()


func _open_settings() -> void:
	var menu := Game.get_node("SettingsMenu") as SettingsMenu
	menu.open()
	await menu.closed
	if is_inside_tree():
		_settings.grab_focus()


func _show_note(button: Button) -> void:
	_sure = false
	_note.text = ""
	if button == _continue:
		_note.text = "%s, %s played" % [_save.get("room", "?"), Game.time_text(_save.get("played", 0))]
	elif SaveFile.is_damaged():
		_note.text = "There's a saved game, but it's damaged and can't be read."
