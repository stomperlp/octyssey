class_name BagMenu
extends CanvasLayer
## The bag: everything you own that isn't a tool (see Belongings), each in its own slot,
## with a few words about the one that's highlighted. Pauses the game. Lives under Game.

const COLUMNS := 6
const SLOT := 112.0
const LEAST_SLOTS := 18  # empty ones are shown too
const DIM := Color(0.62, 0.7, 0.78)
const BACK := Color(0.08, 0.13, 0.19)
const EDGE := Color(0.24, 0.33, 0.42)
const EDGE_FOCUSED := Color(0.96, 0.66, 0.85)

var slots: Array[Button] = []
var _grid := GridContainer.new()
var _title := Label.new()
var _text := Label.new()
var _hint := Label.new()


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var back := ColorRect.new()
	back.color = Color(0.02, 0.05, 0.09, 0.96)
	back.position = -GuiScale.SCREEN
	back.size = GuiScale.SCREEN * 3.0
	add_child(back)
	_add_label(Label.new(), Vector2(60, 24), 28).text = "Bag"
	_grid.columns = COLUMNS
	_grid.position = Vector2(640.0 - (COLUMNS * SLOT + (COLUMNS - 1) * 12.0) * 0.5, 110)
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	add_child(_grid)
	_add_label(_title, Vector2(280, 500), 24).modulate = Color(0.98, 0.85, 0.35)
	_add_label(_text, Vector2(280, 538), 18)
	_text.size = Vector2(720, 90)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_label(_hint, Vector2(60, 674), 15).modulate = DIM
	GuiScale.add(self, GuiScale.SCREEN * 0.5)
	Game.leaving.connect(close)


func _add_label(label: Label, at: Vector2, font_size: int) -> Label:
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	add_child(label)
	return label


func open() -> void:
	if visible or get_tree().paused or not Game.is_playing() or Game.is_travelling():
		return
	visible = true
	get_tree().paused = true
	_fill()
	_hint.text = "%s: close      %s: tools" % [Settings.keys_text("bag"), Settings.keys_text("menu")]


func close() -> void:
	if visible:
		visible = false
		get_tree().paused = false


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("bag"):
		if visible:
			close()
		else:
			open()
	elif not visible:
		return
	elif Input.is_action_just_pressed("ui_cancel"):
		close()
	elif Input.is_action_just_pressed("menu"):
		close()
		(Game.get_node("ToolMenu") as ToolMenu).open.call_deferred()


func _fill() -> void:
	for slot in slots:
		_grid.remove_child(slot)
		slot.queue_free()
	slots.clear()
	var things := Belongings.all()
	for i in maxi(LEAST_SLOTS, ceili(things.size() / float(COLUMNS)) * COLUMNS):
		slots.append(_new_slot(things[i] if i < things.size() else {}))
		_grid.add_child(slots[i])
	_describe({})
	slots[0].grab_focus()


func _new_slot(thing: Dictionary) -> Button:
	var slot := Button.new()
	slot.custom_minimum_size = Vector2.ONE * SLOT
	for look: String in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = BACK
		box.draw_center = look != "focus"
		box.border_color = EDGE_FOCUSED if look == "focus" else EDGE
		box.set_border_width_all(3 if look == "focus" else 2)
		box.set_corner_radius_all(10)
		slot.add_theme_stylebox_override(look, box)
	slot.focus_entered.connect(_describe.bind(thing))
	slot.mouse_entered.connect(slot.grab_focus)
	if thing.is_empty():
		return slot
	if thing["picture"] != "":
		var picture := ThingIcon.new()
		picture.position = Vector2(20, 20)
		picture.size = Vector2.ONE * (SLOT - 40.0)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var model := (load(thing["picture"]) as PackedScene).instantiate() as Node2D
		picture.show_thing(model)
		model.free()
		slot.add_child(picture)
	if thing["amount"] > 0:
		var amount := Label.new()
		amount.text = str(thing["amount"])
		amount.size = Vector2(SLOT - 12.0, SLOT - 6.0)
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		amount.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		amount.add_theme_font_size_override("font_size", 20)
		slot.add_child(amount)
	return slot


func _describe(thing: Dictionary) -> void:
	_title.text = thing.get("name", "")
	_text.text = thing.get("text", "" if not Belongings.all().is_empty() else "Nothing in here yet.")
