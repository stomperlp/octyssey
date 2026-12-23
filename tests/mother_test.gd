extends TestCase
## Plays through Mother's Cave with real key presses, with nothing but what a new game
## starts with, and checks that what should stop you does. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/mother_test.tscn

const CAVE := "res://levels/mothers_cave.tscn"
const TILE := 32.0
const TOP := 24  # rows of the map above row 0


func _ready() -> void:
	get_tree().current_scene = null
	Input.action_press("move_right")  # still held from the menu
	Game.new_game()
	await frames(60)
	await _the_nest()
	await _jumping()
	await _around_corners()
	await _guppies()
	await _weak_walls()
	await _rings()
	await _the_shaft()
	await _the_secret()
	await _the_way_out()
	await _the_bench()
	await _brick_wall()
	await _first_enemies()
	finish()


func _the_nest() -> void:
	check("a new game starts in Mother's Cave", _path() == CAVE)
	check("...with two bare arms and nothing else", Game.arm_count() == 2 and Game.has(Abilities.TENTACLE) and Unlocks.all().filter(Game.has).size() == 1
		and Game.loadout.all(func(t: StringName) -> bool: return t == Tools.NONE))
	check("...only those two are shown", _level().hud._arm_slots.filter(func(s: ArmSlot) -> bool: return s.visible).size() == 2)
	await frames(120)
	check("a key you still hold doesn't bring you out", _player().hole() == _level().starts_in)
	Input.action_release("move_right")
	for action: String in ["jump", "arm_1", "arm_2", "dash", "heal"]:
		await tap(action)
		await frames(10)
	check("neither do jump and the others", _player().hole() == _level().starts_in)
	await frames(300)
	check("you look out of a hole for as long as you like", _player().hole() == _level().starts_in and not _player().visual.visible)
	await tap("move_right")
	await frames(90)
	check("a direction brings you out", _player().state == Player.State.NORMAL and _player().visual.visible and _player().is_on_floor())
	_player().global_position = _level().starts_in.global_position + Vector2(0, 20)
	await tap("move_up")
	await frames(20)
	check("...but you can't go back in", _player().hole() == null)
	await tap("arm_3")
	await tap("arm_4")
	check("the other arms do nothing", _player().busy_arms() == 0 and not _player()._arms[2].line.visible)


func _jumping() -> void:
	check("you hatch with one of three masks and 60 ink", _player().max_health == 3 and _player().health == 1 and _player().ink == 60.0)
	check("...and see the key for healing", _level().hud._heal_key.visible)
	Input.action_press("heal")
	await frames(240)
	Input.action_release("heal")
	check("that heals you exactly once", _player().health == 2 and is_equal_approx(_player().ink, 10.0) and not _level().hud._heal_key.visible)
	await _walk_to(20.5)
	await _jump_to(25.0, 4)
	check("a tap gets you onto the small block", _row() < 29.0 and _col() > 21.5)
	await _walk_to(25.5)
	await _walk_to(28.7)
	await _jump_to(31.0, 6)
	check("...but not over the big one", _row() > 28.0 and _col() < 30.0)
	await _walk_to(27.0)
	await _jump_to(31.3, 60)
	check("holding jump does", _row() < 26.0 and _col() > 29.5)
	await _walk_to(42.4)
	await _jump_to(47.5, 60)
	await _walk_to(50.6)
	await _pull_in()
	check("a tentacle picks up the scrap metal between the pebbles", Game.material(Materials.SCRAP) == 1 and _player().grabbed_by(0) == null)
	await _walk_to(52.6)
	await _jump_to(60.0, 60)
	check("two jumps over the spikes, unhurt", _col() > 59.0 and _player().health == 2)
	check("one place to rest, near the end", _level().find_children("*", "SavePoint", true, false).size() == 1)


## What you carry comes along: up a wall you push it against, over the edge, and down again.
func _around_corners() -> void:
	for kind: String in ["pebble", "rock"]:
		var behind := 0
		var lost := 0
		for side: float in [-1.0, 1.0]:
			_player().global_position = Vector2((31.5 + side * 2.0) * TILE, _y(30) - 20.5)
			_player().velocity = Vector2.ZERO
			await frames(5)
			var rock := (load("res://world/%s.tscn" % kind) as PackedScene).instantiate() as Pebble
			rock.position = _player().global_position
			_level().add_child(rock)
			await frames(1)
			_player().carrying.attach(_player()._arms[0], rock)
			rock.grab()
			var way := "move_right" if side < 0.0 else "move_left"
			for i in 260:
				if i in [0, 130]:
					Input.action_press(way)
				if i in [30, 160]:
					Input.action_release(way)
					Input.action_press("jump")
				if i in [75, 205]:
					Input.action_release("jump")
				await frames(1)
				behind += int(rock.global_position.distance_to(_player().global_position) > 75.0)
			Input.action_release(way)
			lost += int(_player().grabbed_by(0) != rock)
			if _player().grabbed_by(0) == rock:
				_player().carrying.release(_player()._arms[0])
			rock.queue_free()
			await frames(30)
		check("a %s you carry doesn't get stuck on corners (%d frames behind, %d lost)" % [kind, behind, lost], behind < 8 and lost == 0)
	_player().global_position = Vector2(60.0 * TILE, _y(30) - 20.5)
	await frames(20)


func _guppies() -> void:
	var guppies := get_tree().current_scene.find_children("Guppy*", "Creature", true, false)
	check("guppies are small enough to eat right away (%d)" % guppies.size(), guppies.size() == 5 and guppies.all(func(g: Creature) -> bool: return g.health <= Game.eat_threshold))
	var guppy := guppies[0] as Creature
	_player().global_position = guppy.global_position
	_player().health = 3
	await until(func() -> bool: return _player().health < 3, 60)
	check("touching one hurts", _player().health == 2)
	await frames(90)
	_player().global_position = Vector2(guppy._home.x - 60.0, _y(30) - 20.5)
	await frames(5)
	var hurt := _player().health
	_player()._invuln_t = 5.0
	for i in 40:
		if not is_instance_valid(guppy):
			break
		var to := guppy.global_position.x - _player().global_position.x
		var way := "move_up" if absf(to) < 30.0 else "move_right" if to > 0.0 else "move_left"
		Input.action_press(way)
		await tap("arm_1")
		Input.action_release(way)
		await frames(6)
		if _player()._arms[0].state == Arm.State.HOLD:
			await until(func() -> bool: return _player()._arms[0].state != Arm.State.HOLD, 120)
	check("eating one heals", not is_instance_valid(guppy) and _player().health == hurt + 1 and _player().ink > 0.0)
	_player()._invuln_t = 0.0

	# up the planks
	_player().global_position = Vector2(84.5 * TILE, _y(30) - 20.5)
	await frames(10)
	await _jump_to(84.5, 60)
	check("jump up through a plank", absf(_row() - 26.4) < 0.4)
	Input.action_press("move_down")
	await tap("jump")
	Input.action_release("move_down")
	await frames(60)
	check("...and drop down through it", absf(_row() - 29.4) < 0.4)
	await _jump_to(84.5, 60)
	await _jump_to(86.8, 60)
	await _walk_to(86.5)
	await _jump_to(84.8, 60)
	await _walk_to(85.2)
	await _jump_to(91.0, 60)
	check("up the planks to the next floor", _row() < 18.0 and _col() > 89.0)


func _weak_walls() -> void:
	await _walk_to(98.4)
	check("a wall blocks the way", _col() < 99.0 and _level().has_node("WeakWall1"))
	for i in 5:
		await tap("arm_1")
		await frames(15)
	check("a bare tentacle doesn't break it", _level().has_node("WeakWall1"))
	await _throw_at("WeakWall1", 91.6, 96.5)
	check("three pebbles do", not _level().has_node("WeakWall1"))
	# Healing works with something in your arm
	var pebble := _level().get_node("Pebbles/Pebble4") as Pebble
	_player().global_position = pebble.global_position + Vector2(-50, -14)
	await frames(20)
	Input.action_press("move_right")
	await tap("arm_1")
	await frames(12)
	Input.action_release("move_right")
	await frames(20)
	_player().health = 1
	_player().add_ink(100.0)
	Input.action_press("heal")
	await until(func() -> bool: return _player().health > 1, 180)
	Input.action_release("heal")
	check("healing works while you carry a pebble", _player().health == 2 and _player().grabbed_by(0) is Pebble)
	await tap("arm_1")
	await frames(60)
	await _walk_to(108.4)
	check("...and there's another one", _col() < 109.0)
	await _throw_at("WeakWall2", 101.5, 106.5)
	check("that one too", not _level().has_node("WeakWall2"))


## Throws pebbles at the wall from `at` until it's gone, picking up whichever is nearest
## of those from `from` on, up to the wall.
func _throw_at(wall: String, from: float, at: float, way := "move_right") -> void:
	for i in 12:
		if not _level().has_node(wall):
			return
		var end := _spot(wall).global_position.x / TILE if way == "move_right" else from + 6.0
		var near: Pebble = null
		for pebble: Pebble in get_tree().get_nodes_in_group("pebbles"):
			var x := pebble.global_position.x / TILE
			if x < from or x > end or absf(pebble.global_position.y - _player().global_position.y) > 40.0:
				continue
			if near == null or absf(x - _col()) < absf(near.global_position.x / TILE - _col()):
				near = pebble
		if near == null:
			return
		var side := 1.0 if near.global_position.x / TILE > from + 1.5 else -1.0
		await _walk_to(near.global_position.x / TILE - side * 1.2)
		var key := "move_right" if side > 0.0 else "move_left"
		Input.action_press(key)
		await tap("arm_1")
		await frames(12)
		Input.action_release(key)
		if _player().grabbed_by(0) == null:
			continue
		await _walk_to(at)
		Input.action_press(way)
		await frames(2)
		await tap("arm_1")
		Input.action_release(way)
		await frames(60)


func _the_secret() -> void:
	var cover := _level().get_node("SecretCover") as CanvasItem
	check("a secret hides across the shaft", cover.visible and Game.pearls == 0)
	await _throw_at("SecretWall", 164.9, 163.4, "move_left")
	check("pebbles from across the shaft open it (%d left)" % get_tree().get_nodes_in_group("pebbles").filter(func(p: Pebble) -> bool: return p.global_position.x > 162.5 * TILE and p.global_position.x < 169.0 * TILE and p.global_position.y < _y(5)).size(), not _level().has_node("SecretWall"))
	await frames(60)
	check("...and shows what's inside", cover.modulate.a < 0.05)
	await _walk_to(162.4)
	await _jump_to(156.0, 60)
	await _walk_to(153.0)
	await frames(20)
	check("walking over pearls does nothing", Game.pearls == 0)
	await _pull_in()
	check("30 pearls", Game.pearls == 30 and not _level().has_node("SecretPearls"))
	await _walk_to(157.4)
	await _jump_to(161.0, 60)
	if _row() > 4.0:  # came down on the plank below
		await _jump_to(163.0, 60)
	check("and back again", _row() < 4.0 and _col() > 162.0)


func _rings() -> void:
	_player().heal(3)
	var health := _player().health
	await _walk_to(116.0)
	await _jump_to(128.5, 60)
	check("the pit is too wide to jump, but nothing in it hurts", _row() > 20.0 and _player().health == health)
	await _walk_to(126.5)
	await _jump_to(130.0, 60)
	check("...you can't get up on the far side", _row() > 20.0 and _col() < 128.0)
	await _walk_to(120.8)
	await _jump_to(118.0, 60)
	await _jump_to(115.0, 60)
	check("...only back on this one", _row() < 18.0 and _col() < 117.0)
	await _walk_to(114.0)
	check("one ring: swing across", await _swing(116.4, 128.0))
	# Right at the edge, and then into the spikes
	_player().global_position = Vector2(133.9 * TILE, _y(18) - 20.5)
	await frames(20)
	Input.action_press("move_right")
	await until(func() -> bool: return _player().health < health, 120)
	Input.action_release("move_right")
	await frames(90)
	check("after spikes you come back well away from the edge (%.1f)" % _col(), _player().health == health - 1 and _col() < 133.4 and _player().is_on_floor())
	await _walk_to(131.0)
	check("a row of them: hand over hand", await _swing(133.4, 153.0))


## Run up, jump at `edge` and go on from one ring to the next, always with the other arm.
func _swing(edge: float, to: float) -> bool:
	var health := _player().health
	var arm := 0
	Input.action_press("move_right")
	await until(func() -> bool: return _col() > edge, 120)
	Input.action_press("jump")
	for i in 700:
		await frames(1)
		if i == 25:
			Input.action_release("jump")
		if _player().is_on_floor() and i > 20:
			break
		var hook := _player().marker.grab_target
		var ahead := hook != null and _player().tentacles.is_hook(hook) and hook.global_position.x > _player().global_position.x + 8.0
		if _player().state == Player.State.HANG and not ahead:
			await frames(6)
			await hold("jump", 25)
		elif ahead and i % 4 == 0 and _player().state in [Player.State.HANG, Player.State.NORMAL]:
			await tap("arm_%d" % (arm + 1))
			arm = 1 - arm
			await frames(8)
	Input.action_release("jump")
	Input.action_release("move_right")
	await frames(20)
	return _col() > to and _player().health == health


func _the_shaft() -> void:
	await _no_way_round_corners()
	check("nothing in here teaches you to climb", _level().find_children("*", "Pickup", true, false).is_empty() and not Game.has(Abilities.WALL_CLING))
	_player().global_position = Vector2(156.0 * TILE, _y(18) - 20.5)
	await frames(20)
	Input.action_press("move_up")
	for i in 6:
		await tap("arm_%d" % (i % 2 + 1))
		await frames(12)
	Input.action_release("move_up")
	await _walk_to(161.0)
	Input.action_press("move_right")
	await hold("jump", 20)
	await frames(10)
	check("walls and ceilings don't hold you", _player().state == Player.State.NORMAL and _player().busy_arms() == 0)
	Input.action_release("move_right")
	await frames(60)
	_player().global_position = Vector2(161.0 * TILE, _y(18) - 20.5)
	await frames(20)
	await _jump_to(161.0, 60)
	await _jump_to(158.9, 60)
	await _jump_to(161.0, 60)
	check("up the shaft on planks", absf(_row() - 7.4) < 0.4)
	await _jump_to(163.0, 60)
	check("...to the top", _row() < 4.0 and _col() > 161.9)


func _the_way_out() -> void:
	_player().heal(3)
	await _walk_to(164.5)
	check("a last row of rings", await _swing(167.4, 181.9))
	await _walk_to(185.5)
	await _jump_to(185.5, 60)
	await _jump_to(190.5, 60)
	check("onto the ledge at the end", _row() < -3.0 and _col() > 188.9)
	_player()._invuln_t = 20.0
	await _walk_to(199.0)
	await _jump_to(201.0, 60)
	await _jump_to(203.0, 60)
	await _jump_to(198.0, 60)
	check("no way out there: up, and back left", _path() == CAVE and _row() < -12.0 and _col() < 199.5)


func _the_bench() -> void:
	var bench := _level().get_node("Bench") as Bench
	check("the first piece of scrap was between the pebbles", Game.material(Materials.SCRAP) == 1 and not _level().has_node("Scrap1"))
	await _walk_to(190.6)
	Input.action_press("move_right")
	await tap("arm_1")
	await frames(12)
	Input.action_release("move_right")
	check("a rock for a hammer", _player().grabbed_by(0) is Pebble)
	# without all the metal: you can look, but not hit
	Game.gain_material(Materials.SCRAP, -1)
	await _walk_to(187.0)
	check("walking over scrap does nothing", Game.material(Materials.SCRAP) == 0)
	await _pull_in()
	check("the second piece lies in front of the bench", Game.material(Materials.SCRAP) == 1 and not _level().has_node("Scrap2"))
	await _walk_to(184.8)
	await tap("move_up")
	await frames(20)
	check("the bench shows what can be made", _menu() != null and get_tree().paused and _menu().rows.keys() == Recipes.INFO.keys())
	check("...the slash glows, and is picked already", _menu()._glow.visible and _menu()._at == 0)
	check("...with what it takes", _menu()._needs.get_child_count() == 2)
	await tap("arm_1")
	await frames(10)
	check("...but there's too little metal to start", _menu() != null and _forge() == null)
	await tap("ui_cancel")
	await frames(10)
	check("you can leave again", _menu() == null and not get_tree().paused and not Game.has(Tools.SLASH))
	Game.gain_material(Materials.SCRAP, 1)
	await tap("move_up")
	await frames(20)
	await tap("move_down")
	check("the better ones are out of reach for now", _menu()._at == 1 and not _menu()._can_make(&"slash_2"))
	await tap("move_up")
	await tap("jump")
	await frames(20)
	check("pick it, and you're hammering", _menu() == null and _forge() != null and get_tree().paused)
	await tap("arm_2")
	await frames(30)
	check("only the arm with the rock hits", _forge()._hits == 0)
	await _hammer(&"slash")
	check("a few hits make the slash", Game.has(Tools.SLASH) and _forge() == null and _menu() == null and not get_tree().paused)
	check("...out of both pieces", Game.material(Materials.SCRAP) == 0)
	check("...and it's in one arm, the other is still bare", Game.loadout.count(Tools.SLASH) == 1 and Game.loadout.find(Tools.SLASH) < 2)
	check("...which does 4 damage", _player().attack_damage == 4 and Unlocks.title(Tools.SLASH) == "Slash")
	await _better_slash(bench)


## With more scrap you make it better, at the same bench.
func _better_slash(bench: Bench) -> void:
	for step: Array in [[&"slash_2", 5, "Slash II"], [&"slash_3", 6, "Slash III"]]:
		Game.gain_material(Materials.SCRAP, Recipes.INFO[step[0]]["needs"][Materials.SCRAP])
		check("there's more to make", bench.on)
		await tap("move_up")
		await frames(20)
		check("the next one is picked already, and nothing glows any more", _menu()._all[_menu()._at].get_meta("what") == step[0] and not _menu()._glow.visible)
		await tap("jump")
		await frames(20)
		await _hammer(step[0])
		check("%s does %d damage" % [step[2], step[1]], _player().attack_damage == step[1] and Unlocks.title(Tools.SLASH) == step[2] and Game.material(Materials.SCRAP) == 0)
	check("...and then the bench is just a rock", not bench.on)
	Game.remember("level slash", 1)
	Game.unlocks_changed.emit()


func _hammer(what: StringName) -> void:
	for i in Recipes.INFO[what]["hits"] as int:
		await tap("arm_1")
		await frames(24)
	await frames(100)


func _brick_wall() -> void:
	await _walk_to(178.2)
	check("a brick wall is in the way", _level().has_node("BrickWall"))
	Input.action_press("move_left")
	await frames(20)
	for i in 4:
		await tap("arm_%d" % (Game.loadout.find(Tools.SLASH) + 1))
		await frames(30)
	Input.action_release("move_left")
	check("what you made breaks it", not _level().has_node("BrickWall"))
	await _walk_to(171.0)
	await tap("move_up")
	await frames(20)
	check("behind it is a place to rest", _player().hole() != null and Game.rest_gate == "SaveCave")
	await tap("move_left")
	await frames(20)
	check("...a big one: no squeezing needed", _player().hole() == null and not Game.has(Abilities.SQUEEZE))


func _first_enemies() -> void:
	_player().heal(3)
	var where := func(enemy: String) -> float: return _spot(enemy).global_position.x / TILE
	await frames(400)
	check("a slug, then a waddler and another slug, each in their own bit", where.call("Creatures/Slug1") > 147.5 and where.call("Creatures/Slug1") < 164.5
		and where.call("Creatures/Waddler1") > 126.5 and where.call("Creatures/Waddler1") < 146.5 and where.call("Creatures/Slug2") > 126.5 and where.call("Creatures/Slug2") < 146.5)
	_player()._invuln_t = 60.0
	for stop: Array in [[166.8, 163.2], [148.8, 145.0], [127.6, 123.8]]:
		await _walk_to(stop[0])
		await _jump_to(stop[1], 30)
	check("you can jump the steps between them", _col() < 124.6)
	await _walk_to(121.0)
	await tap("move_up")
	await frames(60)
	check("on to the way out", _path() == "res://levels/cave_exit.tscn")
	check("...with two arms, the slash and 30 pearls", Game.has(Tools.SLASH) and Unlocks.all().filter(Game.has).size() == 2 and Game.arm_count() == 2 and Game.pearls == 30)


# ---------------------------------------------------------------- helpers

## Takes what's at your feet, with whichever arm is free.
func _pull_in() -> void:
	Input.action_press("move_down")
	await frames(2)
	await tap("arm_%d" % (2 if _player().grabbed_by(0) != null else 1))
	Input.action_release("move_down")
	await frames(20)


func check(what: String, ok: bool) -> void:
	super("%s   [%.1f, %.1f]" % [what, _col(), _row()], ok)


func _walk_to(col: float) -> void:
	var goal := col * TILE
	var way := "move_right" if goal > _player().global_position.x else "move_left"
	Input.action_press(way)
	var side := signf(goal - _player().global_position.x)
	await until(func() -> bool: return (goal - _player().global_position.x) * side < 19.0, 420)
	Input.action_release(way)
	await frames(15)


## Jumps, holding the key for so many frames, and heads for this column.
func _jump_to(col: float, held: int) -> void:
	var goal := col * TILE
	Input.action_press("jump")
	for i in 200:
		if i == held:
			Input.action_release("jump")
		var to := goal - _player().global_position.x
		for way: String in ["move_left", "move_right"]:
			if absf(to) > 10.0 and (to > 0.0) == (way == "move_right"):
				Input.action_press(way)
			else:
				Input.action_release(way)
		await frames(1)
		if i > 8 and _player().is_on_floor():
			break
	for action: String in ["jump", "move_left", "move_right"]:
		Input.action_release(action)
	await frames(12)


func _y(row: int) -> float:
	return (row + TOP) * TILE


func _row() -> float:
	return _player().global_position.y / TILE - TOP


func _col() -> float:
	return _player().global_position.x / TILE


func _path() -> String:
	return get_tree().current_scene.scene_file_path


func _level() -> Level:
	return get_tree().current_scene as Level


func _player() -> Player:
	return _level().player


func _spot(spot: String) -> Node2D:
	return _level().get_node(spot)


func _menu() -> CraftMenu:
	for child in _level().get_children():
		if child is CraftMenu and not child.is_queued_for_deletion():
			return child
	return null


func _forge() -> Forge:
	for child in _level().get_children():
		if child is Forge and not child.is_queued_for_deletion():
			return child
	return null


## Arms planted on the ground carry you round its edges, but not onto a wall you can't hold.
func _no_way_round_corners() -> void:
	var me := _player()
	var was := me.global_position
	me.global_position = Vector2(90.4, 41.3) * TILE
	me.velocity = Vector2.ZERO
	await frames(30)
	for arm: String in ["arm_1", "arm_2"]:
		Input.action_press("move_down")
		await hold(arm, 3)
		Input.action_release("move_down")
		await frames(8)
	var planted := me.grips.arms.size()
	await hold("move_up", 20)
	Input.action_press("move_up")
	await hold("move_left", 60)
	Input.action_release("move_up")
	await frames(30)
	check("planted arms don't bring you onto a wall without the Suckers", planted > 0 and me.state not in [Player.State.CLING, Player.State.CEILING])
	me.grips.let_go()
	me.state = Player.State.NORMAL
	me.global_position = was
	me.velocity = Vector2.ZERO
	await frames(30)
