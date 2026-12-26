class_name DebugMenu
extends TabMenu
## Everything for testing, apart from the settings: teleporting, cheats, stored moments, what
## you own, and the keys for all that. Debug makes it, and only Debug opens it (F2). Turn
## off [debug] enabled in settings.cfg and it isn't there.

const ACTION_NAMES := {
	&"debug_panel": "Debug panel", &"debug_menu": "This menu", &"debug_fly": "Fly through walls", &"debug_info": "Numbers",
	&"debug_hitboxes": "Hitboxes", &"debug_invulnerable": "Invulnerable",
	&"debug_store": "Store this moment", &"debug_load": "Load it", &"debug_stop": "Stop the game", &"debug_step": "Go on by one frame",
	&"debug_slower": "Slower", &"debug_faster": "Faster",
	&"debug_zoom_in": "Closer", &"debug_zoom_out": "Further away", &"debug_zoom_reset": "Normal zoom", &"debug_hud": "Hide the HUD",
	&"debug_reload": "Reload settings.cfg (panel open)", &"debug_restart": "Restart the room (panel open)", &"debug_kill_all": "Kill all (panel open)",
}


func _init() -> void:
	title = "Debug"


func _ready() -> void:
	super()
	layer = 61  # over the settings
	Debug.changed.connect(_refresh)


func _build() -> void:
	_names.merge(ACTION_NAMES)
	_build_teleport()
	_build_cheats()
	_build_moments()
	_build_unlocks()
	_build_keys()


## From the game, the pause menu or the title screen, but not over a dialog or another menu.
func open() -> void:
	if Game.is_travelling() or (Game.is_playing() and not Game.can_pause() and not (Game.get_node("PauseMenu") as PauseMenu).visible):
		return
	super()
	_paused_it = Game.can_pause()
	if _paused_it:
		get_tree().paused = true


## The key that opens it closes it too.
func _input(event: InputEvent) -> void:
	if visible and _waiting.is_empty() and event.is_action_pressed("debug_menu"):
		get_viewport().set_input_as_handled()
		close()
	else:
		super(event)


# ---------------------------------------------------------------- the tabs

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


func _build_cheats() -> void:
	_tab("Cheats")
	_buttons([["Heal and fill up ink", Debug.heal], ["Pearls and scrap", Debug.pay], ["Kill all", Debug.kill_all],
		["Bosses are back", Debug.revive_bosses], ["Restart the room", Game.restart]], true)
	_buttons([["New game", Game.new_game], ["Reload settings.cfg", Debug.reload]])
	_heading("Until you close the game")
	for what: StringName in Debug.SWITCHES:
		_cheat(Debug.SWITCHES[what], what)
	_heading("Also next time")
	for entry: Array in [["Debug panel", "show_panel", &"visible"], ["Hitboxes", "show_hitboxes", &"hitboxes"], ["Invulnerable", "invulnerable", &"invulnerable"]]:
		_toggle(entry[0], "debug", entry[1], func(on: bool) -> void: Debug.set(entry[2], on), func() -> bool: return Debug.get(entry[2]))


func _build_moments() -> void:
	_tab("Moments")
	_text("Keep this moment, and go back to it. The first one has its own keys.")
	for slot in range(1, DebugStates.SLOTS + 1):
		_moment(slot)


func _build_unlocks() -> void:
	_tab("Abilities and tools")
	_buttons([["Unlock everything", Game.unlock_everything]], true)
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


func _build_keys() -> void:
	_tab("Keys")
	for action in Settings.DEBUG_ACTIONS:
		_binding_row(action, [["debug_keys", 0], ["debug_keys", 1]])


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
