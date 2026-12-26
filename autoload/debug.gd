extends CanvasLayer
## Everything for testing the game (autoloaded as "Debug"). One line turns all of it off:
## `enabled` under [debug] in settings.cfg. Exported release builds never have it.
## There are three ways in:
##   - a menu of its own (F2, see DebugMenu): every gate and save hole there is, all the
##     switches and buttons, stored moments, and what every key is
##   - keys that always work: flying, numbers, hitboxes, invulnerable, storing and loading a
##     moment, stopping the game and going frame by frame, its speed, the zoom, the HUD
##   - a small panel (F1) that lists every ability and tool. Only while it's open, the number
##     keys give or take those, and the keys that could spoil a game work: restart, new game
## To add a switch: a variable here with `changed.emit()`, a line in SWITCHES, and maybe a
## key (Settings.DEBUG_ACTIONS, DebugMenu.ACTION_NAMES, settings.cfg and _press).

signal hitboxes_toggled
signal invulnerable_toggled
signal changed  ## any of the switches

const ROW_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL]  # one for each ability and tool
const WIDTH := 236.0
const ON := Color(0.75, 1.0, 0.8)
const OFF := Color(0.55, 0.58, 0.66)
const SPEEDS: Array[float] = [0.1, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 4.0]
const ZOOM_STEP := 1.25
const WIDEST := 24.0  # times what you normally see: enough for all of the reef
const CLOSEST := 0.25
const STRONG := 25  # times the damage: one hit for nearly everything

## Switches that are forgotten when the game closes: variable -> what it's called.
const SWITCHES := {
	&"flying": "Fly through walls",
	&"info": "Numbers",
	&"endless_ink": "Endless ink",
	&"endless_jumps": "Endless jumps",
	&"strong": "Everything dies in one hit",
	&"enemies_frozen": "Enemies stand still",
	&"hud_hidden": "Hide the HUD",
	&"see_all": "See what's undiscovered",
}

var hitboxes := false:
	set(value):
		hitboxes = value
		hitboxes_toggled.emit()
## Nothing costs you hearts. Hits pass right through you, spikes still send you back.
var invulnerable := false:
	set(value):
		invulnerable = value
		invulnerable_toggled.emit()
## Through everything, and nothing can touch you (see Player). Dash is faster, a click puts you there.
var flying := false:
	set(value):
		flying = value
		changed.emit()
var info := false:  ## see DebugInfo
	set(value):
		info = value
		changed.emit()
var endless_ink := false:
	set(value):
		endless_ink = value
		changed.emit()
var endless_jumps := false:
	set(value):
		endless_jumps = value
		changed.emit()
var strong := false:
	set(value):
		strong = value
		changed.emit()
var enemies_frozen := false:
	set(value):
		enemies_frozen = value
		for thing in opponents():
			thing.set_physics_process(not value)
		changed.emit()
var hud_hidden := false:
	set(value):
		hud_hidden = value
		changed.emit()
var see_all := false:
	set(value):
		see_all = value
		changed.emit()
## How much more you see than normal: 2 is twice as wide. The map only counts what you'd
## see without it.
var scope := 1.0:
	set(value):
		scope = clampf(value, CLOSEST, WIDEST)
		changed.emit()

var menu: DebugMenu  ## null when all this is off

var _rows: Array[Label] = []
var _keys: Label
var _stopped := false  # the whole game, to go through it frame by frame
var _steps := 0  # frames still to go on by


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not Settings.is_debug_on():
		visible = false
		set_process_unhandled_input(false)
		set_physics_process(false)
		return
	visible = Settings.get_value("debug", "show_panel", false)
	hitboxes = Settings.get_value("debug", "show_hitboxes", false)
	invulnerable = Settings.get_value("debug", "invulnerable", false)
	GuiScale.add(self, Vector2(1280, 0))
	add_child(DebugInfo.new())
	menu = DebugMenu.new()
	add_child(menu)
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
	Game.leaving.connect(func() -> void: _stopped = false)  # (Game starts the time again)
	Settings.reloaded.connect(_refresh)
	_refresh()


## New enemies and new rooms come along with what's switched on.
func _physics_process(_delta: float) -> void:
	if _stopped:  # (we come before the room, so what's decided here counts for this very frame)
		get_tree().paused = _steps <= 0
		_steps = maxi(_steps - 1, 0)
	if enemies_frozen:
		for thing in opponents():
			thing.set_physics_process(false)
	var room := get_tree().current_scene as Level
	if room != null and room.player != null:
		_apply_scope(room.player.camera)
	if room != null and room.hud != null and room.hud.visible == hud_hidden:
		room.hud.visible = not hud_hidden
		for layer_below: CanvasLayer in room.hud.find_children("*", "CanvasLayer", true, false):
			layer_below.visible = not hud_hidden


# ---------------------------------------------------------------- the panel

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
	_keys.text = " Insert  everything\n Backspace  bosses are back\n Delete  new game\n %s kill all   %s restart\n %s reload settings\n %s teleport, and all the rest\n %s close" % [
		Settings.keys_text("debug_kill_all"), Settings.keys_text("debug_restart"), Settings.keys_text("debug_reload"),
		Settings.keys_text("debug_menu"), Settings.keys_text("debug_panel")]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_pressed() and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if flying and _player() != null and not get_tree().paused:
			_player().global_position = _player().get_global_mouse_position()
		return
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("debug_panel"):
		visible = not visible
	elif not _press(event) and visible:  # whoever only plays shouldn't restart the room by accident
		_press_with_panel(event)


## Keys that work at any time. Was it one of those?
func _press(event: InputEvent) -> bool:
	if event.is_action_pressed("debug_hitboxes"):
		hitboxes = not hitboxes
	elif event.is_action_pressed("debug_invulnerable"):
		invulnerable = not invulnerable
	elif event.is_action_pressed("debug_menu"):
		stop_game(false)
		menu.open()
	elif not Game.is_playing():
		return false  # the rest is only for while you play
	elif event.is_action_pressed("debug_fly"):
		toggle(&"flying")
	elif event.is_action_pressed("debug_info"):
		info = not info
	elif event.is_action_pressed("debug_store"):
		store(1)
	elif event.is_action_pressed("debug_load"):
		load_state(1)
	elif event.is_action_pressed("debug_stop"):
		stop_game(not _stopped)
	elif event.is_action_pressed("debug_step"):
		step()
	elif event.is_action_pressed("debug_slower"):
		change_speed(-1)
	elif event.is_action_pressed("debug_faster"):
		change_speed(1)
	elif event.is_action_pressed("debug_zoom_in"):
		zoom(ZOOM_STEP)
	elif event.is_action_pressed("debug_zoom_out"):
		zoom(1.0 / ZOOM_STEP)
	elif event.is_action_pressed("debug_zoom_reset"):
		zoom(0.0)
	elif event.is_action_pressed("debug_hud"):
		hud_hidden = not hud_hidden
	else:
		return false
	return true


func _press_with_panel(event: InputEvent) -> void:
	if event.is_action_pressed("debug_reload"):
		reload()
	elif event.is_action_pressed("debug_restart"):
		Game.restart()
	elif event.is_action_pressed("debug_kill_all"):
		kill_all()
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


# ---------------------------------------------------------------- cheats

func _player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


## One of SWITCHES, with a note that says so.
func toggle(what: StringName) -> void:
	set(what, not get(what))
	_say("%s: %s" % [SWITCHES[what], "on" if get(what) else "off"])


## The names of all that's switched on.
func what_is_on() -> Array[String]:
	var out: Array[String] = []
	for what: StringName in SWITCHES:
		if get(what) and what != &"info":
			out.append(SWITCHES[what])
	if invulnerable:
		out.append("Invulnerable")
	return out


## Can anything hurt you?
func is_safe() -> bool:
	return invulnerable or flying


## What one of your hits really does.
func hit(damage: int) -> int:
	return damage * STRONG if strong else damage


## Every enemy and boss in the room.
func opponents() -> Array[Node2D]:
	var out: Array[Node2D] = []
	for thing: Node in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("bosses"):
		if not thing.is_queued_for_deletion():
			out.append(thing as Node2D)
	return out


## Everything that can be hurt right now.
func kill_all() -> void:
	for thing in opponents():
		if thing is Eel:
			(thing as Eel).take_damage(9999)
		else:
			thing.call("take_hit", 9999, Vector2.ZERO)


func heal() -> void:
	var player := _player()
	player.heal(player.max_health)
	player.add_ink(player.max_ink)


## Pearls, and some of everything you can make things from.
func pay() -> void:
	Game.earn_pearls(50)
	for what: StringName in Materials.INFO:
		Game.gain_material(what, 3)


## They don't remember you either.
func revive_bosses() -> void:
	Game.forget_fates()
	Game.remember(CaveMouth.LOST_BEFORE, false)
	Game.remember(BossArena.ESCAPE_SEEN, false)
	Game.restart()


## Reads settings.cfg again, and gives you what it says you start with.
func reload() -> void:
	Settings.load_settings()
	Game.reset_unlocks()


# ---------------------------------------------------------------- going places

## To a gate or a save hole (see DebugPlaces).
func teleport(room: String, spot: String) -> void:
	Game.travel(room, spot, _player())


## Keeps this moment, to come back to with load_state.
func store(slot: int) -> void:
	if Game.is_travelling():
		return
	var err := DebugStates.store(slot, Game.snapshot())
	_say("Stored in %d" % slot if err == OK else "Couldn't store it! (%s)" % error_string(err))
	changed.emit()


func load_state(slot: int) -> void:
	var moment := DebugStates.read(slot)
	if moment.is_empty():
		_say("There's nothing in %d" % slot)
	else:
		Game.restore(moment)


# ---------------------------------------------------------------- time and camera

## Stops everything, to look at it. `step` goes on by one frame.
func stop_game(on: bool) -> void:
	if on == _stopped or (on and not Game.can_pause()):
		return
	_stopped = on
	_steps = 0
	get_tree().paused = on


func step() -> void:
	if not _stopped:
		stop_game(true)
		return
	_steps += 1


func is_stopped() -> bool:
	return _stopped


func change_speed(by: int) -> void:
	var now := SPEEDS.find(Game.speed)
	Game.speed = SPEEDS[clampi(now + by, 0, SPEEDS.size() - 1)]
	_say("Game speed: %d %%" % roundi(Game.speed * 100.0))


## 0: as it was.
func zoom(by: float) -> void:
	scope = 1.0 if by == 0.0 or absf(scope / by - 1.0) < 0.01 else scope / by
	_apply_scope(_player().camera)


## Every room has a camera of its own, and some change its zoom (they leave it alone while it has
## this mark).
func _apply_scope(camera: PlayerCamera) -> void:
	if scope != 1.0:
		if not camera.has_meta(&"zoom_was"):
			camera.set_meta(&"zoom_was", camera.zoom)
		camera.zoom = camera.get_meta(&"zoom_was") / scope
	elif camera.has_meta(&"zoom_was"):
		camera.zoom = camera.get_meta(&"zoom_was")
		camera.remove_meta(&"zoom_was")


func _say(text: String) -> void:
	Game.said.emit(text)
