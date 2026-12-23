@tool
extends RefCounted
## What the hints in the 2D view say and show. Everything is only read from the Inspector
## values of a room, so nothing of the game runs here. A new kind of thing: give it a line in
## `text_for`, and if a text isn't enough, some lines in `_draw_thing`.

const FONT_SIZE := 13
const PLAIN := Color(0.85, 0.92, 1.0)
const WAY := Color(0.35, 0.9, 0.85)  # the colour of gates
const TUNNEL := Color(1.0, 0.66, 0.88)
const SAVE := Color(1.0, 0.8, 0.4)
const SMALL_SAVE := Color(0.72, 0.5, 1.0)
const FIGHT := Color(1.0, 0.4, 0.4)
const GIFT := Color(1.0, 0.75, 0.92)
const WRONG := Color(1.0, 0.85, 0.2)
const DETAIL_ZOOM := 0.35  # zoomed out further than this, only the important texts are left

var _on: Control
var _view: Transform2D
var _room: Node
var _taken: Array[Rect2] = []  # where there's a text already


func draw(on: Control, room: Node, view: Transform2D) -> void:
	_on = on
	_room = room
	_view = view
	_taken.clear()
	_draw_room()
	for thing in things_in(room):
		if thing is Node2D and not (thing == room and room.has_node("Terrain")):
			_draw_thing(thing as Node2D)


## Everything placed in this room, without what those things are made of.
func things_in(room: Node) -> Array[Node]:
	var things: Array[Node] = [room]
	things.append_array(room.find_children("*"))
	return things


## The name of its class, "" if it has no script.
static func kind_of(thing: Node) -> StringName:
	var script := thing.get_script() as Script
	return script.get_global_name() if script != null else &""


func can_warn(thing: Node) -> bool:
	var script := thing.get_script() as Script
	return script != null and script.is_tool() and thing.has_method("_get_configuration_warnings")


# ---------------------------------------------------------------- texts

## What there is to know about it, "" if you can see it anyway.
static func text_for(thing: Node) -> String:
	match kind_of(thing):
		&"Player":
			return "you start here"
		&"Gate":
			return "to %s, %s" % [_room_name(thing.get("target_level")), thing.get("target_gate")]
		&"Hole":
			if thing.get("target_level") != "":
				return "to %s, %s" % [_room_name(thing.get("target_level")), thing.get("target_gate")]
			var alone: bool = thing.get("tunnel") in [&"", StringName(thing.name.to_lower())]  # (see Hole)
			return "" if alone else "tunnel \"%s\"" % thing.get("tunnel")
		&"SavePoint":
			return "save (only if you can squeeze)" if thing.get("small") else "save"
		&"Pickup", &"Trinket", &"Keepsake":
			return "gives %s" % thing.get("gives")
		&"Pearls":
			return "%d pearls" % thing.get("amount")
		&"Scrap":
			return "%d %s" % [thing.get("amount"), thing.get("gives")]
		&"Breakable":
			return _wall_text(thing)
		&"PebbleNest":
			return "pebbles grow here (%d)" % thing.get("ready_pebbles")
		&"Barrier":
			return _barrier_text(thing)
		&"Hoop":
			return "opens \"%s\"" % thing.get("opens") if thing.get("opens") != &"" else ""
		&"TalkSpot":
			return "talk"
		&"Npc":
			return thing.get("npc_name")
		&"LoreNote":
			return "note: %s" % (thing.get("title") as String).trim_prefix("[Placeholder] ")
		&"Bench":
			return "bench"
		&"Eel":
			return "Kresnek. Its place doesn't matter: it comes out of the holes"
	return ""


static func _room_name(level: String) -> String:
	return ResourceUID.ensure_path(level).get_file().get_basename() if level != "" else "nowhere"


static func _wall_text(wall: Node) -> String:
	var names: Array[String] = ["weak wall: pebbles", "wall: any weapon", "strong wall: boulders"]
	return ("secret " if wall.get("secret") else "") + names[wall.get("kind")] + (", sealed at first" if wall.get("sealed") else "")


static func _barrier_text(barrier: Node) -> String:
	if barrier.get("id") != &"":
		return "door \"%s\"" % barrier.get("id")
	return "door, open at first" if barrier.get("starts_open") else "door"


# ---------------------------------------------------------------- things

func _draw_thing(thing: Node2D) -> void:
	var at := thing.global_position
	var color := PLAIN
	var important := false
	match kind_of(thing):
		&"Player":
			important = _room.get("starts_in") == null
			if not important:
				return  # the room says where instead
		&"Gate":
			color = WAY
			important = true
		&"Hole":
			color = TUNNEL
			if thing.get("target_level") == "" and thing.get("tunnel") != &"":
				for other in thing.get_parent().get_children():
					if other.get_index() > thing.get_index() and kind_of(other) == &"Hole" and other.get("tunnel") == thing.get("tunnel"):
						_line(at, (other as Node2D).global_position, TUNNEL)
		&"SavePoint":
			important = true
			color = SMALL_SAVE if thing.get("small") else SAVE
			if thing.get("small"):
				_circle(at - Vector2(0, 22), 18.0, color)
		&"Pickup", &"Trinket", &"Keepsake":
			color = GIFT
			important = true
		&"Breakable":
			_outline_cover(thing.get("cover") as Polygon2D)
		&"Hoop":
			_draw_hoop_path(thing)
		&"PebbleNest":
			for i: int in thing.get("ready_pebbles"):
				_on.draw_circle(_view * (at + Vector2(i * 16.0 - 8.0, -14.0)), 7.0 * _zoom(), Color(0.62, 0.6, 0.56, 0.8))
		&"Fish":
			_line(at - Vector2(thing.get("roam_distance"), 0), at + Vector2(thing.get("roam_distance"), 0), Color(PLAIN, 0.4))
		&"Eel":
			important = true
		&"Radula":
			_draw_arms(at)
	_text(at + Vector2(0, 4), text_for(thing), color, important)
	if can_warn(thing):
		for problem: String in thing.call("_get_configuration_warnings"):
			_text(at + Vector2(0, 4), "! " + problem, WRONG, true)


## The way it drifts, and in a row of them, whose turn it is when.
func _draw_hoop_path(hoop: Node2D) -> void:
	var at := hoop.global_position
	var circle: float = hoop.get("circle")
	if circle > 0.0:
		_circle(at - Vector2(circle, 0), circle, Color(PLAIN, 0.3))
	elif hoop.get("move_by") != Vector2.ZERO:
		_line(at, at + hoop.get("move_by"), Color(PLAIN, 0.5))
	if not hoop.get("awake"):
		_text(at - Vector2(0, 8), str(hoop.get_index() + 1), SAVE, true)


## What a cover hides is only covered up in the game.
func _outline_cover(cover: Polygon2D) -> void:
	if cover == null or cover.polygon.is_empty():
		return
	var points := _view * cover.global_transform * cover.polygon
	points.append(points[0])
	_on.draw_polyline(points, Color(WRONG, 0.5), 1.5)


## Radula grows hers when the game starts (see OctoArm).
func _draw_arms(at: Vector2) -> void:
	for i in 8:
		var side := (i - 3.5) / 3.5
		var from := at + Vector2(side * 13.0, 14.0)
		var to := at + Vector2(side * 88.0, 46.0)
		var points := PackedVector2Array()
		for step in 11:
			var part := step / 10.0
			points.append(_view * (from.lerp(to, part) + Vector2(side * 16.0, -14.0) * 4.0 * part * (1.0 - part)))
		_on.draw_polyline(points, Color(0.6, 0.15, 0.27).lightened(0.09 * (i % 3)), 8.0 * _zoom(), true)


# ---------------------------------------------------------------- whole rooms

func _draw_room() -> void:
	if not _room.has_node("Terrain") or _room.get("title") == null:
		return
	var numbers := (_room.get_script() as Script).get_script_constant_map()
	var start := _room.get("starts_in") as Node2D
	if start != null:
		_text(start.global_position + Vector2(0, 30), "the game starts in here", PLAIN, true)
	match kind_of(_room):
		&"CaveExit":
			_area(_room.get("fight_area"), "step in here and the fight starts\n" + _waves(numbers["WAVES"]), FIGHT)
			var home := _room.get_node_or_null("GateToCave") as Node2D
			if home != null and _room.has_node("Swarm"):
				_text(home.global_position + Vector2(60, 50), "%d more siblings hide back here" % _room.get_node("Swarm").get("amount"), PLAIN, true)
			var way: Array[Node2D] = [_room.get_node_or_null("Climb/Foot"), _room.get_node_or_null("Climb/Top"), _room.get_node_or_null("GateToReef")]
			if null not in way:
				_line(way[0].global_position, way[1].global_position, WAY)
				_line(way[1].global_position, way[2].global_position, WAY)
				_text(way[0].global_position.lerp(way[1].global_position, 0.5), "the siblings' way out", WAY, true)
		&"CaveMouth":
			_area(_room.get("arena"), "Radula moves around in here", FIGHT)
		&"BossArena":
			var gate := _room.get_node_or_null("GateToArena") as Node2D
			if gate != null:
				_circle(gate.global_position, numbers["WAKE_DISTANCE"], FIGHT)
				_text(gate.global_position - Vector2(0, numbers["WAKE_DISTANCE"] + 20.0), "leave this circle and the fight starts", FIGHT, true)
		&"HoopRoom":
			_area(numbers["HOOP_AREA"], "made-up hoops stay in here", PLAIN)


## One line for each: "1: Snapper, Creature".
static func _waves(waves: Array) -> String:
	var lines := PackedStringArray()
	for i in waves.size():
		var foes := PackedStringArray()
		for foe: String in waves[i]:
			foes.append(foe.get_file().get_basename())
		lines.append("wave %d: %s" % [i + 1, ", ".join(foes)])
	return "\n".join(lines)


# ---------------------------------------------------------------- drawing
# Places are the room's; texts and lines are as big at every zoom.

func _zoom() -> float:
	return _view.get_scale().x


func _line(from: Vector2, to: Vector2, color: Color) -> void:
	_on.draw_dashed_line(_view * from, _view * to, Color(color, color.a * 0.7), 1.5, 6.0)


func _circle(middle: Vector2, radius: float, color: Color) -> void:
	_on.draw_arc(_view * middle, radius * _zoom(), 0.0, TAU, 48, Color(color, color.a * 0.8), 1.5)


func _area(area: Rect2, text: String, color: Color) -> void:
	_on.draw_rect(_view * area, Color(color, 0.7), false, 1.5)
	var y := area.position.y
	for line in text.split("\n"):
		_text(Vector2(area.get_center().x, y), line, color, true)


## Centered under `at`, or further down if there's a text already.
func _text(at: Vector2, text: String, color: Color, important := false) -> void:
	if text == "" or not important and _zoom() < DETAIL_ZOOM:
		return
	var font := _on.get_theme_default_font()
	var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var box := Rect2(_view * at - Vector2(size.x * 0.5, 0.0), size)
	if not Rect2(Vector2.ZERO, _on.size).intersects(box):
		return
	box.position.x = clampf(box.position.x, 4.0, maxf(4.0, _on.size.x - size.x - 4.0))
	for tries in 8:
		if not _taken.any(func(other: Rect2) -> bool: return other.intersects(box)):
			break
		box.position.y += size.y
	_taken.append(box)
	var baseline := box.position + Vector2(0, font.get_ascent(FONT_SIZE))
	_on.draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 5, Color(0, 0, 0, 0.85))
	_on.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)
