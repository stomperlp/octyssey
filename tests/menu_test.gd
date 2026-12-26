extends TestCase
## Checks the title screen, the pause menu and the settings, mostly by pressing real
## keys and buttons. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/menu_test.tscn

const ARENA := "res://levels/combat_room.tscn"

var menu: SettingsMenu
var pause: PauseMenu


func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	await get_tree().process_frame
	menu = Game.get_node("SettingsMenu")
	pause = Game.get_node("PauseMenu")
	await _title()
	await _hints()
	await _big_gui()
	await _controls()
	await _others()
	await _pausing()
	await _debug_menu()
	finish()


func _title() -> void:
	check("the game starts with the title screen", ProjectSettings.get_setting("application/run/main_scene") == Game.TITLE)
	await _go(Game.TITLE)
	check("without a save there's no Continue", not _button("Continue").visible and _button("NewGame").has_focus())
	await _press(KEY_I)
	await _press(KEY_ESCAPE)
	check("the game's own menus stay closed here", not pause.visible and not (Game.get_node("GameMenu") as GameMenu).visible and not get_tree().paused)
	await _press(KEY_S)
	check("the movement keys work in menus", _button("Settings").has_focus())
	await _press(KEY_ENTER)
	check("settings open from the title screen", menu.visible)
	await _press(KEY_ESCAPE)
	check("...and close again", not menu.visible and _button("Settings").has_focus())
	await _press(KEY_UP)
	await _press(KEY_ENTER)
	await _press(KEY_ENTER)
	await frames(60)
	check("New game starts it", Game.is_playing() and Game._real_game)

	SaveFile.write({"owned": [&"tentacle"], "arms": [], "fates": {}, "level": ARENA, "gate": "SaveEel", "room": "The arena", "played": 754})
	Game.to_title()
	await frames(60)
	check("with a save, Continue comes first (%s)" % _title_note(), _button("Continue").has_focus() and _title_note() == "The arena, 12 min played")
	await _press(KEY_DOWN)
	await _press(KEY_ENTER)
	await frames(60)
	var slots := get_tree().current_scene.get_node("Slots") as SaveSlots
	check("New game shows the eight arms, on the first free one", slots.visible and slots._cards.size() == 8 and slots._cards[1].has_focus()
		and slots._cards[1].text == "New game" and slots._cards[0].text == "The arena\n12 min")
	check("...and everything fits", slots._cards.all(func(c: Button) -> bool: return Rect2(0, 0, 1280, 650).encloses(c.get_global_rect())))
	var reached := {slots._cards[1]: true}
	for round_trip in 4:
		for card: Button in slots._cards.filter(func(c: Button) -> bool: return c in reached):
			for way: Key in [KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN]:
				card.grab_focus()
				await _press(way)
				reached[get_viewport().gui_get_focus_owner()] = true
	check("the keys reach all of them (%d)" % reached.size(), slots._cards.all(func(c: Button) -> bool: return c in reached) and slots._back in reached)
	slots._cards[0].grab_focus()
	await _press(KEY_DELETE)
	check("deleting asks first", "for good" in slots._note.text and SaveFile.is_taken(1))
	await _press(KEY_RIGHT)
	slots._cards[0].grab_focus()
	await _press(KEY_DELETE)
	check("...every time", SaveFile.is_taken(1))
	slots._cards[1].grab_focus()
	slots._cards[0].grab_focus()
	var below := slots._delete.get_global_rect()
	check("the button to delete touches its own card and no other", slots._delete.visible and slots._cards[0].get_global_rect().grow(1.0).intersects(below)
		and slots._cards.slice(1).all(func(c: Button) -> bool: return not c.get_global_rect().intersects(below)))
	slots._delete.pressed.emit()
	check("...and is for the one you're on", "arm 1 " in slots._note.text and SaveFile.is_taken(1))
	slots._cards[1].grab_focus()
	check("...there's none for an empty one", not slots._delete.visible)
	SaveFile.use(4)
	SaveFile.write({"room": "gone soon"})
	slots.open(4)
	await _press(KEY_DELETE)
	await _press(KEY_DELETE)
	check("twice does it, only that one", not SaveFile.is_taken(4) and SaveFile.is_taken(1) and slots._cards[3].text == "New game")
	await _press(KEY_ESCAPE)
	check("Escape goes back", not slots.visible and _button("NewGame").has_focus())
	await _press(KEY_DOWN)
	await _press(KEY_ENTER)
	check("Saved games starts on the one you played", slots._cards[0].has_focus())
	await _press(KEY_ENTER)
	await frames(60)
	check("...and goes on with it", Game.is_playing() and _level().scene_file_path == ARENA and SaveFile.slot == 1)
	Game.to_title()
	await frames(60)
	await _press(KEY_ENTER)
	await frames(60)
	check("Continue continues", Game.is_playing() and _level().scene_file_path == ARENA)
	Game.to_title()
	await frames(60)


## Hints name the buttons of what you play with.
func _hints() -> void:
	check("hints name the keys", Settings.keys_text("jump") == "Space/Z")
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_LEFT_STICK
	Settings._input(button)
	check("...or the buttons, once you use a gamepad", Settings.keys_text("jump") == "A" and Settings.keys_text("debug_panel") == "F1")
	var drift := InputEventJoypadMotion.new()
	drift.axis_value = 0.2
	Settings._input(InputEventKey.new())
	Settings._input(drift)
	check("...a stick that isn't quite still doesn't count", Settings.keys_text("jump") == "Space/Z")


func _big_gui() -> void:
	Settings.change("display", "gui_scale", 1.5)
	await frames(2)
	var game_menu := Game.get_node("GameMenu") as GameMenu
	var hint := game_menu.get_final_transform() * game_menu._hint.get_global_rect()
	var tabs := game_menu.get_final_transform() * game_menu._row.get_global_rect()
	var screen := Rect2(Vector2.ZERO, GuiScale.SCREEN)
	check("at the biggest GUI size the menu still fits", screen.encloses(hint) and screen.encloses(tabs))
	Settings.change("display", "gui_scale", 1.0)
	await frames(2)


func _controls() -> void:
	menu.open()
	await _press(KEY_PAGEDOWN)
	check("Page Down goes to the next tab", menu._tabs.get_tab_title(menu._tabs.current_tab) == "Keyboard")
	var bad := []
	for action in Settings.GAMEPLAY_ACTIONS + Settings.DEBUG_ACTIONS:
		if not TabMenu._names.has(action) or Settings.inputs("debug_keys" if action in Settings.DEBUG_ACTIONS else "keyboard", action).is_empty():
			bad.append(action)
	check("every action has a name and a key %s" % [bad], bad.is_empty())

	await _rebind("keyboard", "jump", 0, KEY_G)
	check("a new key works", _does(KEY_G, "jump") and not _does(KEY_SPACE, "jump") and _does(KEY_Z, "jump"))
	check("...is shown", _binding("keyboard", "jump", 0).text == "G" and Settings.keys_text("jump") == "G/Z")
	await _rebind("keyboard", "dash", 0, KEY_G)
	check("one that's taken trades places", _does(KEY_G, "dash") and not _does(KEY_G, "jump") and _does(KEY_SHIFT, "jump"))
	check("...and you're told (%s)" % menu._hint.text, "Jump" in menu._hint.text)
	await _rebind("keyboard", "dash", 1, KEY_H)
	check("one put in an empty slot leaves the other without (%s)" % menu._hint.text, _does(KEY_H, "dash") and not _does(KEY_H, "arm_1") and "nothing" in menu._hint.text)
	await _rebind("keyboard", "heal", 0, KEY_F1)
	check("debug keys trade too", _does(KEY_F1, "heal") and _does(KEY_F, "debug_panel"))
	await _rebind("keyboard", "move_left", 0, KEY_LEFT)
	check("the same key in its other slot swaps the two", Array(Settings.inputs("keyboard", "move_left")) == ["Left", "A"])
	var before := Settings.keys_text("menu")
	await _rebind("keyboard", "menu", 0, KEY_ESCAPE)
	check("Escape: never mind", Settings.keys_text("menu") == before and menu.visible and menu._waiting.is_empty())
	await _rebind("keyboard", "menu", 1, KEY_DELETE)
	check("Delete: none", Settings.keys_text("menu") == "Tab" and _binding("keyboard", "menu", 1).text == "–")
	_binding("keyboard", "menu", 0).pressed.emit()
	await frames(int(SettingsMenu.WAIT_TIME * 60.0) + 10)
	check("it doesn't wait forever", menu._waiting.is_empty() and Settings.keys_text("menu") == "Tab")

	# --- gamepad
	menu._tabs.current_tab = 2
	await frames(3)
	var view := menu._tabs.get_current_tab_control().find_children("*", "GamepadView", true, false)[0] as GamepadView
	check("the gamepad has its own tab, with a drawing that says what buttons do", view.is_visible_in_tree() and view.has_labels()
		and view.label_text("A") == "Jump, float" and view.label_text("LeftStick") == "Move" and view.label_text("Y") == "Bag" and view.label_text("RStick") == "Achievements")
	check("every input is on it", (Settings.JOY_BUTTONS.keys() + Settings.JOY_AXES.keys()).all(func(n: String) -> bool: return GamepadView.PARTS.has(n)))
	_binding("gamepad", "dash", 0).grab_focus()
	await frames(2)
	check("the button of the action you're on is lit", view._chosen == ["X"])
	view._fit()
	var lt: Vector2 = view._origin() + (GamepadView.PARTS["LT"][0] as Vector2) * view._scale
	check("clicking one takes you to its action", view.part_at(lt) == "LT")
	view.clicked.emit("LT")
	check("...", _binding("gamepad", "arm_1", 0).has_focus())
	var held := InputEventJoypadButton.new()
	held.button_index = JOY_BUTTON_Y
	held.pressed = true
	Input.parse_input_event(held)
	await frames(2)
	check("pressing one lights it up", view._down.has("Y"))
	held = held.duplicate()
	held.pressed = false
	Input.parse_input_event(held)
	await frames(2)
	_binding("gamepad", "jump", 0).pressed.emit()
	await _press(KEY_U)
	check("a key does nothing while it waits for a button", not menu._waiting.is_empty() and Array(Settings.inputs("gamepad", "jump")) == ["A"])
	await _pad(JOY_BUTTON_Y)
	check("a gamepad button", Array(Settings.inputs("gamepad", "jump")) == ["Y"] and view.label_text("Y") == "Jump, float")
	_binding("gamepad", "jump", 1).pressed.emit()
	for amount: float in [0.3, 0.9, 0.0]:
		var stick := InputEventJoypadMotion.new()
		stick.axis = JOY_AXIS_RIGHT_Y
		stick.axis_value = -amount
		Input.parse_input_event(stick)
		await get_tree().process_frame
	check("...and a stick, once it's pushed far enough", Array(Settings.inputs("gamepad", "jump")) == ["Y", "RightStickUp"])

	# --- kept
	var file := ConfigFile.new()
	await frames(40)
	check("changes are written to the file", file.load(Settings.user_path) == OK and file.get_value("keyboard", "dash") == ["G", "H"])
	check("...only what's different", not file.has_section_key("keyboard", "move_right"))
	Settings.load_settings()
	check("...and still there after a restart", _does(KEY_G, "dash") and Array(Settings.inputs("gamepad", "jump")) == ["Y", "RightStickUp"])
	Settings.reset(menu._keys_of[1])
	check("Reset leaves the other tabs alone", _does(KEY_SPACE, "jump") and Array(Settings.inputs("gamepad", "jump")) == ["Y", "RightStickUp"])
	Settings.reset(menu._keys_of[2])
	check("Reset this tab brings them back", _does(KEY_SPACE, "jump") and _does(KEY_H, "arm_1") and Array(Settings.inputs("gamepad", "jump")) == ["A"])
	menu.close()


func _others() -> void:
	menu.open()
	menu._tabs.current_tab = 3
	await frames(2)
	await _press(KEY_DOWN)
	for i in 10:
		await _press(KEY_LEFT)
	var master := AudioServer.get_bus_index(&"Master")
	check("the volume goes down with the keys (%.1f dB)" % AudioServer.get_bus_volume_db(master),
		is_equal_approx(Settings.get_value("audio", "master"), 0.5) and is_equal_approx(AudioServer.get_bus_volume_db(master), linear_to_db(0.5)))
	Settings.change("audio", "music", 0.0)
	check("all the way down is silent, just for that one", AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Effects")))
	for share in range(5, 100, 5):
		Settings.change("audio", "effects", snappedf(share * 0.01, 0.01))
		Settings._write()
		var kept := ConfigFile.new()
		check_quietly("a volume of %d %% is written down" % share, kept.load(Settings.user_path) == OK and is_equal_approx(kept.get_value("audio", "effects", -1.0), share * 0.01))
	Settings.reset(menu._keys_of[3])
	check("...and back", not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")) and AudioServer.get_bus_volume_db(master) == 0.0)

	Settings.change("display", "fullscreen", true)
	var resolution := _choice_showing("the whole screen")
	check("fullscreen always uses the whole screen", resolution != null and resolution.disabled)
	Settings.change("display", "fullscreen", false)
	check("...a window has a size", not resolution.disabled and "1280" in resolution.text)
	check("sizes are read right", Settings.size_of("1920x1080") == Vector2i(1920, 1080) and Settings.size_of("junk") == Vector2i(1280, 720))
	Settings.change("display", "max_fps", 144)
	check("frame limit", Engine.max_fps == 144)
	Settings.change("display", "max_fps", 0)
	Settings.change("display", "gui_scale", 1.5)
	await frames(3)
	check("the settings still fit when the GUI is bigger", menu.scale == Vector2(1.5, 1.5) and (menu._root.size * 1.5).is_equal_approx(GuiScale.SCREEN))
	for amount: float in [1.0, 1.5]:
		Settings.change("display", "gui_scale", amount)
		var cut := await _cut_off_texts()
		check("no text is cut off at %d %% %s" % [roundi(amount * 100.0), cut], cut.is_empty())
	await _go(ARENA)
	var hud := (_level() as Level).hud
	check("the HUD grows too, from its corner", hud.scale == Vector2(1.5, 1.5) and hud.offset == Vector2.ZERO)
	Settings.change("display", "gui_scale", 1.0)
	check("...and shrinks right away", hud.scale == Vector2.ONE)

	var player := _level().get_node("Player") as Player
	Settings.change("general", "screen_shake", 0.0)
	player.shake(10.0)
	check("no screen shake", player.camera._shake == 0.0)
	Settings.change("general", "hit_freeze", false)
	Game.hit_stop(0.1)
	check("no freezing on hits", Engine.time_scale == 1.0)
	Settings.reset(menu._keys_of[0])

	# --- someone edited the file, badly
	await frames(40)  # (nothing left to write)
	var file := FileAccess.open(Settings.user_path, FileAccess.WRITE)
	file.store_string("[display]\ngui_scale=\"big\"\nvsync=[]\n[keyboard]\njump=5\ndash=\"Q\"\n[audio]\nmaster=99\n")
	file.close()
	Settings.load_settings()
	check("nonsense in the file is ignored", GuiScale.amount() == 1.0 and _does(KEY_SPACE, "jump") and _does(KEY_Q, "dash") and AudioServer.get_bus_volume_db(master) == 0.0)
	Settings.reset([["display", "gui_scale"], ["display", "vsync"], ["keyboard", "jump"], ["keyboard", "dash"], ["audio", "master"]])
	menu.close()


func _pausing() -> void:
	Game.new_game()
	await frames(60)
	Game.set_unlocked(Abilities.DASH, false)
	await _press(KEY_ESCAPE)
	check("Escape pauses", pause.visible and get_tree().paused)
	check("the pause menu is in the middle", is_equal_approx(pause._box.get_rect().get_center().x, GuiScale.SCREEN.x * 0.5))
	await _press(KEY_I)
	check("the tool menu stays closed meanwhile", not (Game.get_node("GameMenu") as GameMenu).visible)
	await _press(KEY_ESCAPE)
	check("...and goes on", not pause.visible and not get_tree().paused)
	await _press(KEY_ESCAPE)
	await _press(KEY_DOWN)
	await _press(KEY_ENTER)
	check("settings open from here", menu.visible and pause.visible)
	Settings.change("general", "show_fps", true)
	Settings.reset([["general", "show_fps"]])
	check("changing a setting doesn't touch your abilities", not Game.has(Abilities.DASH))
	await _press(KEY_ESCAPE)
	check("Escape goes back one step at a time", not menu.visible and pause.visible and get_tree().paused)
	await _press(KEY_ESCAPE)
	await _press(KEY_TAB)
	await _press(KEY_ESCAPE)
	check("Escape in the tool menu doesn't open the pause menu", not pause.visible and not get_tree().paused)
	await _press(KEY_ESCAPE)
	await _press(KEY_DOWN)
	await _press(KEY_DOWN)
	await _press(KEY_ENTER)
	await frames(40)
	check("leaving asks twice", Game.is_playing() and pause.visible)
	await _press(KEY_ENTER)
	await frames(60)
	check("...then goes to the title screen, unpaused", _level().scene_file_path == Game.TITLE and not pause.visible and not get_tree().paused)


func _debug_menu() -> void:
	check("the settings have nothing for testing in them", range(menu._tabs.get_tab_count()).map(menu._tabs.get_tab_title) == ["General", "Keyboard", "Gamepad", "Sound", "Video"])
	var had := get_viewport().gui_get_focus_owner()
	await _press(KEY_F2)
	check("the debug menu opens on the title screen too", Debug.menu.visible and not menu.visible and not get_tree().paused)
	await _press(KEY_F2)
	check("...its key closes it, and you're back where you were", not Debug.menu.visible and had != null and get_viewport().gui_get_focus_owner() == had)
	Game.new_game()
	await frames(60)
	await _press(KEY_ESCAPE)
	await _press(KEY_F2)
	check("...and over the pause menu", Debug.menu.visible and pause.visible)
	for amount: float in [1.5, 1.0]:
		Settings.change("display", "gui_scale", amount)
		var cut := await _cut_off_texts(Debug.menu)
		check("nothing's cut off in there at %d %% %s" % [roundi(amount * 100.0), cut], cut.is_empty())
	await _press(KEY_ESCAPE)
	check("Escape goes back to that", not Debug.menu.visible and pause.visible and get_tree().paused)
	await _press(KEY_F2)
	Settings.change("abilities", "dash", true)
	check("what new games start with doesn't change this one", not Game.has(Abilities.DASH))
	Game.set_fate(Eel.KRESNEK, Eel.Fate.DEAD)
	Debug.revive_bosses()
	await frames(60)
	check("Bosses are back: closes the menus and restarts the room", Game.fate(Eel.KRESNEK) == 0 and not Debug.menu.visible and not pause.visible and not get_tree().paused)
	Game.new_game()
	await frames(60)
	check("...but the next one", Game.has(Abilities.DASH))
	Settings.reset(Debug.menu._keys_of[3])
	Debug.reload()
	check("Reload settings.cfg gives you what it says", not Game.has(Abilities.DASH))
	Game.unlock_everything()
	check("you can have everything for testing", Game.arm_count() == 4 and Game.has(Tools.SHIELD) and not Game.has(Abilities.PEARL))
	Debug.hitboxes = true
	Debug.hitboxes = false
	await _press(KEY_ESCAPE)
	Debug.menu.open()
	Debug.teleport("res://tests/creature_room.tscn", "GateBack")
	await frames(90)
	check("teleporting takes you there, menus closed", _level() is CreatureRoom and not Debug.menu.visible and not pause.visible and not get_tree().paused)
	Game.new_game()
	await frames(60)


# ---------------------------------------------------------------- helpers

## Only says something if it's wrong.
func check_quietly(what: String, ok: bool) -> void:
	if not ok:
		check(what, false)


## Texts in the settings that don't fit where they are, on any tab.
func _cut_off_texts(of: TabMenu = menu) -> Array[String]:
	var cut: Array[String] = []
	for tab in of._tabs.get_tab_count():
		of._tabs.current_tab = tab
		await frames(3)
		for node: Control in of._tabs.get_current_tab_control().find_children("*", "Control", true, false):
			if not (node is Label or node is Button) or node.get("text") == "" or node.get("autowrap_mode") == TextServer.AUTOWRAP_WORD_SMART:
				continue
			var room := node.size.x
			if node is Button:
				room -= node.get_theme_stylebox("normal").get_minimum_size().x
			var width := node.get_theme_font("font").get_string_size(node.get("text"), HORIZONTAL_ALIGNMENT_LEFT, -1, node.get_theme_font_size("font_size")).x
			if width > room + 0.5:
				cut.append("%s (%d in %d)" % [node.get("text"), width, room])
	return cut


func _rebind(section: String, action: String, slot: int, key: Key) -> void:
	_binding(section, action, slot).pressed.emit()
	await _press(key)


func _binding(section: String, action: String, slot: int) -> Button:
	for button: Button in menu.find_children("*", "Button", true, false):
		if button.get_meta("binding", {}) == {"section": section, "action": action, "slot": slot}:
			return button
	return null


func _choice_showing(text: String) -> ChoiceButton:
	for button: Button in menu.find_children("*", "Button", true, false):
		if button is ChoiceButton and button.text == text:
			return button
	return null


func _does(key: Key, action: String) -> bool:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	return event.is_action(action)


func _press(key: Key) -> void:
	press_key(key)
	for i in 4:
		await get_tree().process_frame


func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame


func _button(button: String) -> Button:
	return _level().get_node("Buttons/" + button)


func _title_note() -> String:
	return (_level().get_node("Buttons/Note") as Label).text


func _level() -> Node:
	return get_tree().current_scene


func _go(scene: String) -> void:
	get_tree().change_scene_to_file(scene)
	await get_tree().scene_changed
	await frames(10)
