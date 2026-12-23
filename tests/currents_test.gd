extends TestCase
## Checks the streams (Current), the double jump and the fast fall in the room for them,
## and that nothing but a dive gets you through the strong ones. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/currents_test.tscn

const TILE := 32.0
const FLOOR := 17.0
const CROSSING_TIME := 240
const BOTTOM := 32.0  # of the shaft with the geyser
const EVERYTHING_ELSE: Array[StringName] = [Abilities.TENTACLE, Abilities.WALL_CLING, Abilities.DASH, Abilities.FLOAT, Abilities.DOUBLE_JUMP, Abilities.THIRD_ARM, Abilities.FOURTH_ARM]

var room: Level
var me: Player


func _ready() -> void:
	get_tree().current_scene = null
	Game.new_game()
	await frames(20)
	Game._go("res://tests/current_room.tscn", "GateBack")
	await frames(40)
	room = get_tree().current_scene as Level
	me = room.player
	await _double_jump()
	await _fast_fall()
	await _gentle()
	await _geyser()
	await _updraft()
	await _crossing()
	await _things()
	finish()


func _double_jump() -> void:
	print("  -- double jump --")
	_only([Abilities.TENTACLE])
	var single := await _jump_height(false)
	check("without it, jump does nothing in mid-water", absf(await _jump_height(true) - single) < 2.0)
	_only([Abilities.TENTACLE, Abilities.DOUBLE_JUMP])
	var twice := await _jump_height(true)
	check("with it you get %.1f tiles up instead of %.1f" % [twice / TILE, single / TILE], twice > single * 1.6 and twice < 8.0 * TILE)
	await _put(5.0, FLOOR)
	Input.action_press("jump")
	await frames(30)
	Input.action_release("jump")
	await tap("jump")
	check("it works once...", me.velocity.y < -100.0)
	await until(func() -> bool: return me.velocity.y > 20.0, 120)
	await tap("jump")
	check("...not twice", me.velocity.y > 0.0)
	await until(func() -> bool: return me.is_on_floor(), 200)
	await frames(5)
	await _put(5.0, FLOOR - 1.0)
	await until(func() -> bool: return me._about_to_land(), 60)
	await tap("jump")
	check("just before you land, the jump waits for the ground", me._can_double_jump)
	await frames(150)  # (it does jump then)


func _fast_fall() -> void:
	print("  -- fast fall --")
	_only([Abilities.TENTACLE])
	var slow := await _fall_time("move_down")
	_only([Abilities.TENTACLE, Abilities.FAST_FALL])
	var normal := await _fall_time("")
	var fast := await _fall_time("move_down")
	check("hold down and you're down in %.2f s instead of %.2f" % [fast, normal], fast < normal * 0.65)
	check("...if you can (%.2f)" % slow, absf(slow - normal) < 0.05)
	await _put(5.0, FLOOR - 12.0)
	Input.action_press("move_down")
	await frames(25)
	check("let go...", me.velocity.y > 500.0)
	Input.action_release("move_down")
	await frames(20)
	check("...and the water slows you down again", me.velocity.y < 320.0 and not me.is_on_floor())


func _gentle() -> void:
	print("  -- gentle streams --")
	_only([Abilities.TENTACLE])
	await _put(37.0, FLOOR)
	await frames(60)
	check("a headwind pushes you back a little", me.global_position.x < 36.5 * TILE and me.is_on_floor())
	await _put(31.0, FLOOR)
	Input.action_press("move_right")
	var got_there := await until(func() -> bool: return me.global_position.x > 38.5 * TILE, 400)
	Input.action_release("move_right")
	check("...but you can walk against it", got_there)
	(room.get_node("Tailwind") as Current).speed = 0.0
	check("the spikes are too far for a jump", not await _over_the_spikes())
	(room.get_node("Tailwind") as Current).speed = 170.0
	check("...unless the stream carries you", await _over_the_spikes())


## Somebody who can do everything else, trying everything they can think of.
func _geyser() -> void:
	print("  -- a strong current --")
	_only(EVERYTHING_ELSE)
	for plan: String in ["sink", "hold down", "dash", "long dash", "wall left", "wall right", "arms"]:
		var deep := await _down_the_shaft(plan)
		check("no way down with: %s (%.1f of 10 tiles)" % [plan, deep], deep < 7.0)
	_only([Abilities.TENTACLE, Abilities.FAST_FALL])
	var all_the_way := await _down_the_shaft("hold down")
	check("diving gets you down (%.1f)" % all_the_way, all_the_way > 13.0)
	Input.action_press("move_right")
	Input.action_press("move_down")
	var out := await until(func() -> bool: return me.global_position.x > 68.0 * TILE, 200)
	Input.action_release("move_down")
	Input.action_release("move_right")
	check("...and into the cave", out)
	await _put(64.0, BOTTOM)
	var up := await until(func() -> bool: return me.global_position.y < FLOOR * TILE, 400)
	check("it carries you back up", up)
	await frames(240)
	var ys: Array[float] = []
	for i in 120:
		ys.append(me.global_position.y)
		await get_tree().physics_frame
	check("up there you come to rest, without bobbing (%.1f px)" % (ys.max() - ys.min()), ys.max() - ys.min() < 2.0 and ys.max() < FLOOR * TILE)
	Input.action_press("move_left")
	var on_land := await until(func() -> bool: return me.is_on_floor() and me.global_position.x < 62.0 * TILE, 200)
	Input.action_release("move_left")
	check("...and out", on_land)


func _updraft() -> void:
	print("  -- an updraft --")
	_only([Abilities.TENTACLE])
	await _put(81.0, FLOOR - 6.0)
	await frames(180)
	check("you sink through a weak one", me.global_position.y > (FLOOR - 5.0) * TILE)
	_only([Abilities.TENTACLE, Abilities.FLOAT])
	await _put(81.0, FLOOR)
	Input.action_press("jump")
	var up := await until(func() -> bool: return me.global_position.y < (FLOOR - 11.0) * TILE, 500)
	Input.action_press("move_right")
	await until(func() -> bool: return me.global_position.x > 85.0 * TILE, 200)
	Input.action_release("jump")
	Input.action_release("move_right")
	var there := await until(func() -> bool: return me.is_on_floor(), 200)
	check("floating, it carries you up to the ledge", up and there and me.global_position.y < (FLOOR - 9.0) * TILE)


func _crossing() -> void:
	print("  -- a stream across --")
	_only(EVERYTHING_ELSE)
	for plan: String in ["sink", "hold down", "dash", "long dash", "arms"]:
		check("you're swept past the hole with: %s" % plan, not await _into_the_hole(plan))
	_only([Abilities.TENTACLE, Abilities.FAST_FALL])
	check("diving gets you in", await _into_the_hole("hold down"))
	_only([Abilities.TENTACLE])
	await _put(110.0, FLOOR + 6.9)
	await until(func() -> bool: return me.global_position.y < (FLOOR - 0.7) * TILE, 500)
	Input.action_press("move_left")
	var back := await until(func() -> bool: return me.is_on_floor() and me.global_position.x < 117.0 * TILE, 200)
	Input.action_release("move_left")
	check("whoever gets swept past is carried back up", back)


func _things() -> void:
	print("  -- things in it --")
	await _put(5.0, FLOOR)
	var pebble := (load("res://world/pebble.tscn") as PackedScene).instantiate() as Pebble
	pebble.position = Vector2(64.0, BOTTOM - 1.0) * TILE
	room.add_child(pebble)
	var slug := (load("res://tests/dummies/small.tscn") as PackedScene).instantiate() as Creature
	slug.position = Vector2(65.0, BOTTOM - 1.0) * TILE
	room.add_child(slug)
	var up := [false, false]
	await until(func() -> bool:
		up[0] = up[0] or pebble.global_position.y < (FLOOR + 2.0) * TILE
		up[1] = up[1] or slug.global_position.y < (FLOOR + 2.0) * TILE
		return up[0] and up[1], 500)
	check("pebbles are carried along", up[0])
	check("...and creatures", up[1])
	check("away from any stream the water's still", Current.at(Vector2(5.0, FLOOR - 1.0) * TILE) == Vector2.ZERO)


# ---------------------------------------------------------------- helpers

func _jump_height(again: bool) -> float:
	await _put(5.0, FLOOR)
	var from := me.global_position.y
	var top := [from]
	Input.action_press("jump")
	for i in 150:
		if again and i == 36:
			Input.action_release("jump")
		if again and i == 37:
			Input.action_press("jump")
		await get_tree().physics_frame
		top[0] = minf(top[0], me.global_position.y)
	Input.action_release("jump")
	await frames(60)
	return from - float(top[0])


func _fall_time(key: String) -> float:
	await _put(5.0, FLOOR - 12.0)
	if key != "":
		Input.action_press(key)
	var n := 0
	while not me.is_on_floor() and n < 300:
		await get_tree().physics_frame
		n += 1
	if key != "":
		Input.action_release(key)
	return n / 60.0


func _over_the_spikes() -> bool:
	await _put(40.0, FLOOR)
	var health := me.health
	Input.action_press("move_right")
	await frames(6)
	Input.action_press("jump")
	var over := await until(func() -> bool: return me.is_on_floor() and me.global_position.x > 50.5 * TILE or me.health < health, 300)
	Input.action_release("jump")
	Input.action_release("move_right")
	var fine := over and me.health == health
	await frames(90)
	return fine


## Jumps in from the edge and tries something for five seconds. How deep it got, in tiles.
func _down_the_shaft(plan: String) -> float:
	var deepest := 0.0
	for start: Vector2 in [Vector2(63.0 if plan != "wall right" else 65.0, FLOOR - 4.0), Vector2(61.4, FLOOR), Vector2(66.6, FLOOR)]:
		await _put(start.x, start.y)
		if start.y == FLOOR:
			await hold("move_right" if start.x < 64.0 else "move_left", 14)  # walking in from the side
		deepest = maxf(deepest, await _try(plan, 200, _back_over_the_shaft))
	return deepest / TILE - FLOOR


## Thrown out again: back in.
func _back_over_the_shaft() -> bool:
	if me.global_position.y < (FLOOR - 0.7) * TILE and absf(me.global_position.x - 64.0 * TILE) > 1.6 * TILE:
		me.global_position = Vector2(64.0, FLOOR - 2.0) * TILE
		me.velocity = Vector2.ZERO
	return false


func _into_the_hole(plan: String) -> bool:
	await _put(98.6, FLOOR - 3.0)
	return await _try(plan, CROSSING_TIME, func() -> bool: return me.global_position.y > (FLOOR + 8.0) * TILE and me.global_position.x < 101.0 * TILE) > (FLOOR + 8.0) * TILE


## How far down it got.
func _try(plan: String, time: int, done: Callable) -> float:
	var deepest := 0.0
	me.add_ink(100.0)
	Input.action_press("move_down")
	if plan in ["wall left", "arms"] or time == CROSSING_TIME:
		Input.action_press("move_left")
	elif plan == "wall right":
		Input.action_press("move_right")
	for i in time:
		match plan:
			"dash" when i % 30 == 5: Input.action_press("dash")
			"dash" when i % 30 == 8: Input.action_release("dash")
			"long dash" when i % 90 == 5:
				me.add_ink(100.0)
				Input.action_press("dash")
			"long dash" when i % 90 == 80: Input.action_release("dash")
			"arms" when i % 12 == 0: Input.action_press("arm_%d" % (1 + i / 12 % 4))
			"arms" when i % 12 == 3: Input.action_release("arm_%d" % (1 + i / 12 % 4))
		if plan == "sink":
			Input.action_release("move_down")
		await get_tree().physics_frame
		deepest = maxf(deepest, me.global_position.y)
		if done.call():
			break
	for key: String in ["move_down", "move_left", "move_right", "dash", "arm_1", "arm_2", "arm_3", "arm_4"]:
		Input.action_release(key)
	return deepest


func _only(what: Array[StringName]) -> void:
	for ability in Unlocks.all():
		Game.set_unlocked(ability, ability in what)


func _put(x: float, floor_y: float) -> void:
	me.tentacles.cancel()
	me.grips.let_go()
	me.state = Player.State.NORMAL
	me.global_position = Vector2(x, floor_y) * TILE - Vector2(0, 20.5)
	me.velocity = Vector2.ZERO
	me._flow = Vector2.ZERO
	me._dash_rest = Vector2.ZERO
	me._fall_t = 0.0
	me._refresh_air_moves()
	me.heal(me.max_health)
	await frames(2)
