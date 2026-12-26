class_name GameMenu
extends CanvasLayer
## The menu you open while playing, with a tab for each page: the map, the bag, the
## tools and the achievements. Each has its own key, which also closes it again; two more keys go back and
## forth between them, or click on a tab. Pauses the game. Lives under Game.
## A new page is a MenuPage and a line in _ready.

const DIM := Color(0.62, 0.7, 0.78)
const TAB_SIZE := Vector2(132, 40)

var map := MapPage.new()
var bag := BagPage.new()
var tools := (load("res://ui/tool_page.tscn") as PackedScene).instantiate() as ToolPage
var achievements := AchievementsPage.new()

var _pages: Array[MenuPage] = []
var _keys: Array[StringName] = []  # the action that opens each
var _titles: Array[String] = []
var _tabs: Array[Button] = []
var _at := 0
var _row := HBoxContainer.new()
var _back_key := Label.new()
var _next_key := Label.new()
var _hint := Label.new()


func _ready() -> void:
	name = "GameMenu"
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var back := ColorRect.new()
	back.color = Color(0.02, 0.05, 0.09, 0.96)
	back.position = -GuiScale.SCREEN
	back.size = GuiScale.SCREEN * 3.0
	add_child(back)
	_row.theme = SettingsMenu.THEME
	_row.position = Vector2(60, 22)
	_row.add_theme_constant_override("separation", 8)
	for key: Label in [_back_key, _next_key]:
		key.modulate = DIM
		key.custom_minimum_size.x = 26
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_row.add_child(_back_key)
	_add_page(map, "Map", &"map")
	_add_page(bag, "Bag", &"bag")
	_add_page(tools, "Tools", &"menu")
	_add_page(achievements, "Achievements", &"achievements")
	_row.add_child(_next_key)
	add_child(_row)
	_hint.position = Vector2(60, 688)
	_hint.modulate = DIM
	_hint.add_theme_font_size_override("font_size", 15)
	add_child(_hint)
	GuiScale.add(self, GuiScale.SCREEN * 0.5, 1.0)
	Game.leaving.connect(close)
	Settings.reloaded.connect(_write_keys)
	_write_keys()


func _add_page(page: MenuPage, title: String, key: StringName) -> void:
	var tab := Button.new()
	tab.toggle_mode = true
	tab.focus_mode = Control.FOCUS_NONE  # moving around stays on the page
	tab.custom_minimum_size = TAB_SIZE
	tab.pressed.connect(turn_to.bind(page))
	_row.add_child(tab)
	page.visible = false
	add_child(page)
	_pages.append(page)
	_titles.append(title)
	_keys.append(key)
	_tabs.append(tab)


func open(page: MenuPage) -> void:
	if not Game.can_pause():
		return
	visible = true
	get_tree().paused = true
	turn_to(page)


func close() -> void:
	if visible:
		visible = false
		_pages[_at].visible = false
		get_tree().paused = false


func turn_to(page: MenuPage) -> void:
	_at = _pages.find(page)
	for i in _pages.size():
		_pages[i].visible = i == _at
		_tabs[i].set_pressed_no_signal(i == _at)
	get_viewport().gui_release_focus()
	page.opened()
	_write_keys()


func page_open() -> MenuPage:
	return _pages[_at] if visible else null


func _process(_delta: float) -> void:
	for i in _pages.size():
		if Input.is_action_just_pressed(_keys[i]):
			if not visible:
				open(_pages[i])
			elif i == _at:
				close()
			else:
				turn_to(_pages[i])
			return
	if not visible:
		return
	if Input.is_action_just_pressed("ui_cancel"):
		close()
	elif Input.is_action_just_pressed("tab_left"):
		turn_to(_pages[posmod(_at - 1, _pages.size())])
	elif Input.is_action_just_pressed("tab_right"):
		turn_to(_pages[posmod(_at + 1, _pages.size())])


func _write_keys() -> void:
	_back_key.text = Settings.keys_text("tab_left")
	_next_key.text = Settings.keys_text("tab_right")
	for i in _tabs.size():
		_tabs[i].text = "%s  (%s)" % [_titles[i], Settings.keys_text(_keys[i])]
	write_hint()


func write_hint() -> void:
	_hint.text = "%s   %s: close" % [_pages[_at].hint(), Settings.keys_text(_keys[_at])]
