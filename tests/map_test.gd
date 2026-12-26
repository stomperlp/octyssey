extends TestCase
## Checks the map (what's on it and what isn't yet) and the menu with its three tabs. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/map_test.tscn

const LEVELS := "res://levels/"
const CAVE := "mothers_cave.tscn"

var _menu: GameMenu


func _ready() -> void:
	get_tree().current_scene = null
	_places()
	Game.new_game()
	await frames(60)
	_menu = Game.get_node("GameMenu") as GameMenu
	await _drawn_as_you_go()
	await _around_corners()
	await _hidden()
	await _not_through_walls()
	await _ways()
	await _saved()
	await _tabs()
	await _looking_around()
	finish()


## Every room has a place on the map, and none lies on top of another.
func _places() -> void:
	var missing: Array[String] = []
	var crossing: Array[String] = []
	var areas := {}
	for file in DirAccess.get_files_at(LEVELS):
		if not file.ends_with(".tscn"):
			continue
		if not WorldMap.ROOMS.has(file):
			missing.append(file)
			continue
		var area := Rect2i(WorldMap.ROOMS[file], _size_of(file))
		for other: String in areas:
			if area.intersects(areas[other]):
				crossing.append("%s and %s" % [file, other])
		areas[file] = area
	check("rooms have a size", areas.values().all(func(area: Rect2i) -> bool: return area.has_area()))
	check("every room is in WorldMap.ROOMS (missing: %s)" % [missing], missing.is_empty())
	check("no two are on top of each other (%s)" % [crossing], crossing.is_empty())


## Of a room, without going there.
func _size_of(file: String) -> Vector2i:
	var room := (load(LEVELS + file) as PackedScene).get_state()
	var tiles := TileMapLayer.new()
	for node in room.get_node_count():
		if room.get_node_name(node) == &"Terrain":
			for i in room.get_node_property_count(node):
				if room.get_node_property_name(node, i) in [&"tile_set", &"tile_map_data"]:
					tiles.set(room.get_node_property_name(node, i), room.get_node_property_value(node, i))
	var size := tiles.get_used_rect().size
	tiles.free()
	return size


func _drawn_as_you_go() -> void:
	print("  -- what you've seen --")
	check("a new game knows one room", WorldMap.rooms().keys() == [CAVE])
	var room: Dictionary = WorldMap.rooms()[CAVE]
	var at_first := _count(room)
	check("...and only the part around you (%d tiles)" % at_first, at_first > 20 and at_first < 900)
	check("where you are is on it", WorldMap.has_seen(room, _maker().here))
	check("the far end isn't", not WorldMap.has_seen(room, Vector2i(121, 11)))
	await _put(Vector2i(121, 11))
	check("go there, and it is", WorldMap.has_seen(room, Vector2i(121, 11)) and _count(room) > at_first)
	check("...with the way out", room["spots"].has("GateToExit") and room["spots"]["GateToExit"]["level"] == "cave_exit.tscn")
	var rock := 0
	for y in int(room["size"].y):
		for x in int(room["size"].x):
			rock += int(WorldMap.has_seen(room, Vector2i(x, y)) and _level().terrain.kind_at(Vector2(x + 0.5, y + 0.5) * 32.0) in ["solid", "slick"])
	check("rock isn't drawn as water", rock == 0)


## In a room with corners, you only see what you have a view of.
func _around_corners() -> void:
	print("  -- around corners --")
	await _enter("reef.tscn", "GateToHoops")
	var maker := _maker()
	var terrain := _level().terrain
	var size: Vector2i = _room()["size"]
	var near := 0
	var unseen := 0
	for x in range(-MapMaker.REACH.x, MapMaker.REACH.x + 1):
		for y in range(-MapMaker.REACH.y, MapMaker.REACH.y + 1):
			var tile := maker.here + Vector2i(x, y)
			if Rect2i(Vector2i.ZERO, size).has_point(tile) and not terrain.is_rock(tile + maker._origin):
				near += 1
				unseen += int(not WorldMap.has_seen(_room(), tile))
	check("some of the water on the screen is out of sight (%d of %d tiles)" % [unseen, near], unseen > 15 and unseen < near * 0.7)
	var started := Time.get_ticks_usec()
	for i in 20:
		maker._look(false)
	var took := (Time.get_ticks_usec() - started) / 20000.0
	check("looking around is quick (%.1f ms)" % took, took < 12.0)
	for file: String in ["court.tscn", "hoop_room.tscn", "combat_room.tscn", "eel_den.tscn"]:
		await _enter(file, _some_gate(file))
		await frames(90)
		maker = _maker()
		var dark := 0
		for x in range(-14, 15):
			for y in range(-7, 8):
				var tile := maker.here + Vector2i(x, y)
				if Rect2i(Vector2i.ZERO, _room()["size"]).has_point(tile) and not _level().terrain.is_rock(tile + maker._origin) and not maker._shut().has(tile):
					dark += int(not WorldMap.has_seen(_room(), tile))
		check("nothing's hidden in %s (%d tiles)" % [file, dark], dark < 12)


func _some_gate(file: String) -> String:
	for spot: String in DebugPlaces.look_into(LEVELS + file)["spots"]:
		return spot
	return ""


## What you haven't seen is dark, and stays visible once you have.
func _hidden() -> void:
	print("  -- the dark --")
	WorldMap.rooms().erase("reef.tscn")
	await _enter("reef.tscn", "GateToCave")
	var maker := _maker()
	var from := maker.here
	await frames(40)
	check("where you are isn't dark", maker._unseen.shows(from) == 255 and maker._unseen.visible)
	var far := from + Vector2i(75, 0)
	while maker._terrain.is_rock(far + maker._origin):
		far.y -= 1
	check("somewhere far away is", maker._unseen.shows(far) == 0 and not WorldMap.has_seen(_room(), far))
	await _put(far)
	await frames(40)
	check("go there, and it isn't any more", maker._unseen.shows(far) == 255)
	await _put(from)
	await frames(40)
	check("...and it stays that way", maker._unseen.shows(far) == 255)
	var wrong := 0
	for y in int(_room()["size"].y):
		for x in int(_room()["size"].x):
			wrong += int((maker._unseen.shows(Vector2i(x, y)) > 0) != WorldMap.has_seen(_room(), Vector2i(x, y)))
	check("the dark and the map's notes agree everywhere", wrong == 0)
	await _enter("cave_mouth.tscn", "GateToReef")
	await _enter("reef.tscn", "GateToCave")
	check("also after you've been somewhere else", _maker()._unseen.shows(far) == 255)
	Debug.see_all = true
	await frames(5)
	check("the debug switch takes it away", not _maker()._unseen.visible)
	Debug.see_all = false


## What's behind a wall is a secret until it's broken.
func _not_through_walls() -> void:
	print("  -- secrets --")
	var checked := 0
	for file: String in WorldMap.ROOMS:
		await _enter(file)
		for wall: Breakable in _level().find_children("*", "Breakable", true, false):
			if wall.sealed:
				continue
			var middle := _maker()._tile(wall.global_position - Vector2(0, wall.size.y * 0.5))
			var sides: Array[Vector2i] = []
			for way in MapMaker.NEIGHBORS:
				var step := middle
				while _maker()._shut().has(step):
					step += way
				if Rect2i(Vector2i.ZERO, _room()["size"]).has_point(step) and not _maker()._terrain.is_rock(step + _maker()._origin):
					sides.append(step)
			if sides.size() != 2:
				continue
			WorldMap.rooms().erase(file)
			_maker()._room = WorldMap.enter(file, "", _maker()._room["size"])
			await _put(sides[0])
			var hidden := not WorldMap.has_seen(_room(), sides[1])
			if not hidden:
				continue  # there's another way around it
			checked += 1
			while not wall.broken:
				wall.strike(wall.kind)
			await frames(40)
			if not WorldMap.has_seen(_room(), sides[1]):
				check("%s in %s: broken, you see behind it" % [wall.name, file], false)
	check("what's behind a breakable wall turns up once it's broken (%d walls)" % checked, checked >= 4)


func _ways() -> void:
	print("  -- ways between rooms --")
	await _enter("cave_mouth.tscn", "GateToReef")
	var way: Dictionary = _room()["spots"]["GateToReef"]
	check("a way out says where it goes", way["level"] == "reef.tscn" and way["gate"] == "GateToCave")
	await _enter("reef.tscn", "GateToCave")
	check("come out of it, and the other end is on the map too", _room()["spots"].has("GateToCave"))
	check("save holes are on it", _room()["spots"]["SaveStart"]["kind"] == "save")
	await _enter("eel_den.tscn", "GateToArena")
	check("a hole that's still blocked isn't", _room()["spots"].keys() == ["GateToArena"])


func _saved() -> void:
	print("  -- kept --")
	await _enter("reef.tscn", "GateToCave")
	await _put(_maker().here + Vector2i(12, -6))
	var drawn := _count_bits(_room()["drawn"])
	check("what you've just seen isn't on the map yet", _count(_room()) > drawn)
	(_level().find_child("SaveStart") as SavePoint)._use(_level().player)
	check("...until you rest at a save hole", _count_bits(_room()["drawn"]) == _count(_room()) and _room()["drawn_spots"].has("SaveStart"))
	var before := WorldMap.rooms().duplicate(true)
	Game.to_title()
	await frames(60)
	Game.new_game()
	await frames(60)
	check("a new game starts with an empty map", WorldMap.rooms().keys() == [CAVE])
	Game.continue_game(1)
	await frames(60)
	check("a saved one has all of it", before.keys().all(func(file: String) -> bool:
		return WorldMap.rooms().has(file) and _count(WorldMap.rooms()[file]) >= _count(before[file])))
	var broken := WorldMap.enter("reef.tscn", "", Vector2i(10, 10))
	check("a room that has another size now starts over", _count(broken) == 0)
	await _enter("reef.tscn", "GateToCave")


func _tabs() -> void:
	print("  -- the menu --")
	await _menu_tap("map")
	check("the map's key opens it and pauses", _menu.page_open() == _menu.map and get_tree().paused)
	await _menu_tap("tab_right")
	check("next tab: the bag", _menu.page_open() == _menu.bag and not _menu.map.visible and _menu.bag.slots[0].has_focus())
	await _menu_tap("tab_right")
	check("next: the tools", _menu.page_open() == _menu.tools)
	await _menu_tap("tab_right")
	check("next: the achievements", _menu.page_open() == _menu.achievements)
	await _menu_tap("tab_right")
	check("...and around to the map", _menu.page_open() == _menu.map)
	await _menu_tap("tab_left")
	check("and back", _menu.page_open() == _menu.achievements and _menu._tabs[3].button_pressed and not _menu._tabs[0].button_pressed)
	await _menu_tap("bag")
	check("another page's key turns to it", _menu.page_open() == _menu.bag)
	_menu._tabs[0].pressed.emit()
	check("so does a click on its tab", _menu.page_open() == _menu.map and _menu._tabs[0].button_pressed)
	await _menu_tap("map")
	check("its own key closes it", _menu.page_open() == null and not _menu.map.visible and not get_tree().paused)
	await _menu_tap("map")
	await _menu_tap("ui_cancel")
	check("so does escape", _menu.page_open() == null and not get_tree().paused)
	await _menu_tap("tab_left")
	check("the tab keys do nothing while you play", _menu.page_open() == null)


func _looking_around() -> void:
	print("  -- the map page --")
	await _menu_tap("map")
	var map := _menu.map
	check("it's centered on you", map.center.is_equal_approx(map._you) and map._here == "reef.tscn")
	check("rooms you'd been to when you rested are drawn", map._pictures.size() == WorldMap.rooms().values().filter(func(room: Dictionary) -> bool: return _count_bits(room["drawn"]) > 0).size() and map._pictures.size() > 3)
	Input.action_press("move_left")
	for i in 10:
		await get_tree().process_frame
	Input.action_release("move_left")
	check("moving looks around", map.center.x < map._you.x)
	await _menu_tap("jump")
	var all := map._all()
	check("jump shows all of it", Rect2(Vector2.ZERO, map.size).encloses(Rect2(map._on_page(all.position), all.size * map.zoom)))
	await _menu_tap("jump")
	check("...and back to you", map.zoom == MapPage.NEAR and map.center.is_equal_approx(map._you))
	await _menu_tap("map")


# ---------------------------------------------------------------- helpers

func _level() -> Level:
	return get_tree().current_scene as Level


func _maker() -> MapMaker:
	return get_tree().get_first_node_in_group("map_maker") as MapMaker


func _room() -> Dictionary:
	return WorldMap.rooms()[_level().scene_file_path.get_file()]


func _count(room: Dictionary) -> int:
	return _count_bits(room["seen"])


func _count_bits(seen: PackedByteArray) -> int:
	var count := 0
	for bits: int in seen:
		while bits > 0:
			count += bits & 1
			bits >>= 1
	return count


func _enter(file: String, gate := "") -> void:
	Game._go(LEVELS + file, gate)
	await frames(50)


## Hangs you in the middle of a tile for a moment.
func _put(tile: Vector2i) -> void:
	var player := _level().player
	player.tentacles.cancel()
	player.state = Player.State.NORMAL
	player.velocity = Vector2.ZERO
	player._invuln_t = 100.0
	player.global_position = Vector2(tile + _maker()._origin) * 32.0 + Vector2(16, 11)
	await frames(3)


## The menu runs while the game is paused, on idle frames.
func _menu_tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame
	await get_tree().process_frame
