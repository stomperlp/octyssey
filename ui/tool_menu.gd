class_name ToolMenu
extends CanvasLayer
## Pauses the game and shows the octopus with a slot on each limb, next to the tools
## and abilities you have and the controls. Two ways to equip:
##   - highlight a tool and press the button of the arm that should get it
##   - pick a slot, then pick a tool (mouse, or move + Enter)
## The legs show the trinkets you've found (see Trinkets); they can't be moved around yet.
## Layout and textures are in tool_menu.tscn and ui/textures/.

const NORMAL := Color(0.8, 0.85, 0.9)
const FOCUSED := Color(1.35, 1.35, 1.35)
const PICKED := Color(1.0, 0.75, 1.0)
const ABILITY_COLOR := "f5a8d8"
const DIRECTIONS := {
	&"move_left": SIDE_LEFT, &"move_right": SIDE_RIGHT, &"move_up": SIDE_TOP, &"move_down": SIDE_BOTTOM,
}

var _slots: Array[TextureButton] = []
var _tools: Array[Button] = []
var _picked := 0  # the slot a clicked tool goes into

@onready var _info: Label = $Info
@onready var _abilities: RichTextLabel = $Abilities
@onready var _controls: Label = $Controls
@onready var _hint: Label = $Hint


func _ready() -> void:
	visible = false
	for i in Tools.ARM_SLOTS + Tools.LEG_SLOTS:
		var slot := get_node("Octopus/Slot%d" % (i + 1)) as TextureButton
		_slots.append(slot)
		slot.focus_mode = Control.FOCUS_ALL
		slot.focus_entered.connect(_refresh)
		slot.mouse_entered.connect(slot.grab_focus)
		if i < Tools.ARM_SLOTS:
			slot.pressed.connect(_pick_slot.bind(i))
		else:
			var picture := ThingIcon.new()
			picture.name = "Trinket"
			picture.position = Vector2(16, 16)
			picture.size = Vector2(48, 48)
			picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
			picture.visible = false
			slot.add_child(picture)
	for tool: StringName in Tools.INFO:
		var button := Button.new()
		button.text = "  " + Tools.INFO[tool]["name"]
		button.icon = Tools.icon(tool)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(340, 76)
		button.add_theme_font_size_override("font_size", 20)
		button.set_meta("tool", tool)
		button.focus_entered.connect(_refresh)
		button.mouse_entered.connect(button.grab_focus)
		button.pressed.connect(func() -> void: Game.equip(_picked, tool))
		$Tools.add_child(button)
		_tools.append(button)
	Game.loadout_changed.connect(_refresh)
	Game.unlocks_changed.connect(_refresh)
	Settings.reloaded.connect(_refresh)
	Game.leaving.connect(close)


func open() -> void:
	if visible or get_tree().paused or not Game.is_playing() or Game.is_travelling():
		return
	visible = true
	get_tree().paused = true
	_refresh()
	for button in _tools:
		if button.visible:
			button.grab_focus()
			break


func close() -> void:
	if visible:
		visible = false
		get_tree().paused = false


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("menu"):
		if visible:
			close()
		else:
			open()
		return
	if not visible:
		return
	if Input.is_action_just_pressed("ui_cancel"):
		close()
		return
	if Input.is_action_just_pressed("bag"):
		close()
		(Game.get_node("BagMenu") as BagMenu).open.call_deferred()
		return
	var focused := get_viewport().gui_get_focus_owner()
	for action: StringName in DIRECTIONS:
		if Input.is_action_just_pressed(action) and focused != null:
			var next := focused.find_valid_focus_neighbor(DIRECTIONS[action])
			if next != null:
				next.grab_focus()
	for i in Game.arm_count():
		if Input.is_action_just_pressed(Player.ARM_ACTIONS[i]):
			_picked = i
			if focused != null and focused.has_meta("tool"):
				Game.equip(i, focused.get_meta("tool"))
			else:
				_slots[i].grab_focus()
			_refresh()


## Movement keys are handled above; stop Godot's own menu navigation from also
## reacting to the arrow keys and stick.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	for action: StringName in DIRECTIONS:
		if event.is_action(action):
			get_viewport().set_input_as_handled()


func _pick_slot(i: int) -> void:
	_picked = i
	for button in _tools:
		if button.get_meta("tool") == Game.loadout[i]:
			button.grab_focus()
	_refresh()


func _refresh() -> void:
	if not visible:
		return
	for button in _tools:
		var tool: StringName = button.get_meta("tool")
		button.visible = tool == Tools.NONE or Game.has(tool)
	var focused := get_viewport().gui_get_focus_owner()
	var trinkets := Trinkets.found()
	for i in _slots.size():
		var slot := _slots[i]
		var usable := i < Tools.ARM_SLOTS
		slot.visible = not usable or i < Game.arm_count()
		slot.modulate = FOCUSED if slot == focused else (PICKED if i == _picked else NORMAL)
		(slot.get_node("Key") as Label).text = Settings.keys_text(Player.ARM_ACTIONS[i]) if usable else "Leg"
		if usable:
			(slot.get_node("Icon") as TextureRect).texture = Tools.icon(Game.loadout[i])
		else:
			_show_trinket(slot, i - Tools.ARM_SLOTS < trinkets.size())
	if focused != null and focused.has_meta("tool"):
		_info.text = _tool_text(focused.get_meta("tool"))
	elif focused is TextureButton and focused in _slots:
		var i := _slots.find(focused)
		_info.text = _tool_text(Game.loadout[i]) if i < Tools.ARM_SLOTS else _leg_text(i - Tools.ARM_SLOTS)
	_hint.text = "Highlight a tool and press the arm that should get it, or pick a slot and then a tool.   %s: close   %s: bag" % [Settings.keys_text("menu"), Settings.keys_text("bag")]
	_controls.text = _controls_text()
	_abilities.text = "\n[font_size=6] [/font_size]\n".join(Abilities.INFO.keys().filter(Game.has).map(func(a: StringName) -> String:
		return "[color=%s]%s[/color]\n%s" % [ABILITY_COLOR, Unlocks.title(a), Unlocks.how_to(a)]))


## (There's only one picture so far, so they all look like that.)
func _show_trinket(slot: TextureButton, there: bool) -> void:
	var picture := slot.get_node("Trinket") as ThingIcon
	(slot.get_node("Icon") as TextureRect).visible = not there
	if there and not picture.visible:
		var trinket := (load("res://world/trinket.tscn") as PackedScene).instantiate() as Trinket
		picture.show_thing(trinket)
		trinket.free()
	picture.visible = there


func _leg_text(leg: int) -> String:
	var trinkets := Trinkets.found()
	if leg >= trinkets.size():
		return "A leg. Trinkets will go here later."
	return "%s\n%s" % [Trinkets.INFO[trinkets[leg]]["name"], Trinkets.INFO[trinkets[leg]]["text"]]


func _tool_text(tool: StringName) -> String:
	return Unlocks.how_to(tool) if tool != Tools.NONE else Tools.INFO[tool]["text"]


func _controls_text() -> String:
	var keys := func(actions: Array) -> String:
		return " ".join(actions.map(func(a: StringName) -> String: return Settings.keys_text(a).get_slice("/", 0)))
	return "Move and aim  %s      Jump  %s      Arms  %s      Heal  hold %s      Pause  %s" % [
		keys.call([&"move_up", &"move_left", &"move_down", &"move_right"]), keys.call([&"jump"]),
		keys.call(Player.ARM_ACTIONS.slice(0, Game.arm_count())), keys.call([&"heal"]), keys.call([&"pause"])]
