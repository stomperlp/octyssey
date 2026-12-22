extends TestCase
## Plays through Mother's Cave with real key presses, with nothing but what a new game
## starts with, and checks that what should stop you does. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/mother_test.tscn

const CAVE := "res://levels/mothers_cave.tscn"
const TILE := 32.0
const TOP := 12  # rows of the map above row 0


func _ready() -> void:
	get_tree().current_scene = null
	Input.action_press("move_right")  # still held from the menu
	Game.new_game()
	await frames(60)
	await _the_nest()
	await _jumping()
	await _guppies()
	await _weak_walls()
	await _rings()
	await _suckers()
	await _the_secret()
	await _the_way_out()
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
	await _walk_to(20.5)
	await _jump_to(25.0, 4)
	check("a tap gets you onto the small block", _row() < 29.0 and _col() > 21.5)
	await _walk_to(25.5)
	await _walk_to(29.7)
	await _jump_to(32.0, 6)
	check("...but not over the big one", _row() > 28.0 and _col() < 31.0)
	await _walk_to(28.0)
	await _jump_to(32.3, 60)
	check("holding jump does", _row() < 26.0 and _col() > 30.5)
	await _walk_to(42.4)
	await _jump_to(47.5, 60)
	await _walk_to(52.6)
	await _jump_to(60.0, 60)
	check("two jumps over the spikes, unhurt", _col() > 59.0 and _player().health == _player().max_health)
	await _walk_to(61.0)
	await tap("move_up")
	await frames(10)
	check("the first save hole", Game.rest_gate == "SaveStart" and Game.rest_level == CAVE)
	check("...has no words on it", not "Rest" in (_spot("SaveStart") as Spot)._prompt.text)


func _guppies() -> void:
	var guppies := get_tree().current_scene.find_children("Guppy*", "Crawler", true, false)
	check("guppies are small enough to eat right away (%d)" % guppies.size(), guppies.size() == 5 and guppies.all(func(g: Crawler) -> bool: return g.health <= Game.eat_threshold))
	var guppy := guppies[0] as Crawler
	_player().global_position = guppy.global_position
	await until(func() -> bool: return _player().health < _player().max_health, 60)
	check("touching one hurts", _player().health == _player().max_health - 1)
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
		if _player()._arms[0].state == Player.Tentacle.HOLD:
			await until(func() -> bool: return _player()._arms[0].state != Player.Tentacle.HOLD, 120)
	check("eating one heals", not is_instance_valid(guppy) and _player().health == hurt + 1)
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
	check("a pebble does", not _level().has_node("WeakWall1"))
	await _walk_to(108.4)
	check("...and there's another one", _col() < 109.0)
	await _throw_at("WeakWall2", 101.5, 106.5)
	check("that one too", not _level().has_node("WeakWall2"))
	await _walk_to(113.0)
	await tap("move_up")
	await frames(10)
	check("the second save hole", Game.rest_gate == "SaveRings")


## Picks up a pebble to the right of `from` and throws it at the wall from `at`.
func _throw_at(wall: String, from: float, at: float, way := "move_right") -> void:
	for i in 6:
		if not _level().has_node(wall):
			return
		await _walk_to(from)
		Input.action_press("move_right")
		await tap("arm_1")
		await frames(12)
		Input.action_release("move_right")
		if _player().grabbed_by(0) == null:
			continue
		await _walk_to(at)
		Input.action_press(way)
		await frames(2)
		await tap("arm_1")
		Input.action_release(way)
		await until(func() -> bool: return not _level().has_node(wall), 90)


func _the_secret() -> void:
	var cover := _level().get_node("SecretCover") as CanvasItem
	check("a secret hides across the shaft", cover.visible and Game.pearls == 0)
	await _throw_at("SecretWall", 164.9, 163.4, "move_left")
	check("a pebble from the save hole opens it", not _level().has_node("SecretWall"))
	await frames(60)
	check("...and shows what's inside", cover.modulate.a < 0.05)
	await _walk_to(162.8)
	Input.action_press("move_left")
	await hold("jump", 30)
	Input.action_press("move_up")
	await until(func() -> bool: return _col() < 153.5, 300)
	Input.action_release("move_up")
	Input.action_release("move_left")
	await frames(20)
	check("30 pearls", Game.pearls == 30 and not _level().has_node("SecretPearls"))
	await _walk_to(157.4)
	Input.action_press("move_right")
	Input.action_press("jump")
	await frames(30)
	Input.action_release("jump")
	Input.action_press("move_up")
	await until(func() -> bool: return _col() > 162.5 and _player().is_on_floor(), 300)
	Input.action_release("move_up")
	Input.action_release("move_right")
	await _walk_to(165.0)
	check("and back again", _row() < 4.0 and _col() > 164.0)


func _rings() -> void:
	var health := _player().health
	await _walk_to(116.0)
	await _jump_to(128.5, 60)
	check("the pit is too wide to jump", _player().health == health - 1)
	await frames(60)
	check("...and you're back on this side", _col() < 118.0)
	await _walk_to(114.0)
	check("one ring: swing across", await _swing(116.4, 128.0))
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
		var ahead := hook != null and _player()._is_hook(hook) and hook.global_position.x > _player().global_position.x + 8.0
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


func _suckers() -> void:
	# Before: no way up
	_player().global_position = Vector2(160.0 * TILE, _y(18) - 20.5)
	await frames(10)
	Game.set_unlocked(Abilities.WALL_CLING, false)  # (the last swing can end right in it)
	await frames(60)
	var highest := _row()
	Input.action_press("move_right")
	Input.action_press("move_up")
	for i in 24:
		if i % 4 == 0:
			await hold("jump", 20)
		await tap("arm_%d" % (i % 2 + 1))
		await frames(12)
		highest = minf(highest, _row())
	Input.action_release("move_up")
	Input.action_release("move_right")
	check("without suckers there's no way up (%.1f tiles)" % (17.4 - highest), highest > 12.0 and _player().busy_arms() == 0)
	await _walk_to(155.5)
	await frames(20)
	check("there they are", Game.has(Abilities.WALL_CLING))
	check("...without a word", _level().hud._note.modulate.a == 0.0)
	await _walk_to(161.2)
	Input.action_press("move_right")
	await tap("jump")
	await frames(20)
	check("into the wall: stuck to it", _player().state == Player.State.CLING)
	Input.action_press("move_up")
	await until(func() -> bool: return _row() < 4.0 and _player().is_on_floor(), 400)
	Input.action_release("move_up")
	Input.action_release("move_right")
	check("...and up the shaft", _row() < 4.0 and _col() > 161.5)
	await _walk_to(165.0)
	await tap("move_up")
	await frames(10)
	check("the third save hole", Game.rest_gate == "SaveTop")


func _the_way_out() -> void:
	var health := _player().health
	await _walk_to(166.4)
	Input.action_press("move_up")
	await hold("jump", 20)
	await frames(10)
	check("up to the ceiling: stuck to it", _player().state == Player.State.CEILING)
	Input.action_press("move_right")
	await until(func() -> bool: return _col() > 182.2, 500)
	Input.action_release("move_right")
	Input.action_release("move_up")
	await frames(2)
	await tap("jump")
	await frames(60)
	check("along the ceiling over the spikes", _player().health == health and _col() > 181.5 and _row() < 4.0)
	await _walk_to(188.3)
	Input.action_press("move_right")
	Input.action_press("move_up")
	await hold("jump", 30)
	await frames(60)
	check("suckers don't hold on slick walls", _row() > 1.0 and _player().state == Player.State.NORMAL)
	Input.action_release("move_up")
	await tap("arm_1")
	await frames(25)
	await tap("arm_2")
	await frames(25)
	Input.action_press("move_up")
	await until(func() -> bool: return _row() < -3.0 and _player().is_on_floor(), 500)
	Input.action_release("move_up")
	Input.action_release("move_right")
	check("two arms do", _row() < -3.0 and _col() > 188.5)
	_player()._invuln_t = 20.0
	await _walk_to(200.0)
	await tap("move_up")
	await frames(60)
	check("and out", _path() == "res://levels/reef.tscn")
	check("...with what you've learned", Game.has(Abilities.WALL_CLING) and Game.arm_count() == 2)


# ---------------------------------------------------------------- helpers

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
