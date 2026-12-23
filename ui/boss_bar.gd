class_name BossBar
extends CanvasLayer
## The name and health of a boss (Eel, Radula) along the bottom of the screen. Shows up when the
## fight starts. The notch is where it gets angry.

const WIDTH := 520.0
const COLOR := Color(0.55, 0.8, 0.45)
const ANGRY_COLOR := Color(0.95, 0.4, 0.3)
const LAG_COLOR := Color(0.95, 0.95, 0.9)

var _boss: Node2D  # has health_changed, enraged, enrage_at and is_fighting()
var _name := Label.new()
var _root := Control.new()
var _fill := ColorRect.new()
var _lag := ColorRect.new()  # what the last hits took off, catching up


func bind(boss: Node2D, title: String) -> void:
	_boss = boss
	GuiScale.add(self, Vector2(640, 720))
	_root.position = Vector2(640.0 - WIDTH * 0.5, 676.0)
	_root.modulate.a = 0.0
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var name_label := _name
	name_label.text = title
	name_label.position = Vector2(0, -28)
	name_label.size = Vector2(WIDTH, 24)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 18)
	name_label.add_theme_constant_override("outline_size", 5)
	name_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_root.add_child(name_label)
	var back := ColorRect.new()
	_add_bar(back, Color(0.03, 0.02, 0.05, 0.85), Vector2(-3, -3), Vector2(WIDTH + 6.0, 16.0))
	_add_bar(_lag, LAG_COLOR, Vector2.ZERO, Vector2(WIDTH, 10))
	_add_bar(_fill, COLOR, Vector2.ZERO, Vector2(WIDTH, 10))
	_add_bar(ColorRect.new(), Color(0.03, 0.02, 0.05), Vector2(WIDTH * float(boss.get("enrage_at")) - 1.0, 0), Vector2(2, 10))
	boss.connect("health_changed", func(now: int, most: int) -> void: _fill.size.x = WIDTH * maxi(now, 0) / most)
	boss.connect("enraged", func() -> void: _fill.color = ANGRY_COLOR)


## Another fight with the same one.
func start_over(title: String) -> void:
	_name.text = title
	_fill.color = COLOR


func _add_bar(rect: ColorRect, color: Color, at: Vector2, size: Vector2) -> void:
	rect.color = color
	rect.position = at
	rect.size = size
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rect)


func _process(delta: float) -> void:
	_root.modulate.a = move_toward(_root.modulate.a, 1.0 if _boss.call("is_fighting") else 0.0, delta * 2.0)
	_lag.size.x = move_toward(_lag.size.x, _fill.size.x, delta * 90.0)
