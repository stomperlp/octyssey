@tool
extends EditorPlugin
## Three things at the top of the 2D view, for building rooms:
##   Rooms   opens one, and shows it from where you start instead of its empty corner
##   Hints   writes down what you'd only find out by playing (see hints.gd)
##   Dark    how dark it is in the game, with everything that glows
## Nothing of this is saved in a room, and the game itself never loads it. To turn it off:
## Project > Project Settings > Plugins.

const LEVELS := "res://levels/"
const FIRST_ROOM := "res://levels/mothers_cave.tscn"
const BIGGEST := 1.0  # zoom, for small rooms
const SMALLEST := 0.5  # bigger rooms than this are shown around the Player
const REFRESH_TIME := 0.3

var _bar: HBoxContainer
var _rooms: MenuButton
var _hints_on: CheckButton
var _dark_on: CheckButton
var _night: Node2D  # what makes it dark
var _hints: RefCounted = preload("hints.gd").new()
var _refresh_t := 0.0  # something changed; look again when this runs out


func _enter_tree() -> void:
	if DisplayServer.get_name() == "headless":
		return  # (tests/run.sh, importing)
	_bar = HBoxContainer.new()
	_rooms = MenuButton.new()
	_rooms.text = "Rooms"
	_rooms.tooltip_text = "Open a room"
	_rooms.about_to_popup.connect(_list_rooms)
	_rooms.get_popup().index_pressed.connect(func(i: int) -> void: _open(_rooms.get_popup().get_item_tooltip(i)))
	_hints_on = CheckButton.new()
	_hints_on.text = "Hints"
	_hints_on.tooltip_text = "Where things lead, what's inside them, where fights start"
	_hints_on.button_pressed = true
	_hints_on.toggled.connect(func(_on: bool) -> void: update_overlays())
	_dark_on = CheckButton.new()
	_dark_on.text = "Dark"
	_dark_on.tooltip_text = "Show dark rooms as dark as they are in the game"
	_dark_on.toggled.connect(func(_on: bool) -> void: _make_night())
	for part: Control in [_rooms, _hints_on, _dark_on]:
		_bar.add_child(part)
	add_control_to_container(CONTAINER_CANVAS_EDITOR_MENU, _bar)
	set_force_draw_over_forwarding_enabled()
	scene_changed.connect(_on_scene_changed)
	EditorInterface.get_inspector().property_edited.connect(func(_what: String) -> void: _refresh_t = REFRESH_TIME)
	get_undo_redo().history_changed.connect(func() -> void: _refresh_t = REFRESH_TIME)
	_start.call_deferred()


## Right before Godot saves: what's in a Nearby is only made when you get close to it.
func _apply_changes() -> void:
	var room := EditorInterface.get_edited_scene_root()
	if room != null:
		for group: Node in room.find_children("*", "Nearby", true, false):
			group.call("mark")


func _exit_tree() -> void:
	if _bar != null:
		remove_control_from_container(CONTAINER_CANVAS_EDITOR_MENU, _bar)
		_bar.queue_free()
	if is_instance_valid(_night):
		_night.queue_free()


func _process(delta: float) -> void:
	if _refresh_t <= 0.0:
		return
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_look_again()


# ---------------------------------------------------------------- opening rooms

## The editor starts in the empty 3D view, and with nothing open there'd be nothing to see.
func _start() -> void:
	while EditorInterface.get_resource_filesystem().is_scanning():
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout  # (it's still opening what was open last time)
	if EditorInterface.get_open_scenes().is_empty():
		_open(FIRST_ROOM)
	elif _screen("Node3DEditor") != null and _screen("Node3DEditor").is_visible_in_tree():
		EditorInterface.set_main_screen_editor("2D")


## The editor's own 2D or 3D view. (Godot has no official way to get at them, so this may be null.)
func _screen(type: String) -> Control:
	var found := EditorInterface.get_base_control().find_children("*", type, true, false)
	return found[0] as Control if not found.is_empty() else null


func _list_rooms() -> void:
	var list := _rooms.get_popup()
	list.clear()
	for file in DirAccess.get_files_at(LEVELS):
		if file.get_extension() == "tscn":
			list.add_item(file.get_basename().capitalize())
			list.set_item_tooltip(-1, LEVELS + file)


func _open(path: String) -> void:
	EditorInterface.open_scene_from_path(path)
	EditorInterface.set_main_screen_editor("2D")


func _on_scene_changed(root: Node) -> void:
	_look_again()
	if root == null or not root.has_node("Terrain"):
		return
	for i in 3:  # (the view is put where it belongs a moment after this)
		await get_tree().process_frame
	if root == EditorInterface.get_edited_scene_root() and _is_untouched():
		_show_room(root)


## Is the view where Godot puts it when you've never looked at a scene before?
func _is_untouched() -> bool:
	var view := EditorInterface.get_editor_viewport_2d().global_canvas_transform
	return view.get_scale().is_equal_approx(Vector2.ONE * EditorInterface.get_editor_scale()) and Rect2(1, 1, 300, 300).has_point(view.origin / EditorInterface.get_editor_scale())


## All of it if it fits, or else around where you start.
func _show_room(room: Node) -> void:
	var canvas := _screen("CanvasItemEditor")
	if canvas == null or not canvas.has_method("center_at"):
		return
	var bounds: Rect2 = room.get_node("Terrain").call("get_bounds")
	var space := Vector2(EditorInterface.get_editor_viewport_2d().size) * 0.95 / bounds.size
	var fits := minf(space.x, space.y)
	var zooms := canvas.find_children("*", "EditorZoomWidget", true, false)
	if not zooms.is_empty():
		var zoom := clampf(fits, SMALLEST, BIGGEST) * EditorInterface.get_editor_scale()
		zooms[0].call("set_zoom", zoom)
		zooms[0].emit_signal("zoom_changed", zoom)
	for i in 2:  # (it has to have zoomed first)
		await get_tree().process_frame
	var player := room.get_node_or_null("Player") as Node2D
	canvas.call("center_at", bounds.get_center() if fits >= SMALLEST or player == null else player.global_position)


# ---------------------------------------------------------------- hints

func _forward_canvas_force_draw_over_viewport(overlay: Control) -> void:
	var room := EditorInterface.get_edited_scene_root()
	if room != null and _hints_on.button_pressed:
		_hints.call("draw", overlay, room, EditorInterface.get_editor_viewport_2d().global_canvas_transform)


## Something was changed: new hints, and new yellow triangles.
func _look_again() -> void:
	_make_night()
	update_overlays()
	var room := EditorInterface.get_edited_scene_root()
	if room != null:
		for node: Node in _hints.call("things_in", room):
			if _hints.call("can_warn", node):
				node.update_configuration_warnings()


# ---------------------------------------------------------------- darkness

## Hung up next to the room and not in it, so it can't be saved.
func _make_night() -> void:
	if is_instance_valid(_night):
		_night.free()
	var room := EditorInterface.get_edited_scene_root()
	if room == null or not _dark_on.button_pressed or not room.get("darkness"):
		return
	_night = Node2D.new()
	var tint := CanvasModulate.new()
	var numbers := (load("res://levels/level.gd") as Script).get_script_constant_map()
	tint.color = Color.WHITE.lerp(numbers["DARK"], room.get("darkness"))
	_night.add_child(tint)
	var back := ColorRect.new()  # (the empty background would stay bright)
	var bounds: Rect2 = room.get_node("Terrain").call("get_bounds")
	back.position = bounds.position
	back.size = bounds.size
	back.color = RenderingServer.get_default_clear_color()
	back.z_index = -10
	_night.add_child(back)
	for thing: Node in _hints.call("things_in", room):
		var reach: Variant = thing.get("reach") if thing.get("reach") != null else thing.get("light_reach")
		if thing.name == "Player":
			reach = numbers["LIGHT_REACH"]
		if reach != null and thing is Node2D:
			var tint_of: Variant = thing.get("color")
			var light: PointLight2D = load("res://world/glow.gd").call("light", reach, tint_of if tint_of != null else Color.WHITE, 0.9)
			light.position = (thing as Node2D).global_position
			_night.add_child(light)
	EditorInterface.get_editor_viewport_2d().add_child(_night)
