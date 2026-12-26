class_name MapPage
extends MenuPage
## The map of everywhere you've been, as it was when you last rested (see WorldMap). Every room is a little picture with one
## pixel for each tile; the lines between them are the ways from one to another. A way you
## haven't taken yet ends in a blinking dot.
## Move to look around, jump to see all of it, or drag and scroll with the mouse.

const FRAME := Rect2(60, 84, 1160, 590)
const NEAR := 7.0  # pixels for each tile
const FAR := 3.0
const CLOSEST := 14.0
const PAN_SPEED := 620.0  # pixels a second
const TITLE_SIZE := 15

const WATER := Color(0.16, 0.36, 0.47)
const WATER_HERE := Color(0.24, 0.52, 0.62)
const WALL := Color(0.55, 0.75, 0.82)
const WAY := Color(0.45, 0.58, 0.68)
const NEW_WAY := Color(1.0, 0.85, 0.4)
const YOU := Color(1.0, 0.55, 0.85)
const TITLE := Color(0.8, 0.88, 0.95)
const DARK := Color(0.02, 0.05, 0.09)
const NEIGHBORS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]

var zoom := NEAR
var center := Vector2.ZERO  ## what's in the middle, in tiles

var _pictures := {}  # room -> its picture, one tile bigger on every side
var _areas := {}  # room -> what you've seen of it, on the map
var _you := Vector2.INF
var _here := ""
var _t := 0.0


func _ready() -> void:
	position = FRAME.position
	size = FRAME.size
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func opened() -> void:
	_you = Vector2.INF
	_here = ""
	var maker := get_tree().get_first_node_in_group("map_maker") as MapMaker
	if maker != null and WorldMap.ROOMS.has(get_tree().current_scene.scene_file_path.get_file()):
		_here = get_tree().current_scene.scene_file_path.get_file()
		_you = Vector2(WorldMap.ROOMS[_here] + maker.here) + Vector2.ONE * 0.5
	_pictures.clear()
	_areas.clear()
	var rooms := WorldMap.rooms()
	for file: String in rooms:
		if WorldMap.ROOMS.has(file):
			_paint(file, rooms[file])
	zoom = NEAR
	center = _you if _you != Vector2.INF else _all().get_center()
	queue_redraw()


func hint() -> String:
	return "Move: look around   %s: %s" % [Settings.keys_text("jump"), "closer" if zoom < NEAR else "all of it"]


## A room can have 200,000 tiles, so this isn't done tile by tile: what you've seen has one bit
## for each tile, and a whole byte of it is turned into eight pixels at once.
func _paint(file: String, room: Dictionary) -> void:
	var room_size: Vector2i = room["size"]
	var seen: PackedByteArray = room["drawn"]
	var water := _colored(seen, room_size, WATER_HERE if file == _here else WATER)
	var area := water.get_used_rect()
	if not area.has_area():
		return
	var wall := _colored(seen, room_size, WALL)
	var picture := Image.create_empty(room_size.x + 2, room_size.y + 2, false, Image.FORMAT_RGBA8)
	for way in NEIGHBORS:
		picture.blend_rect(wall, area, area.position + Vector2i.ONE + way)
	picture.blend_rect(water, area, area.position + Vector2i.ONE)
	_pictures[file] = ImageTexture.create_from_image(picture)
	_areas[file] = Rect2(area.position + WorldMap.ROOMS[file], area.size)


## What you've seen of a room in this color, the rest see-through.
func _colored(seen: PackedByteArray, room_size: Vector2i, color: Color) -> Image:
	var eight: Array[PackedByteArray] = []  # for every possible byte, what its pixels look like
	for bits in 256:
		var pixels := PackedByteArray()
		pixels.resize(32)
		for i in 8:
			if (bits >> i) & 1:
				pixels.encode_u32(i * 4, color.to_abgr32())
		eight.append(pixels)
	var data := PackedByteArray()
	for bits in seen:
		data.append_array(eight[bits])
	data.resize(room_size.x * room_size.y * 4)
	return Image.create_from_data(room_size.x, room_size.y, false, Image.FORMAT_RGBA8, data)


## Everything you've seen so far, in tiles.
func _all() -> Rect2:
	var all := Rect2()
	for area: Rect2 in _areas.values():
		all = area if not all.has_area() else all.merge(area)
	return all.expand(_you) if all.has_area() and _you != Vector2.INF else all


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	center += Input.get_vector("move_left", "move_right", "move_up", "move_down") * PAN_SPEED * delta / zoom
	if Input.is_action_just_pressed("jump"):
		var out := zoom >= NEAR
		_zoom_to(minf(FAR, _fitting()) if out else NEAR)
		center = _all().get_center() if out or _you == Vector2.INF else _you
	var all := _all()
	center = center.clamp(all.position, all.end)
	queue_redraw()


## How big a tile can be with everything on the page.
func _fitting() -> float:
	var all := _all().grow(8.0)
	return minf(size.x / all.size.x, size.y / all.size.y)


func _zoom_to(to: float) -> void:
	zoom = clampf(to, minf(FAR, _fitting()), CLOSEST)
	(get_parent() as GameMenu).write_hint()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		center -= (event as InputEventMouseMotion).relative / zoom
	elif event is InputEventMouseButton and event.is_pressed():
		var button := (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_WHEEL_UP:
			_zoom_to(zoom * 1.15)
		elif button == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_to(zoom / 1.15)


# ---------------------------------------------------------------- drawing

func _on_page(tile: Vector2) -> Vector2:
	return (tile - center) * zoom + size * 0.5


func _draw() -> void:
	if _pictures.is_empty():
		draw_string(get_theme_default_font(), Vector2(0, size.y * 0.5), "Nothing on it yet. It's drawn when you rest at a save hole.", HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, TITLE)
		return
	for file: String in _pictures:
		var picture := _pictures[file] as ImageTexture
		draw_texture_rect(picture, Rect2(_on_page(Vector2(WorldMap.ROOMS[file] - Vector2i.ONE)), picture.get_size() * zoom), false)
	var rooms := WorldMap.rooms()
	for file: String in _pictures:
		for spot: Dictionary in rooms[file]["drawn_spots"].values():
			if spot["kind"] == "gate":
				_draw_way(file, spot, rooms)
	for file: String in _pictures:
		for id: String in rooms[file]["drawn_spots"]:
			var spot: Dictionary = rooms[file]["drawn_spots"][id]
			if spot["kind"] != "gate":
				var yours := Game.rest_gate == id and Game.rest_level.get_file() == file
				_draw_dot(_spot_at(file, spot), 6.0 if spot["kind"] == "save" else 4.5, SavePoint.RIM if spot["kind"] == "save" else SavePoint.RIM_SMALL, yours)
		_draw_title(file, rooms[file]["title"])
	if _you != Vector2.INF:
		var at := _on_page(_you)
		draw_arc(at, 11.0 + 3.0 * sin(_t * 4.0), 0.0, TAU, 32, Color(YOU, 0.7), 2.0, true)
		_draw_dot(at, 6.0, YOU, false)


func _spot_at(file: String, spot: Dictionary) -> Vector2:
	return _on_page(Vector2(WorldMap.ROOMS[file] + (spot["at"] as Vector2i)) + Vector2.ONE * 0.5)


func _draw_way(file: String, spot: Dictionary, rooms: Dictionary) -> void:
	var from := _spot_at(file, spot)
	var there: Dictionary = rooms.get(spot["level"], {}).get("drawn_spots", {}).get(spot["gate"], {})
	if there.is_empty() or not _pictures.has(spot["level"]):
		_draw_dot(from, 5.0, Color(NEW_WAY, 0.6 + 0.4 * sin(_t * 5.0)), false)
		return
	draw_dashed_line(from, _spot_at(spot["level"], there), WAY, 2.0, 7.0, true, true)
	draw_circle(from, 3.5, WAY, true, -1.0, true)


func _draw_dot(at: Vector2, radius: float, color: Color, ring: bool) -> void:
	draw_circle(at, radius + 2.0, DARK, true, -1.0, true)
	draw_circle(at, radius, color, true, -1.0, true)
	if ring:
		draw_arc(at, radius + 5.0, 0.0, TAU, 24, color, 2.0, true)


func _draw_title(file: String, title: String) -> void:
	var font := get_theme_default_font()
	var area: Rect2 = _areas[file]
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x
	var at := _on_page(Vector2(area.get_center().x, area.position.y - 1.0)) + Vector2(-width * 0.5, -7.0)
	draw_string_outline(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE, 6, DARK)
	draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE, TITLE if file != _here else YOU)
