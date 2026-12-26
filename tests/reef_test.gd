extends TestCase
## Plays the ways through the reef: what you can climb to when you come out of the cave, and
## what takes the ink dash, float or squeeze. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/reef_test.tscn

const ROOM := "res://levels/reef.tscn"
const TILE := 32.0
const TOP := 48.0  # of the needle, and about where the islands are

var _best := Vector2.ZERO


func _ready() -> void:
	get_tree().current_scene = null
	Game.new_game()
	await frames(60)
	await _arriving()
	await _climbing()
	await _islands()
	await _shelf()
	await _nook()
	await _tunnel()
	await _secrets()
	await _coming_and_going()
	await _seamless()
	await _left_of_the_cave()
	await _no_ways_around()
	await _coral()
	finish()


func _arriving() -> void:
	print("  -- out of the cave --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Tools.SLASH])
	await _enter("GateToCave")
	check("you come out on the ledge", _at(14.0, 111.0, 40.0) and _player().is_on_floor())
	await hold("move_right", 420)
	check("walk on and you're down in the reef (%.0f, %.0f)" % [_tile().x, _tile().y], _tile().x > 43.0 and _tile().y > 115.0)
	for gate: String in ["GateToCave", "GateToHoops", "GateToArena"]:
		check("%s stands on the floor" % gate, _level().terrain.kind_at((_level().get_node(gate) as Node2D).global_position + Vector2(0, 4)) == "solid")
	for thing: Node2D in get_tree().get_nodes_in_group("spots") + get_tree().get_nodes_in_group("holes") + _level().find_children("*", "Item", true, false):
		var up := Vector2(0, -20) if thing is Spot else Vector2.ZERO
		if _level().terrain.kind_at(thing.global_position + up) != "":
			check("%s isn't inside a rock" % thing.name, false)
	check("only what's near you exists (%d creatures)" % _count("Creature"), _count("Creature") > 0 and _count("Creature") < 40)
	for group: Nearby in get_tree().get_nodes_in_group("nearby"):
		group.make_all()
	check("there's a lot more (%d)" % _count("Creature"), _count("Creature") > 120)
	var buried: Array[String] = []
	for thing: Node2D in _level().find_children("*", "Creature", true, false) + _level().find_children("*", "Snack", true, false) \
			+ _level().find_children("*", "Pebble", true, false) + _level().find_children("*", "Item", true, false):
		if _level().terrain.kind_at(thing.global_position) in ["solid", "slick", "spikes"] or _in_coral(thing.global_position) or _in_breakable(thing.global_position):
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


# ---------------------------------------------------------------- with nothing but suckers

func _climbing() -> void:
	print("  -- climbing --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	_peace()
	# the needle gets narrower a step at a time. Under a ledge you hang from the ceiling, plant a
	# tentacle, and it carries you around the edge
	for stretch: Array in [[237.0, 171.0, 138.2], [240.0, 134.0, 92.2], [245.0, 88.0, 47.9]]:
		await _put(stretch[0], stretch[1])
		var there := await _climb("right", stretch[2], 1500)
		check("the needle from %d up to %d (%.0f)" % [stretch[1], stretch[2], _tile().y], there)
		_let_go()
	for ledge: Array in [[240.5, 146.0, 134.0], [245.5, 96.0, 88.0]]:
		await _put(ledge[0], ledge[1])
		Input.action_press("move_right")
		Input.action_press("move_up")
		await until(func() -> bool: return _player().state == Player.State.CLING, 60)
		Input.action_release("move_right")
		var up := await until(func() -> bool: return _player().state == Player.State.CEILING, 700)
		await tap("arm_1")
		await frames(20)
		Input.action_press("move_left")
		await until(func() -> bool: return _player().state == Player.State.CLING, 500)
		Input.action_release("move_left")
		up = up and await until(func() -> bool: return _tile().y < ledge[2] and _player().is_on_floor(), 300)
		check("around the ledge at %d (%.0f, %.0f)" % [ledge[2], _tile().x, _tile().y], up)
		_let_go()
	await _put(144.5, 171.0)
	Input.action_press("move_up")
	Input.action_press("jump")
	await until(func() -> bool: return _player().state == Player.State.CEILING, 60)
	Input.action_release("jump")
	await tap("arm_1")
	await frames(20)
	Input.action_press("move_right")
	var across := await until(func() -> bool: return _tile().x > 164.0 and _tile().y < 170.0, 900)
	check("under the arch you crawl along the ceiling (%.0f, %.0f)" % [_tile().x, _tile().y], across and _player().health == _player().max_health)
	_let_go()
	await _put(142.0, 171.0)
	Input.action_press("move_right")
	for i in 900:
		var ahead := _level().terrain.kind_at(_player().global_position + Vector2(20, 40))
		_press("jump", (_player().is_on_floor() and ahead != "solid") or (Input.is_action_pressed("jump") and _player().velocity.y < 0.0))
		await get_tree().physics_frame
		if _tile().x > 199.0:
			break
	check("...or hop from stone to stone (%.0f)" % _tile().x, _tile().x > 199.0 and _player().health == _player().max_health)
	_let_go()


## Climbs up on this side, over every step, until it's above `to`.
func _climb(side: String, to: float, time: int) -> bool:
	Input.action_press("move_" + side)
	Input.action_press("move_up")
	for i in time:
		_press("jump", (_player().is_on_floor() and i % 20 < 10) or (Input.is_action_pressed("jump") and _player().velocity.y < 0.0))
		await get_tree().physics_frame
		if _tile().y < to:
			return true
	return false


# ---------------------------------------------------------------- what takes an ability

## From the needle to the islands on both sides.
func _islands() -> void:
	print("  -- the islands --")
	for way: Array in [["right", 275.0, 297.0, "east"], ["left", 250.0, 228.0, "west"]]:
		_only([Abilities.TENTACLE, Abilities.WALL_CLING])
		check("the island in the %s is too far for a jump (%.1f tiles short)" % [way[3], await _cross(way[0], way[1], way[2], [])], _best.x > 0.5)
		_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
		check("...but not for the ink dash", await _cross(way[0], way[1], way[2], ["dash"]) <= 0.0)
		_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.FLOAT])
		check("...nor for floating", await _cross(way[0], way[1], way[2], ["float"]) <= 0.0)


## The high shelf above the cave.
func _shelf() -> void:
	print("  -- the high shelf --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
	check("even the ink dash doesn't get you to the shelf (%.1f tiles short)" % await _cross("left", 63.0, 33.0, ["dash"]), _best.x > 0.5)
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.FLOAT])
	check("floating does (%.1f)" % await _cross("left", 63.0, 33.0, ["float"]), _best.x <= 0.0)
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
	check("...or the dash straight up from the cliff's edge", await _dash_up(33.3, 61.0, 47.0, "left"))
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	var highest := INF
	for x: float in [6.0, 12.0, 28.0, 33.0]:
		await _put(x, 60.0 if x < 32.0 else 61.0)
		Input.action_press("move_up")
		Input.action_press("jump")
		for i in 90:
			if i in [30, 45, 60, 75]:
				await tap("arm_1")
			await get_tree().physics_frame
			highest = minf(highest, _tile().y)
		_let_go()
	check("with neither you can't get up there from below (%.1f)" % highest, highest > 50.5)


## Closed off. Only for those who can squeeze.
func _nook() -> void:
	print("  -- the nook --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	await _put(291.0, 114.0)
	await tap("move_up")
	await frames(60)
	check("a hole you can't fit through", not _player().is_hidden() and _tile().x > 288.0)
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.SQUEEZE])
	await _put(291.0, 114.0)
	await tap("move_up")
	await frames(180)
	check("squeeze, and you're in the nook (%.0f, %.0f)" % [_tile().x, _tile().y], _tile().x > 252.0 and _tile().x < 267.0 and _tile().y > 97.0 and _tile().y < 104.5)


## The long tunnel to the corners of the room.
func _tunnel() -> void:
	print("  -- the long tunnel --")
	var player := _player()
	await _put(34.0, 111.0)
	await tap("move_up")
	await frames(20)
	check("in the hole at the start", player.is_hidden())
	await hold("move_right", 10)
	await frames(6)
	check("a long way goes dark", Game._fade.color.a > 0.3)
	await frames(40)
	var far := player.global_position.x / TILE
	check("...and you're somewhere else, still in the hole (%.0f)" % far, far > 200.0 and player.is_hidden())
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
	await _enter_again(100.0, 172.0)
	var enemies := _level().get_node("Enemies") as Nearby
	var waddler := enemies.get_children().filter(func(n: Node) -> bool: return n is Creature)
	check("somebody lives in the garden", waddler.size() >= 2)
	var one := waddler[0] as Creature
	var two := waddler[1] as Creature
	var names := [one.name, two.name]
	two.max_health += 1  # (so it counts as hurt whatever it is)
	two.health = 3
	one.take_hit(999, Vector2.RIGHT)
	await frames(3)
	await _put(262.0, 48.0)
	await frames(30)
	check("far away they're gone", not enemies.has_node(NodePath(names[0])) and not enemies.has_node(NodePath(names[1])))
	await _enter_again(100.0, 172.0)
	check("back again: the dead one stays dead", not enemies.has_node(NodePath(names[0])))
	check("...the hurt one is there, and still hurt", enemies.has_node(NodePath(names[1])) and (enemies.get_node(NodePath(names[1])) as Creature).health == 3)
	await _enter("GateToCave")
	_player()._invuln_t = 600.0
	await _enter_again(100.0, 172.0)
	enemies = _level().get_node("Enemies")
	check("come back into the room, and both are there", enemies.has_node(NodePath(names[0])) and enemies.has_node(NodePath(names[1])))
	# what you carry comes along
	await _enter_again(27.0, 111.0)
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
	for way: Array in [[Vector2(-500, 60), Vector2(500, 60), 900.0], [Vector2(490, 165), Vector2(-500, 165), 900.0],
			[Vector2(-300, 10), Vector2(-300, 185), 640.0], [Vector2(370, 10), Vector2(340, 188), 640.0]]:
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
	check("all over the room, %d things turned up, none of them while you were looking %s" % [made[0], popped], made[0] > 300 and popped.is_empty())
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
	for way: Array in [["NeedleWall", 235.5, 171.0, "PearlsInTheNeedle"], ["TrenchWall", 321.0, 192.0, "ScrapInTheTrench"],
			["HoneycombWall", -391.0, 171.0, "PearlsInTheHoneycomb"], ["CliffWall", -93.0, 171.0, "PearlsInTheCliff"]]:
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
	await _put(325.0, 192.0)
	var boulder := _level().get_node("Pebbles/Boulder1") as Rock
	check("there's a boulder for the strong one", boulder != null and not boulder.is_held())
	var place := boulder.position
	boulder.shatter()
	await frames(int(Pebble.GROW_BACK_TIME * 60.0) + 90)
	var back := _level().find_children("*", "Rock", true, false)
	check("...and another when it breaks", back.size() == 1 and (back[0] as Node2D).position.distance_to(place) < 60.0)


# ---------------------------------------------------------------- the other half

func _left_of_the_cave() -> void:
	print("  -- left of the cave --")
	Game._go(ROOM, "GateToCave")
	await frames(60)
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	_peace()
	await _put(14.0, 111.0)
	await hold("move_left", 760)
	check("out of the cave and to the left you're in the other half (%.0f, %.0f)" % [_tile().x, _tile().y], _tile().x < -44.0 and _tile().y > 115.0)
	# up between the two pillars, on the left one
	await _put(-222.0, 171.0)
	Input.action_press("move_right")
	Input.action_press("move_up")
	Input.action_press("jump")
	await frames(20)
	Input.action_release("jump")
	await _put(-220.6, 160.0)
	Input.action_press("move_right")
	Input.action_press("move_up")
	var up := await until(func() -> bool: return _tile().y < 66.0 and _player().is_on_floor(), 3000)
	check("the right pillar, all the way up", up)
	_let_go()
	await _put(-218.0, 66.0)
	Input.action_press("move_left")
	Input.action_press("jump")
	await frames(24)
	Input.action_release("jump")
	Input.action_press("move_up")
	up = await until(func() -> bool: return _tile().y < TOP and _player().is_on_floor(), 900)
	check("over to the left one, and you're on top (%.0f, %.0f)" % [_tile().x, _tile().y], up)
	_let_go()
	await _put(-210.0, 171.0)
	await hold("move_left", 800)
	check("or walk right through below (%.0f)" % _tile().x, _tile().x < -250.0)
	# through the honeycomb: in at the bottom right, out at the left and at the top
	await _put(-365.0, 171.0)
	await hold("move_left", 300)
	check("into the honeycomb (%.0f)" % _tile().x, _tile().x < -389.0)
	await _put(-393.0, 171.0)
	Input.action_press("move_left")
	Input.action_press("move_up")
	Input.action_press("jump")
	await frames(20)
	Input.action_release("jump")
	var out := false
	for i in 3600:
		await get_tree().physics_frame
		_press("jump", _player().is_on_wall() and _player().is_on_floor())
		if _tile().x < -451.0:
			out = true
			break
	check("through the honeycomb to the shore (%.0f, %.0f)" % [_tile().x, _tile().y], out)
	_let_go()
	await _put(-427.2, 130.0)
	Input.action_press("jump")
	Input.action_press("move_up")
	await frames(22)
	Input.action_press("move_right")
	up = await until(func() -> bool: return _tile().y < 87.0, 1800)
	check("or out at its top (%.0f, %.0f)" % [_tile().x, _tile().y], up)
	_let_go()
	var tunnel := _level().get_node("HoneycombInside") as Node2D
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.SQUEEZE])
	await _put(-411.0, 130.0)
	await tap("move_up")
	await frames(200)
	check("squeeze into the closed-off chamber", _player().global_position.distance_to(tunnel.global_position) < 80.0)
	# the island and the shelf
	for way: Array in [["the island", -245.0, -268.0, ["dash"], ["float"]], ["the west shelf", -408.0, -439.0, [], ["float"]]]:
		_only([Abilities.TENTACLE, Abilities.WALL_CLING])
		check("%s is too far for a jump (%.1f tiles short)" % [way[0], await _cross("left", way[1], way[2], [])], _best.x > 0.5)
		_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
		var dashed := await _cross("left", way[1], way[2], ["dash"])
		check("...%s the ink dash (%.1f)" % ["but not for" if "dash" in way[3] else "and for", dashed], (dashed <= 0.0) == ("dash" in way[3]))
		_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.FLOAT])
		check("...but not for floating", await _cross("left", way[1], way[2], ["float"]) <= 0.0)
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
	check("the west shelf: also with the dash straight up from the lookout", await _dash_up(-467.6, 63.0, 45.6, "right"))
	# nor from above: the walls next to them can't be climbed
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
	for wall: Array in [["left", -520.0, 70.0, 45.0], ["right", -37.5, 111.0, 54.0], ["right", 521.0, 78.0, 65.0]]:
		var highest := INF
		await _put(wall[1], wall[2])
		Input.action_press("move_" + wall[0])
		Input.action_press("move_up")
		for i in 600:
			_press("jump", i % 50 < 25)
			_press("dash", i % 90 > 80)
			await get_tree().physics_frame
			highest = minf(highest, _tile().y)
			_player().health = _player().max_health
		_let_go()
		check("no way up the cliff at %d (%.0f)" % [wall[1], highest], highest > wall[3])


## Ways around the abilities that testers found.
func _no_ways_around() -> void:
	print("  -- no ways around --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
	var held: Array[int] = []
	for x: int in [-450, -360, -245, -120, 30, 180, 262, 360, 480]:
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
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	var hung := 0
	for try in 6:
		await _put(-468.0, 63.0)
		Input.action_press("jump")
		if try % 2 == 0:
			Input.action_press("move_right")
		await frames(16 + try * 4)
		Input.action_press("move_up")
		await tap("arm_1")
		await frames(20)
		hung += int(_tile().y < 57.0 or _player().state in [Player.State.HANG, Player.State.CEILING])
	_let_go()
	check("nothing hangs down from the west shelf to climb up by (%d)" % hung, hung == 0)
	var ray := (load("res://enemies/manta.tscn") as PackedScene).instantiate() as Manta
	ray.position = Vector2(-318, 84) * TILE
	_level().add_child(ray)
	await _put(-318.0, 80.0)
	var top := INF
	_player()._invuln_t = 60.0
	for i in 400:
		_player().global_position = Vector2(ray.global_position.x, ray.global_position.y - 170.0)
		_player().velocity = Vector2.ZERO
		if i % 100 == 0:
			ray.take_hit(1, Vector2.DOWN)
		await get_tree().physics_frame
		top = minf(top, ray.global_position.y / TILE)
	check("an angry manta is no lift to the island (row %.1f)" % top, top > 80.0)
	ray.free()
	_player()._invuln_t = 0.0
	await _put(-95.0, 171.0)
	Input.action_press("move_left")
	for i in 1200:
		_press("jump", i % 45 > 24)
		await get_tree().physics_frame
		if _tile().x < -150.0:
			break
	_let_go()
	check("along the sea floor through the kelp (%.0f, %.0f)" % [_tile().x, _tile().y], _tile().x < -150.0)


# ---------------------------------------------------------------- coral

func _coral() -> void:
	print("  -- coral --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	var ground := _level().get_node("SaveReef") as Node2D
	for form in 4:
		var coral := (load("res://world/coral.tscn") as PackedScene).instantiate() as Coral
		coral.form = form as Coral.Form
		coral.size = [Vector2(170, 230), Vector2(190, 200), Vector2(120, 200), Vector2(150, 110)][form]
		coral.look = 1
		coral.position = ground.position + Vector2(-190, -460)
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
## Jumps, dashes straight up past an edge and goes to that side. Did it land up there?
func _dash_up(from: float, row: float, turn: float, side: String) -> bool:
	for wait: int in [14, 20, 26]:
		await _put(from, row)
		_player().ink = _player().max_ink
		Input.action_press("jump")
		await frames(2)
		if side == "left":
			Input.action_press("move_right")  # out from under the edge first
			await until(func() -> bool: return _tile().x > from + 1.4, 40)
			Input.action_release("move_right")
		await frames(wait)
		Input.action_release("jump")
		Input.action_press("move_up")
		Input.action_press("dash")
		var landed := false
		for i in 220:
			await get_tree().physics_frame
			if i == 50:
				Input.action_release("dash")
			if _tile().y < turn:
				Input.action_release("move_up")
				Input.action_press("move_" + side)
			elif _tile().y < turn + 2.5 and _player().is_on_floor():
				landed = true
				break
		_let_go()
		if landed:
			return true
	return false


func _ground(x: float) -> float:
	for y in range(2, 190):
		if _level().terrain.kind_at(Vector2(x, y + 0.5) * TILE) == "solid":
			return y
	return 0.0


func _jump_around(side: String, time: int) -> void:
	Input.action_press("move_" + side)
	Input.action_press("move_up")
	Input.action_press("jump")
	await frames(30)
	Input.action_release("jump")
	await frames(time)
	_let_go()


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
