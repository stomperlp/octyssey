class_name AchievementsPage
extends MenuPage
## All Achievements: what you have, and how far you are with the rest. A page of the
## GameMenu.

const COLUMNS := 2
const ROW := Vector2(568, 84)
const GAP := 12
const GOLD := Color(0.98, 0.85, 0.35)
const DIM := Color(0.62, 0.7, 0.78)
const BAR := Color(0.24, 0.33, 0.42)

var rows: Array[Button] = []
var _scroll := ScrollContainer.new()
var _grid := GridContainer.new()


func _ready() -> void:
	size = GuiScale.SCREEN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = SettingsMenu.THEME
	_scroll.position = Vector2(60, 90)
	_scroll.size = Vector2(COLUMNS * ROW.x + GAP + 16.0, 580)
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	_scroll.add_child(_grid)


func opened() -> void:
	for row in rows:
		_grid.remove_child(row)
		row.queue_free()
	rows.clear()
	for what in Achievements.listed():
		rows.append(_new_row(what))
		_grid.add_child(rows[-1])
	rows[0].grab_focus()


func hint() -> String:
	return "%d of %d. A new game keeps them." % [Achievements.count(), Achievements.INFO.size()]


func _new_row(what: StringName) -> Button:
	var row := Button.new()
	row.custom_minimum_size = ROW
	row.mouse_entered.connect(row.grab_focus)
	var yours := Achievements.has(what)
	var secret := Achievements.is_secret(what)
	_write(row, "Hidden" if secret else str(Achievements.INFO[what]["name"]), 12.0, 20, GOLD if yours else Color.WHITE)
	_write(row, "You'll know when you get it." if secret else str(Achievements.INFO[what]["text"]), 44.0, 16, DIM)
	var far := Achievements.progress(what)
	if yours:
		_write(row, "Yours", 12.0, 16, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	elif far.y > 1 and not secret:
		_write(row, "%d of %d" % [mini(far.x, far.y), far.y], 12.0, 16, DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		_add_bar(row, 1.0, BAR)
		_add_bar(row, minf(far.x / float(far.y), 1.0), GOLD)
	return row


func _write(row: Button, text: String, y: float, font_size: int, color: Color, side := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var label := Label.new()
	label.text = text
	label.position = Vector2(18, y)
	label.size.x = ROW.x - 36.0
	label.horizontal_alignment = side
	label.modulate = color
	label.add_theme_font_size_override("font_size", font_size)
	row.add_child(label)


func _add_bar(row: Button, share: float, color: Color) -> void:
	var bar := ColorRect.new()
	bar.color = color
	bar.position = Vector2(18, ROW.y - 12.0)
	bar.size = Vector2((ROW.x - 36.0) * share, 4)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
