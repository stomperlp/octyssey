extends TestCase
## Plays the ways through the reef: the open water when you come out of the cave, the way up
## to the ink dash, and what takes the dash, float or squeeze. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/reef_test.tscn

const ROOM := "res://levels/reef.tscn"
const TILE := 32.0
const TOP := 20.0  # of the needle, and about where the islands are

var _best := Vector2.ZERO


func _ready() -> void:
	get_tree().current_scene = null
	Game.new_game()
	await frames(60)
	await _arriving()
	await _network()
	await _climbing()
	await _islands()
	await _shelves()
	await _nook()
	await _hollow_rock()
	await _tunnel()
	await _secrets()
	await _coming_and_going()
	await _seamless()
	await _no_ways_around()
	await _litter()
	await _coral()
	finish()


func _arriving() -> void:
	print("  -- out of the cave --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Tools.SLASH])
	await _enter("GateToCave")
	var gate := _level().get_node("GateToCave") as Node2D
	check("you come out on the floor", _player().global_position.distance_to(gate.global_position) < 60.0 and _player().is_on_floor())
	var terrain := _level().terrain
	var above := 0
	while above < 50 and terrain.kind_at(gate.global_position + Vector2(48, -40 - above * TILE)) == "":
		above += 1
	check("nothing but water above you (%d tiles)" % above, above > 40)
	var open := 0
	for x in range(-30, 31):
		for y in range(1, 25):
			open += int(terrain.kind_at(gate.global_position + Vector2(x, -y - 0.5) * TILE) == "")
	check("...and around you (%d %% of what's near)" % (open * 100 / (61 * 24)), open * 100 / (61 * 24) > 75)
	await frames(240)
	check("the camera backs off (%.2f)" % _player().camera.zoom.x, _player().camera.zoom.x < 0.95)
	await _put(140.5, 79.0)
	await frames(500)
	check("...and is back to normal somewhere else (%.2f)" % _player().camera.zoom.x, is_equal_approx(_player().camera.zoom.x, 1.25))
	for name_of: String in ["GateToCave", "GateToHoops", "GateToArena"]:
		check("%s stands on the floor" % name_of, terrain.kind_at((_level().get_node(name_of) as Node2D).global_position + Vector2(0, 4)) == "solid")
	for thing: Node2D in get_tree().get_nodes_in_group("spots") + get_tree().get_nodes_in_group("holes") + _level().find_children("*", "Item", true, false):
		var up := Vector2(0, -20) if thing is Spot else Vector2.ZERO
		if terrain.kind_at(thing.global_position + up) != "":
			check("%s isn't inside a rock" % thing.name, false)
	check("only what's near you exists (%d creatures)" % _count("Creature"), _count("Creature") > 0 and _count("Creature") < 60)
	for group: Nearby in get_tree().get_nodes_in_group("nearby"):
		group.make_all()
	check("there's a lot more (%d)" % _count("Creature"), _count("Creature") > 120)
	var buried: Array[String] = []
	for thing: Node2D in _level().find_children("*", "Creature", true, false) + _level().find_children("*", "Snack", true, false) \
			+ _level().find_children("*", "Pebble", true, false) + _level().find_children("*", "Item", true, false):
		if terrain.kind_at(thing.global_position) in ["solid", "slick", "spikes"] or _in_coral(thing.global_position) or _in_breakable(thing.global_position):
			buried.append(thing.name)
	check("nothing sits inside a rock, a coral or a wall that breaks %s" % [buried], buried.is_empty())
	await frames(3)
	var loose := _level().find_children("*", "Slug", true, false).filter(func(s: Slug) -> bool: return not s._stuck)
	check("every slug has something to crawl on %s" % [loose], loose.is_empty())
	await _enter("GateToCave")


func _count(kind: String) -> int:
	return _level().find_children("*", kind, true, false).size()


func _in_breakable(at: Vector2) -> bool:
	return _level().find_children("*", "Breakable", true, false).any(func(wall: Breakable) -> bool:
		return Rect2(-wall.size.x * 0.5, -wall.size.y, wall.size.x, wall.size.y).grow(4.0).has_point(wall.to_local(at)))


func _in_coral(at: Vector2) -> bool:
	for coral: Coral in _level().find_children("*", "Coral", true, false):
		for part in coral.parts():
			if part.grow(-2.0).has_point(coral.to_local(at)):
				return true
	return false


# ---------------------------------------------------------------- the caverns

## All of the water hangs together, and there's more than one way to most places.
func _network() -> void:
	print("  -- the caverns --")
	var spots := {}
	for name_of: String in ["GateToCave", "GateToHoops", "GateToArena", "SaveReef", "SaveWest", "TunnelWest", "LoreNote", "LoreNoteWest", "PearlsInTheArch",
			"PearlsAtTheEnd1", "PearlsAtTheEnd2", "PearlsAtTheEnd3", "PearlsAtTheEnd4", "PearlsAtTheEnd5", "PearlsAtTheEnd6"]:
		spots[name_of] = _cell((_level().get_node(name_of) as Node2D).global_position + Vector2(0, -20))
	var far := _flood(spots["GateToCave"], {})
	var lost := spots.keys().filter(func(name_of: String) -> bool: return not far.has(spots[name_of]))
	check("you can swim everywhere %s" % [lost], lost.is_empty())
	for hidden: String in ["NookInside", "HoneycombInside"]:
		check("%s is closed off" % hidden, not far.has(_cell((_level().get_node(hidden) as Node2D).global_position)))
	# below the surface: shut any way in the middle between two places, and there's another
	var straight: int = absi(spots["GateToArena"].x - spots["GateToCave"].x)
	check("the way to the arena winds (%d tiles for %d)" % [far[spots["GateToArena"]], straight], far[spots["GateToArena"]] > straight * 1.1)
	for target: String in ["GateToArena", "SaveReef", "SaveWest"]:
		var way := _way_back(far, spots[target])
		var shut := {}
		var middle: Vector2i = way[way.size() / 2]
		for x in range(-12, 13):
			for y in range(-9, 10):
				shut[middle + Vector2i(x, y)] = true
		check("%s: with the middle of the shortest way shut there's another" % target, _flood(spots["GateToCave"], shut).has(spots[target]))


func _cell(at: Vector2) -> Vector2i:
	return Vector2i((at / TILE).floor())


## Every tile the water gets to, and how far that is.
func _flood(from: Vector2i, shut: Dictionary) -> Dictionary:
	var terrain := _level().terrain
	var room := Rect2i(terrain.get_used_rect())
	var out := {from: 0}
	var tiles: Array[Vector2i] = [from]
	var next := 0
	while next < tiles.size():
		for way in MapMaker.NEIGHBORS:
			var tile := tiles[next] + way
			if room.has_point(tile) and not out.has(tile) and not shut.has(tile) and not terrain.is_rock(tile):
				out[tile] = out[tiles[next]] + 1
				tiles.append(tile)
		next += 1
	return out


func _way_back(far: Dictionary, from: Vector2i) -> Array[Vector2i]:
	var way: Array[Vector2i] = [from]
	while far[way[-1]] > 0:
		for side in MapMaker.NEIGHBORS:
			if far.get(way[-1] + side, INF) < far[way[-1]]:
				way.append(way[-1] + side)
				break
	return way


# ---------------------------------------------------------------- with nothing but suckers

func _climbing() -> void:
	print("  -- climbing --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	_peace()
	# the needle: up its right side, and around the ledge
	await _put(174.0, _floor_below(174.0, 48.0))
	check("the needle: around the ledge and up to the ink dash (%.0f, %.0f)" % [_tile().x, _tile().y],
			await _make_way("left", func() -> bool: return _tile().y < TOP and _player().is_on_floor(), 6000))
	# out of the clearing, both ways
	await _put(8.0, 83.0)
	check("out of the clearing to the right", await _make_way("right", func() -> bool: return _tile().x > 64.0, 2400))
	await _put(-20.0, 83.0)
	check("out of the clearing to the left", await _make_way("left", func() -> bool: return _tile().x < -64.0, 2400))


## Keeps going to this side, up over everything in its way. Under a ledge it plants a tentacle,
## which carries it out and around the edge.
func _make_way(side: String, done: Callable, time: int) -> bool:
	var other := "left" if side == "right" else "right"
	var under := 0  # frames on the ceiling
	var still := 0  # frames holding on without getting anywhere: in the corner below a ledge
	var was := Vector2.ZERO
	for i in time:
		var player := _player()
		still = still + 1 if player.state == Player.State.CLING and player.global_position.distance_to(was) < 0.3 else 0
		was = player.global_position
		var ceiling := player.state == Player.State.CEILING or still > 15 or (under > 0 and not player.grips.arms.is_empty())
		under = under + 1 if ceiling else 0
		_press("move_" + side, not ceiling)
		_press("move_" + other, under > 20)
		_press("move_up", true)
		_press("arm_1", ceiling and player.grips.arms.is_empty() and under % 24 in [4, 5, 6])
		_press("jump", not ceiling and ((player.is_on_floor() and i % 20 < 10) or (Input.is_action_pressed("jump") and player.velocity.y < 0.0)))
		await get_tree().physics_frame
		if done.call():
			_let_go()
			return true
	print("    got to %.0f, %.0f, %s" % [_tile().x, _tile().y, Player.State.keys()[_player().state]])
	_let_go()
	return false


# ---------------------------------------------------------------- what takes an ability

## From the needle and the left pillar to the islands.
func _islands() -> void:
	print("  -- the islands --")
	for way: Array in [["right", 163.0, 184.0, "east"], ["left", 138.0, 117.0, "west"], ["left", -200.0, -222.0, "far west"]]:
		_only([Abilities.TENTACLE, Abilities.WALL_CLING])
		check("the island in the %s is too far for a jump (%.1f tiles short)" % [way[3], await _cross(way[0], way[1], way[2], [])], _best.x > 0.5)
		_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
		check("...but not for the ink dash", await _cross(way[0], way[1], way[2], ["dash"]) <= 0.0)
		_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.FLOAT])
		check("...nor for floating", await _cross(way[0], way[1], way[2], ["float"]) <= 0.0)


func _shelves() -> void:
	print("  -- the high shelves --")
	for way: Array in [["above the cave", 36.0, 7.0], ["in the west", -249.0, -279.0]]:
		_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
		check("the ink dash doesn't get you to the shelf %s (%.1f tiles short)" % [way[0], await _cross("left", way[1], way[2], ["dash"])], _best.x > 0.5)
		_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.FLOAT])
		check("floating does (%.1f)" % await _cross("left", way[1], way[2], ["float"]), _best.x <= 0.0)


## Closed off. Only for those who can squeeze.
func _nook() -> void:
	print("  -- the nook --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	await _put(137.5, 80.0)
	await tap("move_up")
	await frames(60)
	check("a hole you can't fit through", not _player().is_hidden() and _tile().y > 70.0)
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.SQUEEZE])
	await _put(137.5, 80.0)
	await tap("move_up")
	await frames(180)
	check("squeeze, and you're in the nook (%.0f, %.0f)" % [_tile().x, _tile().y], _tile().x > 142.0 and _tile().x < 159.0 and _tile().y > 45.0 and _tile().y < 53.5)


## In the west: a rock with a hollow in it.
func _hollow_rock() -> void:
	print("  -- the hollow rock --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.SQUEEZE])
	var hole := _level().get_node("HoneycombOutside") as Node2D
	await _put(hole.global_position.x / TILE, hole.global_position.y / TILE + 1.4)
	await tap("move_up")
	await frames(200)
	var scrap := _level().get_node("ScrapInTheHoneycomb") as Node2D
	check("squeeze in, and there's scrap metal (%.0f px away)" % _player().global_position.distance_to(scrap.global_position), _player().global_position.distance_to(scrap.global_position) < 330.0)


## The long tunnel to the corners of the room.
func _tunnel() -> void:
	print("  -- the long tunnel --")
	var player := _player()
	await _put(14.5, 83.0)
	await tap("move_up")
	await frames(20)
	check("in the hole at the start", player.is_hidden())
	await hold("move_right", 10)
	await frames(6)
	check("a long way goes dark", Game._fade.color.a > 0.3)
	await frames(40)
	var far := player.global_position.x / TILE
	check("...and you're somewhere else, still in the hole (%.0f)" % far, far > 90.0 and player.is_hidden())
	check("the camera's there too", absf(player.camera.get_screen_center_position().x - player.global_position.x) < 700.0)
	check("what's here is here", _count("Creature") + _count("Kelp") > 0)
	await tap("jump")
	await frames(20)
	check("out again", not player.is_hidden() and not get_tree().paused)


## What dies stays dead, what got away keeps its health, and what's eaten or broken comes back.
func _coming_and_going() -> void:
	print("  -- coming and going --")
	await _enter("GateToCave")
	_player()._invuln_t = 600.0
	await _enter_again(77.5, 77.0)
	var enemies := _level().get_node("Enemies") as Nearby
	var waddler := enemies.get_children().filter(func(n: Node) -> bool: return n is Creature)
	check("somebody lives near the hoops", waddler.size() >= 2)
	var one := waddler[0] as Creature
	var two := waddler[1] as Creature
	var names := [one.name, two.name]
	two.max_health += 1  # (so it counts as hurt whatever it is)
	two.health = 3
	one.take_hit(999, Vector2.RIGHT)
	await frames(3)
	await _put(-292.0, 20.0)
	await frames(30)
	check("far away they're gone", not enemies.has_node(NodePath(names[0])) and not enemies.has_node(NodePath(names[1])))
	await _enter_again(77.5, 77.0)
	check("back again: the dead one stays dead", not enemies.has_node(NodePath(names[0])))
	check("...the hurt one is there, and still hurt", enemies.has_node(NodePath(names[1])) and (enemies.get_node(NodePath(names[1])) as Creature).health == 3)
	await _enter("GateToCave")
	_player()._invuln_t = 600.0
	await _enter_again(77.5, 77.0)
	enemies = _level().get_node("Enemies")
	check("come back into the room, and both are there", enemies.has_node(NodePath(names[0])) and enemies.has_node(NodePath(names[1])))
	# what you carry comes along
	await _enter_again(6.0, 83.0)
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	var pebble := _level().get_node("Pebbles/Pebble1") as Pebble
	_player().global_position = pebble.global_position + Vector2(-40, -14)
	await frames(5)
	await tap("arm_1")
	await frames(30)
	check("a pebble in your arm", pebble.is_held())
	for i in 60:
		_player().global_position += Vector2(70, -20)
		_player().velocity = Vector2.ZERO
		await get_tree().physics_frame
	check("carried far away it's still there", is_instance_valid(pebble) and pebble.is_inside_tree())


## Nothing may turn up while you're looking, however fast you get around.
func _seamless() -> void:
	print("  -- seamless --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	await _enter("GateToCave")
	var player := _player()
	player.set_physics_process(false)
	var popped: Array[String] = []
	var made := [0]
	var watch := func(thing: Node) -> void:
		if not thing.has_meta(Nearby.PLACED):
			return  # (bubbles and the like)
		made[0] += 1
		var view := player.get_viewport().get_canvas_transform().affine_inverse() * player.get_viewport_rect()
		var box := Rect2((thing as Node2D).position, Vector2.ZERO).grow(20.0)
		if thing is Coral:
			box = box.merge(Rect2(box.position - (thing as Coral).size * Vector2(0.5, 1.0), (thing as Coral).size))
		if view.intersects(box):
			popped.append(thing.name)
	for way: Array in [[Vector2(-300, 50), Vector2(300, 50), 900.0], [Vector2(300, 110), Vector2(-300, 110), 900.0],
			[Vector2(-150, 10), Vector2(-150, 130), 640.0], [Vector2(200, 10), Vector2(180, 130), 640.0]]:
		player.global_position = way[0] * TILE
		player.camera.reset_smoothing()
		await frames(20)
		for group: Nearby in get_tree().get_nodes_in_group("nearby"):
			group.child_entered_tree.connect(watch)
		while player.global_position != way[1] * TILE:
			player.global_position = player.global_position.move_toward(way[1] * TILE, way[2] / 60.0)
			await get_tree().physics_frame
		for group: Nearby in get_tree().get_nodes_in_group("nearby"):
			group.child_entered_tree.disconnect(watch)
	check("all over the room, %d things turned up, none of them while you were looking %s" % [made[0], popped], made[0] > 200 and popped.is_empty())
	player.set_physics_process(true)


func _enter_again(x: float, row: float) -> void:
	await _put(x, row)
	await frames(30)


func _secrets() -> void:
	print("  -- secrets --")
	Game.unlock_everything()
	for wall_name: String in ["NeedleWall", "TrenchWall", "HoneycombWall", "CliffWall"]:
		var wall := _level().get_node(wall_name) as Breakable
		var box := wall.size
		var solid := true
		for y in range(1, int(box.y / TILE) + 1):
			var beside := _level().terrain
			solid = solid and beside.kind_at(wall.global_position + Vector2(0, -box.y - 8.0)) == "solid" and beside.kind_at(wall.global_position + Vector2(0, 8.0)) == "solid"
		check("%s fills its gap" % wall_name, solid)
		while not wall.broken:
			wall.strike(Breakable.Kind.STRONG)
	# with the wall broken you really can walk in, and out again
	_peace()
	for way: Array in [["NeedleWall", 102.5, 102.0, "PearlsInTheNeedle"], ["TrenchWall", 142.5, 136.0, "ScrapInTheTrench"],
			["HoneycombWall", -197.5, 119.0, "PearlsInTheHoneycomb"], ["CliffWall", 4.5, 121.0, "PearlsInTheCliff"]]:
		var prize := _level().get_node(way[3]) as Node2D
		var there := prize.global_position.x
		await _put(way[1], way[2])
		var side := "right" if there > _player().global_position.x else "left"
		Input.action_press("move_" + side)
		for i in 400:
			_press("jump", i % 40 < 3 and way[0] == "TrenchWall")  # (one step up there)
			await get_tree().physics_frame
			if absf(_player().global_position.x - there) < 30.0:
				break
		_let_go()
		await frames(50)
		check("behind %s you get to what's in there (%.0f px away)" % [way[0], absf(_player().global_position.x - there)], _player().global_position.distance_to(prize.global_position) < 80.0)
	await _put(199.5, 136.0)
	var boulder := _level().get_node("Pebbles/Boulder1") as Rock
	check("there's a boulder for the strong one", boulder != null and not boulder.is_held())
	var place := boulder.position
	boulder.shatter()
	await frames(int(Pebble.GROW_BACK_TIME * 60.0) + 90)
	var back := _level().find_children("*", "Rock", true, false)
	check("...and another when it breaks", back.size() == 1 and (back[0] as Node2D).position.distance_to(place) < 60.0)


## Ways around the abilities.
func _no_ways_around() -> void:
	print("  -- no ways around --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
	_peace()
	var held: Array[int] = []
	for x: int in [-300, -245, -120, 30, 150, 262, 300]:
		await _put(x, 5.0)
		Input.action_press("move_up")
		_player().global_position = Vector2(x + 0.5, 1.0) * TILE + Vector2(0, 24)
		_player().velocity = Vector2(0, -200)
		var stuck := false
		for i in 40:
			await get_tree().physics_frame
			stuck = stuck or _player().state == Player.State.CEILING
			_player().health = _player().max_health
		if stuck:
			held.append(x)
	_let_go()
	check("nobody crawls along the top of the room %s" % [held], held.is_empty())
	for wall: Array in [["left", -316.5, 40.0, 32.0], ["right", 316.5, 40.0, 32.0]]:
		check("no way up the edge of the room at %d (%.0f)" % [wall[1], await _highest(wall[0], wall[1], wall[2])], _best.y > wall[3])
	# the walls with spikes under their brow
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	for wall: Array in [["left", -250.0], ["right", -262.0], ["left", 262.0], ["right", 250.0]]:
		var row := _floor_below(wall[1], 38.0)
		check("nobody climbs over the wall at %d (%.0f)" % [wall[1], await _highest(wall[0], wall[1], row)], _best.y > 31.0)


## Climbs, jumps and grabs its way up for a while. The highest row it got to.
func _highest(side: String, x: float, row: float) -> float:
	_best.y = INF
	await _put(x, row)
	Input.action_press("move_" + side)
	Input.action_press("move_up")
	for i in 900:
		_press("jump", i % 50 < 25)
		_press("dash", i % 90 > 80)
		_press("arm_1", i % 35 < 3)
		await get_tree().physics_frame
		_best.y = minf(_best.y, _tile().y)
		_player().health = _player().max_health
	_let_go()
	return _best.y


func _floor_below(x: float, from: float) -> float:
	var y := from
	while _level().terrain.kind_at(Vector2(x, y + 0.5) * TILE) != "solid":
		y += 1.0
	return y


# ---------------------------------------------------------------- litter

## What's in the nets and jars is checked in litter_test.
func _litter() -> void:
	print("  -- litter --")
	await _enter("GateToCave")
	var litter := _level().get_node("Litter") as Nearby
	var vessels := _level().get_node("Vessels") as Nearby
	litter.make_all()
	vessels.make_all()
	var terrain := _level().terrain
	var kinds := {}
	var rings := 0
	var wrong: Array[String] = []
	for thing: Litter in litter.get_children():
		kinds[thing.kind] = true
		if terrain.kind_at(thing.global_position + Vector2(0, 8 if thing.kind == Litter.Kind.NET else -14)) != "":
			wrong.append(thing.name)
		for i in thing.rings:
			rings += 1
			for below in 4:  # room to hang there
				if terrain.kind_at(thing.to_global(thing.ring_at(i)) + Vector2(0, below * 18.0)) != "":
					wrong.append("%s, ring %d" % [thing.name, i])
	check("all kinds of it", kinds.size() == Litter.Kind.size())
	check("rings to hang from (%d)" % rings, rings > 30)
	var pots := vessels.get_children().filter(func(thing: Node) -> bool: return thing is Pot)
	for pot: Pot in pots:
		if terrain.kind_at(pot.global_position) != "":
			wrong.append(pot.name)
	check("things to throw (%d), and fish (%d)" % [pots.size(), vessels.get_child_count() - pots.size()], pots.size() > 60 and vessels.get_child_count() - pots.size() > 8)
	check("nothing's inside a rock %s" % [wrong], wrong.is_empty())
	await frames(180)
	var lost: Array[String] = []
	for pot: Pot in pots:
		if not is_instance_valid(pot) or terrain.kind_at(pot.global_position) != "" or pot.global_position.distance_to(pot._home) > 90.0:
			lost.append(pot.name if is_instance_valid(pot) else &"a broken one")
	check("vessels stay where they were put %s" % [lost], lost.is_empty())


# ---------------------------------------------------------------- coral

func _coral() -> void:
	print("  -- coral --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	_peace()
	for form in 4:
		var coral := (load("res://world/coral.tscn") as PackedScene).instantiate() as Coral
		coral.form = form as Coral.Form
		coral.size = [Vector2(170, 230), Vector2(190, 200), Vector2(120, 200), Vector2(150, 110)][form]
		coral.look = 1
		coral.position = Vector2(-8, 44) * TILE  # up in the open water
		_level().add_child(coral)
		await frames(2)
		_player().global_position = coral.global_position + Vector2(-coral.size.x * 0.5 - 30.0, -coral.size.y * 0.35)
		_player().velocity = Vector2.ZERO
		_player().state = Player.State.NORMAL
		Input.action_press("move_right")
		var stuck := await until(func() -> bool: return _player().state == Player.State.CLING, 60)
		check("%s: you can hold on to it" % Coral.Form.keys()[form].to_lower(), stuck)
		Input.action_release("move_right")
		var on_top := false
		for i in 500:
			var under := _player().state == Player.State.CEILING
			_press("move_up", not under or _player().grips.arms.is_empty())
			if i % 20 == 10 and _player().grips.arms.is_empty():
				await tap("arm_1")
			_press("move_left", under and not _player().grips.arms.is_empty())
			await get_tree().physics_frame
			on_top = _player().is_on_floor() and _player().global_position.y < coral.global_position.y - coral.size.y * 0.3
			if on_top:
				break
		_let_go()
		check("...and climb onto it", on_top)
		coral.free()


# ---------------------------------------------------------------- helpers

## Runs, jumps off at the edge and tries everything to get to `to`. How many tiles short it
## was at best (0 if it got there); also in _best.x.
func _cross(side: String, from: float, to: float, help: Array[String]) -> float:
	var way := 1.0 if side == "right" else -1.0
	_best = Vector2(INF, 0.0)
	for early: float in [0.6, 0.2, 0.0]:
		for grab_after: int in ([40, 55, 70] if help.is_empty() or "dash" in help else [90]):
			await _put(from - way * 4.0, _ground(from - way * 4.0))
			_player().ink = _player().max_ink
			Input.action_press("move_" + side)
			await until(func() -> bool: return (_tile().x - from) * way > -early or not _player().is_on_floor(), 120)
			Input.action_press("jump")
			for i in 400:
				await get_tree().physics_frame
				if i == 34 and "dash" in help:
					Input.action_press("dash")
				if i > grab_after and i % 12 == 0:
					Input.action_press("arm_1")
				elif i % 12 == 3:
					Input.action_release("arm_1")
				if _tile().y > TOP + 2.5:
					break  # too low by now
				_best.x = minf(_best.x, maxf((to - _tile().x) * way, 0.0))
				if _player().state in [Player.State.CLING, Player.State.CORNER, Player.State.CEILING] and _best.x < 2.0:
					_best.x = 0.0  # holding on to the side of it is enough
				if _best.x <= 0.0:
					break
			_let_go()
			if _best.x <= 0.0:
				return 0.0
	return _best.x


## Row of the first solid tile below the sky there.
func _ground(x: float) -> float:
	for y in range(2, 138):
		if _level().terrain.kind_at(Vector2(x, y + 0.5) * TILE) == "solid":
			return y
	return 0.0


func _press(action: String, down: bool) -> void:
	if down:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _let_go() -> void:
	for action: String in ["move_left", "move_right", "move_up", "move_down", "jump", "dash", "arm_1"]:
		Input.action_release(action)


func _only(have: Array[StringName]) -> void:
	for what in Unlocks.all():
		Game.set_unlocked(what, what in have)
	if Tools.SLASH in have:
		Game.equip(1, Tools.SLASH)


## No enemies, nothing to eat: only the way.
func _peace() -> void:
	for group: String in ["Enemies", "Snacks"]:
		(_level().get_node(group) as Nearby).clear()
	for kind: String in ["Creature", "Snack", "Pickup"]:
		for thing in _level().find_children("*", kind, true, false):
			if thing.name != "PickupShield":
				thing.free()


## Standing on the tile in this row.
func _put(x: float, row: float) -> void:
	_let_go()
	var player := _player()
	player.tentacles.cancel()
	player.state = Player.State.NORMAL
	player.velocity = Vector2.ZERO
	player.health = player.max_health
	player.global_position = Vector2(x * TILE, row * TILE - 21.0)
	await frames(20)


func _tile() -> Vector2:
	return _player().global_position / TILE


func _at(x: float, row: float, off: float) -> bool:
	return _player().global_position.distance_to(Vector2(x * TILE, row * TILE - 21.0)) < off


func _enter(gate: String) -> void:
	Game._go(ROOM, gate)
	await frames(60)


func _level() -> Level:
	return get_tree().current_scene as Level


func _player() -> Player:
	return _level().player
