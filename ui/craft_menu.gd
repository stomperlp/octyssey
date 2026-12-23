class_name CraftMenu
extends CanvasLayer
## What can be made at a Bench: all of it on the left, and on the right what the highlighted
## one does and what it takes. Pauses the game.
##   var what: StringName = await CraftMenu.choose(level, player)   # &"" if you just leave
## Until you have your first tool, that one glows, so you know where to start.

const LEFT := 90.0
const TOP := 120.0
const LIST_WIDTH := 400.0
const ROW := Vector2(LIST_WIDTH, 84)
const DETAIL := Rect2(560, 120, 630, 500)
const GOLD := Color(0.98, 0.85, 0.35)
const GOOD := Color(0.55, 0.9, 0.6)
const LACKING := Color(1.0, 0.5, 0.45)
const DIM := Color(0.6, 0.68, 0.76)
const BACK := Color(0.08, 0.13, 0.19)
const EDGE := Color(0.24, 0.33, 0.42)
const EDGE_FOCUSED := Color(0.96, 0.66, 0.85)

signal _done(what: StringName)

var rows: Dictionary[StringName, Button] = {}
var _player: Player
var _at := 0  # which row; the last one leaves
var _over := false
var _closing := 0  # frames left: so the key that closes it does nothing else
var _result := &""
var _t := 0.0
var _all: Array[Button] = []
var _glow := Panel.new()
var _icon := TextureRect.new()
var _title := Label.new()
var _state := Label.new()
var _text := Label.new()
var _needs := VBoxContainer.new()
var _hint := Label.new()


static func choose(level: Node, player: Player) -> StringName:
	var menu := CraftMenu.new()
	menu._player = player
	level.add_child(menu)
	level.get_tree().paused = true
	var what: StringName = await menu._done
	menu.get_tree().paused = false
	menu._over = true
	menu.queue_free()
	return what


## If something else ends it (a restart, say), the game still goes on.
func _exit_tree() -> void:
	if not _over:
		get_tree().paused = false


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	GuiScale.add(self, GuiScale.SCREEN * 0.5, 1.0)
	var back := ColorRect.new()
	back.color = Color(0.02, 0.05, 0.09, 0.96)
	back.position = -GuiScale.SCREEN
	back.size = GuiScale.SCREEN * 3.0
	add_child(back)
	_add(Label.new(), Vector2(LEFT, 54), 30, "Rock bench")
	_glow.add_theme_stylebox_override("panel", _box(Color(GOLD, 0.12), GOLD, 4))
	_glow.visible = false
	add_child(_glow)
	for what: StringName in Recipes.INFO:
		rows[what] = _add_row(what)
	_add_row(&"")
	_build_detail()
	_go_to(_first())


func _box(fill: Color, edge: Color, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_corner_radius_all(10)
	box.set_content_margin_all(12.0)
	return box


func _add(label: Label, at: Vector2, font_size: int, text := "") -> Label:
	label.position = at
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	add_child(label)
	return label


## `what`: &"" is the row that leaves.
func _add_row(what: StringName) -> Button:
	var row := Button.new()
	row.position = Vector2(LEFT, TOP + _all.size() * (ROW.y + 10.0))
	row.size = ROW if what != &"" else Vector2(LIST_WIDTH, 48)
	row.focus_mode = Control.FOCUS_NONE  # (the keys are handled below)
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_theme_font_size_override("font_size", 20)
	row.add_theme_stylebox_override("normal", _box(BACK, EDGE, 2))
	row.set_meta("what", what)
	var i := _all.size()
	row.mouse_entered.connect(_go_to.bind(i))
	row.pressed.connect(_pick.bind(i))
	add_child(row)
	_all.append(row)
	if what == &"":
		row.text = "Leave"
		return row
	row.text = "  " + Recipes.title(what)
	row.icon = Tools.icon(Recipes.INFO[what]["makes"])
	var state := Label.new()
	state.name = "State"
	state.size = ROW - Vector2(18, 0)
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	state.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	state.add_theme_font_size_override("font_size", 16)
	state.text = "Made" if Recipes.is_made(what) else "" if not Recipes.is_open(what) else "Ready" if _can_make(what) else "Missing something"
	state.modulate = DIM if Recipes.is_made(what) else GOOD if _can_make(what) else LACKING
	row.add_child(state)
	if not Recipes.is_open(what):
		row.modulate = Color(1, 1, 1, 0.55)
	return row


func _build_detail() -> void:
	var panel := Panel.new()
	panel.position = DETAIL.position
	panel.size = DETAIL.size
	panel.add_theme_stylebox_override("panel", _box(BACK, EDGE, 2))
	add_child(panel)
	_icon.position = DETAIL.position + Vector2(28, 26)
	_icon.size = Vector2(110, 110)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.pivot_offset = _icon.size * 0.5
	add_child(_icon)
	_add(_title, DETAIL.position + Vector2(164, 40), 28).modulate = GOLD
	_add(_state, DETAIL.position + Vector2(164, 84), 18).modulate = DIM
	_add(_text, DETAIL.position + Vector2(28, 156), 18)
	_text.size = Vector2(DETAIL.size.x - 56.0, 90)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_needs.position = DETAIL.position + Vector2(28, 270)
	_needs.add_theme_constant_override("separation", 10)
	add_child(_needs)
	_add(_hint, Vector2(DETAIL.position.x, DETAIL.end.y + 18.0), 18)


## A picture of it, what it's called, and how much you have of how much.
func _add_need(scene: String, title: String, amount: String, enough: bool) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	var picture := ThingIcon.new()
	picture.custom_minimum_size = Vector2(48, 48)
	var model := (load(scene) as PackedScene).instantiate() as Node2D
	picture.show_thing(model)
	model.free()
	line.add_child(picture)
	for words: String in [title, amount]:
		var label := Label.new()
		label.text = words
		label.add_theme_font_size_override("font_size", 20)
		label.custom_minimum_size.x = 330.0 if words == title else 0.0
		label.modulate = Color.WHITE if words == title else GOOD if enough else LACKING
		line.add_child(label)
	_needs.add_child(line)


## The first tool while you have none, then whatever can be made next.
func _first() -> int:
	for i in _all.size() - 1:
		if Recipes.is_open(_all[i].get_meta("what")):
			return i
	return 0


## Made nothing yet: the one to start with.
func _is_beginner() -> bool:
	return not Recipes.INFO.keys().any(Recipes.is_made)


func _has_hammer() -> bool:
	return Forge.hammer_arm(_player) >= 0


func _can_make(what: StringName) -> bool:
	return Recipes.is_open(what) and Recipes.has_all_for(what) and _has_hammer()


func _go_to(i: int) -> void:
	_at = i
	for k in _all.size():
		_all[k].add_theme_stylebox_override("normal", _box(BACK.lightened(0.08) if k == i else BACK, EDGE_FOCUSED if k == i else EDGE, 3 if k == i else 2))
		_all[k].add_theme_stylebox_override("hover", _all[k].get_theme_stylebox("normal"))
	_describe(_all[i].get_meta("what"))


func _describe(what: StringName) -> void:
	for line in _needs.get_children():
		_needs.remove_child(line)
		line.queue_free()
	var choose_key := "[%s]  " % Settings.keys_text("jump").get_slice("/", 0)
	_icon.visible = what != &""
	_title.text = Recipes.title(what) if what != &"" else ""
	_text.text = Recipes.text(what) if what != &"" else ""
	_state.text = ""
	_hint.modulate = Color.WHITE
	if what == &"":
		_hint.text = choose_key + "Leave"
		return
	_icon.texture = Tools.icon(Recipes.INFO[what]["makes"])
	_state.text = "You have this" if Recipes.is_made(what) else "Upgrade" if Recipes.is_upgrade(what) else "Tool"
	if Recipes.is_made(what):
		_hint.text = ""
		return
	var needs: Dictionary = Recipes.INFO[what]["needs"]
	for one: StringName in needs:
		_add_need(Materials.INFO[one]["picture"], Materials.INFO[one]["name"], "%d / %d" % [Game.material(one), needs[one]], Game.material(one) >= needs[one])
	_add_need("res://world/pebble.tscn", "A rock in one arm, to hit it with", "%d / 1" % int(_has_hammer()), _has_hammer())
	if _can_make(what):
		_hint.text = choose_key + ("Upgrade" if Recipes.is_upgrade(what) else "Make")
	else:
		_hint.text = "Something's missing" if Recipes.is_open(what) else "Needs the %s first" % Tools.title_at(Recipes.INFO[what]["makes"], Recipes.INFO[what]["level"] - 1)
		_hint.modulate = LACKING


func _process(delta: float) -> void:
	if _closing > 0:
		_closing -= 1
		if _closing == 0:
			_done.emit(_result)
		return
	_t += delta
	_shine()
	if _t < 0.15:
		return
	if Input.is_action_just_pressed("ui_cancel"):
		_close(&"")
	elif Input.is_action_just_pressed("move_down"):
		_go_to((_at + 1) % _all.size())
	elif Input.is_action_just_pressed("move_up"):
		_go_to(posmod(_at - 1, _all.size()))
	elif Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("ui_accept") \
			or Player.ARM_ACTIONS.any(func(arm: StringName) -> bool: return Input.is_action_just_pressed(arm)):
		_pick(_at)


func _shine() -> void:
	_glow.visible = _is_beginner()
	if not _glow.visible:
		return
	var row := _all[_first()]
	var wide := 7.0 + 4.0 * sin(_t * 3.5)
	_glow.position = row.position - Vector2(wide, wide)
	_glow.size = row.size + Vector2(wide, wide) * 2.0
	_glow.modulate.a = 0.75 + 0.25 * sin(_t * 3.5)
	_icon.scale = Vector2.ONE * (1.0 + 0.05 * sin(_t * 3.5)) if _at == _first() else Vector2.ONE


func _pick(i: int) -> void:
	var what: StringName = _all[i].get_meta("what")
	if what == &"" or _can_make(what):
		_close(what)


func _close(what: StringName) -> void:
	if _closing == 0:
		_result = what
		_closing = 3


## Menus and the like stay out of it.
func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
