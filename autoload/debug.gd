extends CanvasLayer
## Everything for testing the game (autoloaded as "Debug"). Hidden until you press
## its key (F1): a small panel in the corner that lists the debug keys and every ability
## and tool there is. Only while it's open, R restarts the room, F5 reloads settings.cfg,
## the number keys give or take abilities and tools, Insert gives you everything,
## Backspace makes the game forget what became of the bosses, and Delete starts a new game.
## The same things are in the settings menu, on the tab "Debug", where the keys can be
## changed too. Exported release builds have none of this.

signal hitboxes_toggled
signal invulnerable_toggled

const ROW_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL]  # one for each ability and tool
const WIDTH := 236.0
const ON := Color(0.75, 1.0, 0.8)
const OFF := Color(0.55, 0.58, 0.66)

var hitboxes := false:
	set(value):
		hitboxes = value
		hitboxes_toggled.emit()
## Nothing costs you hearts. Hits pass right through you, spikes still send you back.
var invulnerable := false:
	set(value):
		invulnerable = value
		invulnerable_toggled.emit()

var _rows: Array[Label] = []
var _keys: Label


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = OS.is_debug_build() and Settings.get_value("debug", "show_panel", false)
	hitboxes = OS.is_debug_build() and Settings.get_value("debug", "show_hitboxes", false)
	invulnerable = OS.is_debug_build() and Settings.get_value("debug", "invulnerable", false)
	GuiScale.add(self, Vector2(1280, 0))
	set_process_unhandled_input(OS.is_debug_build())
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -WIDTH - 12.0
	panel.offset_right = -12.0
	panel.offset_top = 12.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.modulate.a = 0.85
	add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	panel.add_child(list)
	for what in Unlocks.all():
		_rows.append(_add_line(list))
	_keys = _add_line(list)
	_keys.modulate = OFF
	Game.unlocks_changed.connect(_refresh)
	Settings.reloaded.connect(_refresh)
	_refresh()


func _add_line(list: Control) -> Label:
	var line := Label.new()
	line.add_theme_font_size_override("font_size", 13)
	list.add_child(line)
	return line


func _refresh() -> void:
	var all := Unlocks.all()
	for i in all.size():
		_rows[i].text = " %s  %s" % [OS.get_keycode_string(ROW_KEYS[i]).replace("Minus", "-").replace("Equal", "=") if i < ROW_KEYS.size() else " ", Unlocks.title(all[i])]
		_rows[i].modulate = ON if Game.has(all[i]) else OFF
	_keys.text = " Insert  everything\n Backspace  bosses are back\n Delete  new game\n %s hitboxes   %s invulnerable\n %s restart   %s reload settings\n %s close" % [
		Settings.keys_text("debug_hitboxes"), Settings.keys_text("debug_invulnerable"), Settings.keys_text("debug_restart"),
		Settings.keys_text("debug_reload"), Settings.keys_text("debug_panel")]


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("debug_panel"):
		visible = not visible
	elif event.is_action_pressed("debug_hitboxes"):
		hitboxes = not hitboxes
	elif event.is_action_pressed("debug_invulnerable"):
		invulnerable = not invulnerable
	elif not visible:
		return  # whoever only plays shouldn't restart the room by accident
	elif event.is_action_pressed("debug_reload"):
		reload()
	elif event.is_action_pressed("debug_restart"):
		Game.restart()
	elif event is InputEventKey:
		var key := (event as InputEventKey).physical_keycode
		match key:
			KEY_INSERT:
				Game.unlock_everything()
			KEY_BACKSPACE:
				revive_bosses()
			KEY_DELETE:
				Game.new_game()
		var i := ROW_KEYS.find(key)
		if i >= 0 and i < _rows.size():
			var what := Unlocks.all()[i]
			Game.set_unlocked(what, not Game.has(what))


## They don't remember you either.
func revive_bosses() -> void:
	Game.forget_fates()
	Game.remember(CaveMouth.LOST_BEFORE, false)
	Game.remember(BossArena.ESCAPE_SEEN, false)
	Game.restart()


## Off to where new creatures can be tried out (see tests/creature_room.gd).
func creature_room() -> void:
	_try_out("creature_room")


## The same for streams, the double jump and the fast fall.
func current_room() -> void:
	_try_out("current_room")


func _try_out(room: String) -> void:
	Game.travel("res://tests/%s.tscn" % room, "GateBack", get_tree().get_first_node_in_group("player") as Player)


## Reads settings.cfg again, and gives you what it says you start with.
func reload() -> void:
	Settings.load_settings()
	Game.reset_unlocks()
