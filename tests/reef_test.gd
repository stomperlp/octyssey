extends TestCase
## Plays the ways through the reef: what you can climb to when you come out of the cave, and
## what takes the ink dash, float or squeeze. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/reef_test.tscn

const ROOM := "res://levels/reef.tscn"
const TILE := 32.0
const TOP := 15.0  # of the needle, and about where the islands are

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
	await _secrets()
	await _left_of_the_cave()
	await _no_ways_around()
	await _coral()
	finish()


func _arriving() -> void:
	print("  -- out of the cave --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Tools.SLASH])
	await _enter("GateToCave")
	check("you come out on the ledge", _at(4.8, 37.0, 40.0) and _player().is_on_floor())
	await hold("move_right", 260)
	check("walk on and you're down in the reef (%.0f, %.0f)" % [_tile().x, _tile().y], _tile().x > 15.0 and _tile().y > 40.0)
	for gate: String in ["GateToCave", "GateToHoops", "GateToArena"]:
		check("%s stands on the floor" % gate, _level().terrain.kind_at((_level().get_node(gate) as Node2D).global_position + Vector2(0, 4)) == "solid")
	var buried: Array[String] = []
	for thing: Node2D in _level().find_children("*", "Creature", true, false) + _level().find_children("*", "Snack", true, false) \
			+ _level().find_children("*", "Pebble", true, false) + _level().find_children("*", "Item", true, false):
		if _level().terrain.kind_at(thing.global_position) in ["solid", "slick", "spikes"] or _in_coral(thing.global_position):
			buried.append(thing.name)
	check("nothing sits inside a rock or a coral %s" % [buried], buried.is_empty())
	var loose := _level().find_children("*", "Slug", true, false).filter(func(s: Slug) -> bool: return not s._stuck)
	check("every slug has something to crawl on %s" % [loose], loose.is_empty())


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
	var up := false
	# under the ledges you hang from the ceiling, plant a tentacle and it carries you around the edge
	for ledge: Array in [[50.0, 45.0], [45.0, 30.0]]:
		await _put(78.5, ledge[0])
		Input.action_press("move_right")
		Input.action_press("move_up")
		await until(func() -> bool: return _player().state == Player.State.CLING, 60)
		Input.action_release("move_right")
		up = await until(func() -> bool: return _player().state == Player.State.CEILING, 700)
		await tap("arm_1")
		await frames(20)
		Input.action_press("move_left")
		await until(func() -> bool: return _player().state == Player.State.CLING, 300)
		Input.action_release("move_left")
		up = up and await until(func() -> bool: return _tile().y < ledge[1] and _player().is_on_floor(), 300)
		check("around the ledge at %d (%.0f, %.0f)" % [ledge[1], _tile().x, _tile().y], up)
		_let_go()
	# each stretch on its own: it's the walls that matter, not one long climb
	for stretch: Array in [[78.5, 30.0, 17.9, "right"], [97.0, 24.0, 20.9, "left"]]:
		await _put(stretch[0], stretch[1])
		Input.action_press("move_" + stretch[3])
		Input.action_press("move_up")
		up = await until(func() -> bool: return _tile().y < stretch[2], 700)
		check("the needle from %d up to %d" % [stretch[1], stretch[2]], up)
		_let_go()
	await _put(81.0, 18.0)
	await _jump_around("right", 100)
	check("and you're on top, where the ink dash is", _tile().y < TOP)
	await _put(48.5, 57.0)
	Input.action_press("move_up")
	Input.action_press("jump")
	await until(func() -> bool: return _player().state == Player.State.CEILING, 60)
	Input.action_release("jump")
	await tap("arm_1")
	await frames(20)
	Input.action_press("move_right")
	var across := await until(func() -> bool: return _tile().x > 54.0 and _tile().y < 56.0, 700)
	check("under the arch you crawl along the ceiling (%.0f, %.0f)" % [_tile().x, _tile().y], across and _player().health == _player().max_health)
	_let_go()


# ---------------------------------------------------------------- what takes an ability

## From the needle to the islands on both sides.
func _islands() -> void:
	print("  -- the islands --")
	for way: Array in [["right", 91.0, 113.0, "east"], ["left", 84.0, 62.0, "west"]]:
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
	check("even the ink dash doesn't get you to the shelf (%.1f tiles short)" % await _cross("left", 41.0, 11.0, ["dash"]), _best.x > 0.5)
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.FLOAT])
	check("floating does (%.1f)" % await _cross("left", 41.0, 11.0, ["float"]), _best.x <= 0.0)
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
	check("...or the dash straight up from the cliff's edge", await _dash_up(11.3, 27.0, 13.0, "left"))
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	var highest := INF
	for x: float in [4.0, 6.0, 9.0, 11.0]:
		await _put(x, 26.0 if x < 10.0 else 27.0)
		Input.action_press("move_up")
		Input.action_press("jump")
		for i in 90:
			if i in [30, 45, 60, 75]:
				await tap("arm_1")
			await get_tree().physics_frame
			highest = minf(highest, _tile().y)
		_let_go()
	check("with neither you can't get up there from below (%.1f)" % highest, highest > 16.5)


## Closed off. Only for those who can squeeze.
func _nook() -> void:
	print("  -- the nook --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING])
	await _put(97.5, 38.0)
	await tap("move_up")
	await frames(60)
	check("a hole you can't fit through", not _player().is_hidden() and _tile().x > 94.0)
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.SQUEEZE])
	await _put(97.5, 38.0)
	await tap("move_up")
	await frames(120)
	check("squeeze, and you're in the nook (%.0f, %.0f)" % [_tile().x, _tile().y], _tile().x > 83.0 and _tile().x < 91.0 and _tile().y > 31.0 and _tile().y < 37.5)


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
	for way: Array in [["NeedleWall", 76.5, 57.0, "PearlsInTheNeedle"], ["TrenchWall", 110.0, 64.0, "ScrapInTheTrench"],
			["HoneycombWall", -127.0, 57.0, "PearlsInTheHoneycomb"], ["CliffWall", -32.0, 57.0, "PearlsInTheCliff"]]:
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
	await _put(4.8, 37.0)
	await hold("move_left", 330)
	check("out of the cave and to the left you're in the other half (%.0f, %.0f)" % [_tile().x, _tile().y], _tile().x < -19.0 and _tile().y > 45.0)
	# up between the two pillars, on the left one
	await _put(-73.0, 57.0)
	Input.action_press("move_right")
	Input.action_press("move_up")
	Input.action_press("jump")
	await frames(20)
	Input.action_release("jump")
	await _put(-71.6, 48.0)
	Input.action_press("move_right")
	Input.action_press("move_up")
	var up := await until(func() -> bool: return _tile().y < 22.0 and _player().is_on_floor(), 900)
	check("the right pillar, up to 22", up)
	_let_go()
	await _put(-70.0, 22.0)
	Input.action_press("move_left")
	Input.action_press("jump")
	await frames(24)
	Input.action_release("jump")
	Input.action_press("move_up")
	up = await until(func() -> bool: return _tile().y < TOP and _player().is_on_floor(), 900)
	check("over to the left one, and you're on top (%.0f, %.0f)" % [_tile().x, _tile().y], up)
	_let_go()
	await _put(-66.0, 57.0)
	await hold("move_left", 400)
	check("or walk right through below (%.0f)" % _tile().x, _tile().x < -84.0)
	# through the honeycomb: in at the bottom right, out at the left and at the top
	await _put(-124.0, 57.0)
	await hold("move_left", 60)
	Input.action_press("move_left")
	Input.action_press("move_up")
	Input.action_press("jump")
	await frames(20)
	Input.action_release("jump")
	var out := false
	for i in 1500:
		await get_tree().physics_frame
		_press("jump", _player().is_on_wall() and _player().is_on_floor())
		if _tile().x < -147.0:
			out = true
			break
	check("through the honeycomb to the shore (%.0f, %.0f)" % [_tile().x, _tile().y], out)
	_let_go()
	await _put(-143.2, 44.0)
	Input.action_press("jump")
	Input.action_press("move_up")
	await frames(22)
	Input.action_press("move_right")
	up = await until(func() -> bool: return _tile().y < 30.0, 700)
	check("or out at its top (%.0f, %.0f)" % [_tile().x, _tile().y], up)
	_let_go()
	var tunnel := _level().get_node("HoneycombInside") as Node2D
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.SQUEEZE])
	await _put(-137.0, 44.0)
	await tap("move_up")
	await frames(120)
	check("squeeze into the closed-off chamber", _player().global_position.distance_to(tunnel.global_position) < 80.0)
	# the island and the shelf
	for way: Array in [["the island", -81.0, -104.0, ["dash"], ["float"]], ["the west shelf", -113.0, -144.0, [], ["float"]]]:
		_only([Abilities.TENTACLE, Abilities.WALL_CLING])
		check("%s is too far for a jump (%.1f tiles short)" % [way[0], await _cross("left", way[1], way[2], [])], _best.x > 0.5)
		_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
		var dashed := await _cross("left", way[1], way[2], ["dash"])
		check("...%s the ink dash (%.1f)" % ["but not for" if "dash" in way[3] else "and for", dashed], (dashed <= 0.0) == ("dash" in way[3]))
		_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.FLOAT])
		check("...but not for floating", await _cross("left", way[1], way[2], ["float"]) <= 0.0)
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
	check("the west shelf: also with the dash straight up from the lookout", await _dash_up(-155.6, 30.0, 12.6, "right"))
	# nor from above: the walls next to them can't be climbed
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
	for wall: Array in [["left", -173.0, 36.0], ["right", -11.5, 37.0], ["right", 172.0, 26.0]]:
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
		check("no way up the cliff at %d (%.0f)" % [wall[1], highest], highest > 12.0)


## Ways around the abilities that testers found.
func _no_ways_around() -> void:
	print("  -- no ways around --")
	_only([Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH])
	var held: Array[int] = []
	for x: int in [-150, -120, -81, -40, 10, 60, 86, 120, 160]:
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
		await _put(-147.0, 30.0)
		Input.action_press("jump")
		if try % 2 == 0:
			Input.action_press("move_left")
		await frames(16 + try * 4)
		Input.action_press("move_up")
		await tap("arm_1")
		await frames(20)
		hung += int(_tile().y < 24.5 or _player().state in [Player.State.HANG, Player.State.CEILING])
	_let_go()
	check("nothing hangs down from the west shelf to climb up by (%d)" % hung, hung == 0)
	var ray := (load("res://enemies/manta.tscn") as PackedScene).instantiate() as Manta
	ray.position = Vector2(-100, 29.5) * TILE
	_level().add_child(ray)
	await _put(-100.0, 27.0)
	var top := INF
	_player()._invuln_t = 60.0
	for i in 400:
		_player().global_position = Vector2(ray.global_position.x, ray.global_position.y - 170.0)
		_player().velocity = Vector2.ZERO
		if i % 100 == 0:
			ray.take_hit(1, Vector2.DOWN)
		await get_tree().physics_frame
		top = minf(top, ray.global_position.y / TILE)
	check("an angry manta is no lift to the island (row %.1f)" % top, top > 26.0)
	ray.free()
	_player()._invuln_t = 0.0
	await _put(-33.0, 57.0)
	Input.action_press("move_left")
	for i in 400:
		_press("jump", i % 45 > 24)
		await get_tree().physics_frame
		if _tile().x < -47.0:
			break
	_let_go()
	check("along the sea floor below the platform (%.0f, %.0f)" % [_tile().x, _tile().y], _tile().x < -47.0)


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
		coral.position = ground.position + Vector2(-190, -900)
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
	for y in range(2, 60):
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
