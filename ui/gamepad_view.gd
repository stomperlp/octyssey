class_name GamepadView
extends Control
## A drawing of a gamepad that shows what every button does, for the settings. The
## buttons of the action you're on are lit, and so is whatever you press on the real one.
## If there isn't enough room for the labels, it's just the gamepad.

signal clicked(input_name: String)  ## a button on the drawing, by its settings.cfg name

## Everything's in these units, from the middle of the top edge, and scaled to fit.
const FULL := Vector2(680, 330)
const BARE_WIDTH := 390.0  # without labels
const LABEL_FROM := 196.0  # labels start this far from the middle
const LABEL_WIDTH := 142.0
const FONT_SIZE := 15

const BODY := Color(0.13, 0.17, 0.24)
const EDGE := Color(0.35, 0.45, 0.55)
const PART := Color(0.24, 0.3, 0.39)
const LEAD := Color(0.4, 0.5, 0.6, 0.7)
const TEXT := Color(0.88, 0.92, 0.97)
const UNUSED := Color(0.45, 0.52, 0.6)
const CHOSEN := Color(0.96, 0.66, 0.85)
const PRESSED := Color(1.0, 0.85, 0.4)
const DARK := Color(0.05, 0.07, 0.1)

const OUTLINE: Array[Vector2] = [
	Vector2(0, 94), Vector2(60, 91), Vector2(108, 89), Vector2(148, 106), Vector2(170, 162), Vector2(183, 232),
	Vector2(176, 288), Vector2(150, 303), Vector2(122, 282), Vector2(94, 240), Vector2(58, 225), Vector2(0, 224)]
const LEFT_STICK := Vector2(-92, 140)
const RIGHT_STICK := Vector2(48, 190)
const DPAD := Vector2(-48, 190)
const STICK_RADIUS := 23.0
const STICK_TRAVEL := 8.0
const ARM := 14.0  # how wide the arms of the d-pad are

## Buttons: where they are and how big (a circle if it's one number).
const PARTS := {
	"LT": [Vector2(-114, 50), Vector2(46, 30)], "RT": [Vector2(114, 50), Vector2(46, 30)],
	"LB": [Vector2(-112, 79), Vector2(74, 17)], "RB": [Vector2(112, 79), Vector2(74, 17)],
	"Back": [Vector2(-27, 130), 7.5], "Start": [Vector2(27, 130), 7.5],
	"Y": [Vector2(92, 115), 12.5], "X": [Vector2(67, 140), 12.5], "B": [Vector2(117, 140), 12.5], "A": [Vector2(92, 165), 12.5],
	"DPadUp": [DPAD + Vector2(0, -15), Vector2(ARM, 18)], "DPadDown": [DPAD + Vector2(0, 15), Vector2(ARM, 18)],
	"DPadLeft": [DPAD + Vector2(-15, 0), Vector2(18, ARM)], "DPadRight": [DPAD + Vector2(15, 0), Vector2(18, ARM)],
	"LStick": [LEFT_STICK, 11.0], "RStick": [RIGHT_STICK, 11.0],
	"LeftStickUp": [LEFT_STICK + Vector2(0, -17), 7.0], "LeftStickDown": [LEFT_STICK + Vector2(0, 17), 7.0],
	"LeftStickLeft": [LEFT_STICK + Vector2(-17, 0), 7.0], "LeftStickRight": [LEFT_STICK + Vector2(17, 0), 7.0],
	"RightStickUp": [RIGHT_STICK + Vector2(0, -17), 7.0], "RightStickDown": [RIGHT_STICK + Vector2(0, 17), 7.0],
	"RightStickLeft": [RIGHT_STICK + Vector2(-17, 0), 7.0], "RightStickRight": [RIGHT_STICK + Vector2(17, 0), 7.0],
}

## Labels: the inputs each one is about, how high it is, and the line from there.
## The ones on the right half go to the right.
const LABELS := [
	[["LT"], 46.0, [Vector2(-139, 46)]],
	[["LB"], 76.0, [Vector2(-151, 79)]],
	[["LeftStick"], 136.0, [Vector2(-117, 138)]],
	[["LStick"], 158.0, [Vector2(-100, 150), Vector2(-122, 158)]],
	[["DPad"], 190.0, [Vector2(-74, 190)]],
	[["RT"], 46.0, [Vector2(139, 46)]],
	[["RB"], 73.0, [Vector2(151, 77)]],
	[["X"], 97.0, [Vector2(67, 126), Vector2(67, 97)]],
	[["Y"], 119.0, [Vector2(106, 117)]],
	[["B"], 141.0, [Vector2(131, 140)]],
	[["A"], 163.0, [Vector2(106, 165)]],
	[["RightStick"], 191.0, [Vector2(73, 190)]],
	[["RStick"], 213.0, [Vector2(54, 202), Vector2(72, 213)]],
]
const DIRECTIONS := ["Left", "Right", "Up", "Down"]

var names := {}  # action -> what to call it

var _uses := {}  # input name -> the actions it does
var _chosen: Array = []
var _down := {}  # input name -> how far it's pressed, from 0 to 1
var _scale := 1.0
var _hovered := ""


func _ready() -> void:
	custom_minimum_size = Vector2(200, 150)
	mouse_exited.connect(func() -> void: _hovered = "")
	Settings.reloaded.connect(_look_up)
	_look_up()


func _look_up() -> void:
	_uses.clear()
	for action in Settings.GAMEPLAY_ACTIONS:
		for input_name in Settings.inputs("gamepad", action):
			_uses.get_or_add(input_name, []).append(action)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	var binding: Dictionary = focused.get_meta("binding", {}) if focused != null else {}
	_chosen = Array(Settings.inputs("gamepad", binding["action"])) if binding.get("section") == "gamepad" else []
	_down.clear()
	var pads := Input.get_connected_joypads()
	for pad: int in pads if not pads.is_empty() else [0]:
		for input_name: String in Settings.JOY_BUTTONS:
			if Input.is_joy_button_pressed(pad, Settings.JOY_BUTTONS[input_name]):
				_down[input_name] = 1.0
		for input_name: String in Settings.JOY_AXES:
			var amount: float = Input.get_joy_axis(pad, Settings.JOY_AXES[input_name][0]) * Settings.JOY_AXES[input_name][1]
			if amount > 0.15:
				_down[input_name] = maxf(amount, _down.get(input_name, 0.0))
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_hovered = part_at((event as InputEventMouse).position)
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if _uses.has(_hovered) else CURSOR_ARROW
	if event is InputEventMouseButton and event.is_pressed() and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and _hovered != "":
		clicked.emit(_hovered)


## Which button of the drawing is here? "" for none.
func part_at(at: Vector2) -> String:
	_fit()
	var there := (at - _origin()) / _scale
	var best := ""
	var nearest := INF
	for input_name: String in PARTS:
		var part: Array = PARTS[input_name]
		var half: Vector2 = part[1] * 0.5 if part[1] is Vector2 else Vector2.ONE * part[1]
		var away: float = there.distance_to(part[0])
		if Rect2(part[0] - half, half * 2.0).grow(2.0).has_point(there) and away < nearest:
			nearest = away
			best = input_name
	return best


func has_labels() -> bool:
	return size.x >= FULL.x * 0.85


## What a label says: the actions of its button, or of a whole stick.
func label_text(what: String) -> String:
	if what not in ["LeftStick", "RightStick", "DPad"]:
		return ", ".join(_uses.get(what, []).map(func(a: StringName) -> String: return names.get(a, a)))
	if DIRECTIONS.all(func(d: String) -> bool: return StringName("move_" + d.to_lower()) in _uses.get(what + d, [])):
		return "Move"
	var all: Array[String] = []
	for direction: String in DIRECTIONS:
		if _uses.has(what + direction):
			all.append(label_text(what + direction))
	return ", ".join(all)


# ---------------------------------------------------------------- drawing

func _fit() -> void:
	_scale = minf(size.x / (FULL.x if has_labels() else BARE_WIDTH), size.y / FULL.y)


func _origin() -> Vector2:
	return Vector2(size.x * 0.5, (size.y - FULL.y * _scale) * 0.5)


func _draw() -> void:
	_fit()
	draw_set_transform(_origin(), 0.0, Vector2.ONE * _scale)
	for behind: String in ["LT", "RT", "LB", "RB"]:
		_draw_part(behind)
	var outline := _smooth_outline()
	draw_colored_polygon(outline, BODY)
	outline.append(outline[0])
	draw_polyline(outline, EDGE, 2.5, true)
	draw_circle(Vector2(0, 110), 9.0, PART)
	_draw_stick(LEFT_STICK, "LeftStick", "LStick")
	_draw_stick(RIGHT_STICK, "RightStick", "RStick")
	draw_circle(DPAD, 30.0, DARK)
	draw_rect(Rect2(DPAD - Vector2.ONE * ARM * 0.5, Vector2.ONE * ARM), PART)
	for part: String in ["DPadUp", "DPadDown", "DPadLeft", "DPadRight", "Back", "Start", "A", "B", "X", "Y"]:
		_draw_part(part)
	if has_labels():
		for label: Array in LABELS:
			_draw_label(label)
		_draw_top_label("Back", -1.0)
		_draw_top_label("Start", 1.0)
	var pads := Input.get_connected_joypads()
	_write(Input.get_joy_name(pads[0]) if not pads.is_empty() else "No gamepad connected", Vector2(-190, 324), 380.0, HORIZONTAL_ALIGNMENT_CENTER, UNUSED)


func _draw_part(input_name: String) -> void:
	var part: Array = PARTS[input_name]
	var at: Vector2 = part[0]
	var color := _color_of(input_name, PART)
	if part[1] is Vector2:
		var box := StyleBoxFlat.new()
		box.bg_color = color
		box.border_color = EDGE
		box.set_border_width_all(0 if input_name.begins_with("DPad") else 2)
		box.set_corner_radius_all(3 if input_name.begins_with("DPad") else 7)
		draw_style_box(box, Rect2(at - part[1] * 0.5, part[1]))
	else:
		draw_circle(at, part[1], color)
		draw_circle(at, part[1], EDGE, false, 1.5, true)
	if input_name.length() <= 2:
		_write(input_name, at + Vector2(-20, 5), 40.0, HORIZONTAL_ALIGNMENT_CENTER, DARK if color != PART else TEXT, 13)


## The cap moves the way you push it, and shows an arrow for each direction that's lit.
func _draw_stick(at: Vector2, stick: String, click: String) -> void:
	draw_circle(at, STICK_RADIUS + 4.0, DARK)
	var push := Vector2(_down.get(stick + "Right", 0.0) - _down.get(stick + "Left", 0.0), _down.get(stick + "Down", 0.0) - _down.get(stick + "Up", 0.0))
	var cap := at + push.limit_length(1.0) * STICK_TRAVEL
	draw_circle(cap, STICK_RADIUS - 2.0, PART)
	draw_circle(cap, STICK_RADIUS - 2.0, EDGE, false, 1.5, true)
	draw_circle(cap, 10.0, _color_of(click, PART.darkened(0.25)))
	for direction: String in DIRECTIONS:
		var out := (PARTS[stick + direction][0] as Vector2 - at).normalized()
		var tip := cap + out * 19.0
		var side := out.orthogonal() * 4.5
		draw_colored_polygon(PackedVector2Array([tip, tip - out * 6.0 + side, tip - out * 6.0 - side]), _color_of(stick + direction, EDGE))


func _color_of(input_name: String, usual: Color) -> Color:
	if _down.has(input_name):
		return PRESSED
	if input_name in _chosen:
		return CHOSEN
	return usual.lightened(0.2) if input_name == _hovered else usual


func _draw_label(label: Array) -> void:
	var what: String = label[0][0]
	var text := label_text(what)
	if text == "" and what in ["LStick", "RStick", "RightStick"]:
		return  # nobody misses these
	var line: Array = label[2]
	var side := signf((line[0] as Vector2).x)
	var lit := PARTS.keys().any(func(n: String) -> bool: return (n == what or n.trim_prefix(what) in DIRECTIONS) and (_chosen.has(n) or _down.has(n)))
	var points := PackedVector2Array(line)
	points.append(Vector2(side * (LABEL_FROM - 6.0), label[1]))
	draw_polyline(points, CHOSEN if lit else LEAD, 1.5, true)
	var left := LABEL_FROM if side > 0.0 else -LABEL_FROM - LABEL_WIDTH
	_write(text if text != "" else "–", Vector2(left, label[1] + 5.0), LABEL_WIDTH,
		HORIZONTAL_ALIGNMENT_LEFT if side > 0.0 else HORIZONTAL_ALIGNMENT_RIGHT, CHOSEN if lit else (TEXT if text != "" else UNUSED))


## The two in the middle have theirs above.
func _draw_top_label(input_name: String, side: float) -> void:
	var text := label_text(input_name)
	var lit := _chosen.has(input_name) or _down.has(input_name)
	draw_line(Vector2(side * 27.0, 121), Vector2(side * 27.0, 30), CHOSEN if lit else LEAD, 1.5, true)
	_write(text if text != "" else "–", Vector2(4.0 if side > 0.0 else -104.0, 23), 100.0,
		HORIZONTAL_ALIGNMENT_LEFT if side > 0.0 else HORIZONTAL_ALIGNMENT_RIGHT, CHOSEN if lit else (TEXT if text != "" else UNUSED))


func _write(text: String, at: Vector2, width: float, side: HorizontalAlignment, color: Color, font_size := FONT_SIZE) -> void:
	draw_string(get_theme_default_font(), at, text, side, width, font_size, color)


func _smooth_outline() -> PackedVector2Array:
	var corners := OUTLINE.duplicate()
	for i in range(OUTLINE.size() - 2, 0, -1):
		corners.append(OUTLINE[i] * Vector2(-1, 1))
	var out := PackedVector2Array()
	for i in corners.size():
		for step in 6:
			out.append(corners[i].cubic_interpolate(corners[(i + 1) % corners.size()], corners[i - 1], corners[(i + 2) % corners.size()], step / 6.0))
	return out
