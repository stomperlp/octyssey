extends Node
## Automated playtest: loads the test room, presses buttons, and checks that each
## mechanic behaves. Run headless with:
##   godot --headless --path . res://tests/playtest.tscn

const TILE := 32

var level: Node2D
var player: Player
var failures := 0


func _ready() -> void:
	level = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(level)
	await _frames(30)
	player = _find_player()
	player.health = 99  # tests shouldn't die and reload the scene
	await _run()
	await _run_octopus()
	await _run_ink()
	await _run_dash_and_slap()
	await _run_steer_and_ledges()
	await _run_snacks_heal_cooldown()
	await _run_slick()
	await _run_boosts_and_pebbles()
	await _run_holds_spikes_waddler()
	await _run_weight_classes()
	await _run_two_tentacles()
	print("\n%s (%d failure%s)" % ["PASS" if failures == 0 else "FAIL", failures, "" if failures == 1 else "s"])
	get_tree().quit(1 if failures else 0)


func _run() -> void:
	# --- settings.cfg drives the controls
	_check("controls loaded from settings.cfg (jump = %s)" % Settings.keys_text("jump"), Settings.keys_text("jump") == "Space/Z")
	_check("every action has bindings", Settings.GAMEPLAY_ACTIONS.all(func(a): return InputMap.action_get_events(a).size() > 0))

	# --- spawn
	_check("player spawned and standing", player != null and player.is_on_floor())

	# --- run
	var x0 := player.global_position.x
	await _hold("move_right", 30)
	var dx := player.global_position.x - x0
	_check("runs right (moved %.0f px in 0.5 s)" % dx, dx > 100.0)
	await _frames(20)

	# --- full jump height (open space at column 13, away from low platforms)
	_teleport(Vector2(12 * TILE + 16, 23 * TILE - 21))
	await _frames(20)
	var floor_y := player.global_position.y
	var peak := floor_y
	Input.action_press("jump")
	for i in 40:
		await get_tree().physics_frame
		peak = minf(peak, player.global_position.y)
	Input.action_release("jump")
	await _frames(40)
	_check("full jump ~150 px (got %.0f)" % (floor_y - peak), absf(floor_y - peak - 150.0) < 30.0)

	# --- short hop
	peak = floor_y
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	for i in 40:
		await get_tree().physics_frame
		peak = minf(peak, player.global_position.y)
	_check("tap jump is a short hop (got %.0f)" % (floor_y - peak), floor_y - peak < 80.0)
	await _frames(30)

	# --- dash
	x0 = player.global_position.x
	Input.action_press("dash")
	await _frames(2)
	Input.action_release("dash")
	_check("dash state entered", player.state == Player.State.DASH)
	await _frames(16)
	dx = player.global_position.x - x0
	_check("dash covers distance (%.0f px)" % dx, dx > 90.0)
	await _frames(30)

	# --- wall cling in the shaft (right wall face is at x = 43 * TILE)
	player._invuln_t = 10.0  # the block-top crawler mustn't knock us off mid-climb
	_teleport(Vector2(43 * TILE - 12, 15 * TILE))
	await _hold("move_right", 10)
	_check("clings to wall", player.state == Player.State.CLING)
	Input.action_press("move_right")
	var y0 := player.global_position.y
	await _hold("move_up", 30)
	_check("climbs up (%.0f px)" % (y0 - player.global_position.y), y0 - player.global_position.y > 60.0)
	# climb to the top and pop onto the ledge; let go once we're over it
	Input.action_press("move_up")
	for i in 200:
		await get_tree().physics_frame
		if player.state == Player.State.NORMAL:
			break
	Input.action_release("move_up")
	Input.action_release("move_right")
	await _frames(60)
	_check("climbed onto the block top (y=%.0f, on floor=%s)" % [player.global_position.y, player.is_on_floor()],
		player.is_on_floor() and player.global_position.y < 6 * TILE)
	player._invuln_t = 0.0

	# --- wall jump
	_teleport(Vector2(43 * TILE - 12, 15 * TILE))
	await _hold("move_right", 10)
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	_check("wall jump leaps away (vx=%.0f)" % player.velocity.x, player.velocity.x < -100.0 and player.velocity.y < 0.0)
	await _frames(60)

	# --- cling off
	Game.toggle_ability("wall_cling")
	_teleport(Vector2(43 * TILE - 12, 15 * TILE))
	await _hold("move_right", 10)
	_check("no cling when ability is off", player.state != Player.State.CLING)
	Game.toggle_ability("wall_cling")
	await _frames(60)

	# --- attack an enemy
	_check("level crawlers exist", _find_crawler() != null)
	var crawler := await _spawn_test_crawler()
	if crawler:
		var hp := crawler.health
		_teleport(crawler.global_position + Vector2(-50, -9))
		player.facing = 1
		await _frames(2)
		Input.action_press("attack")
		await _frames(1)
		Input.action_release("attack")
		await _frames(5)
		_check("slash damages crawler (%d -> %d)" % [hp, crawler.health], crawler.health < hp)
		crawler.queue_free()
		await _frames(30)

	# --- spikes: fall into the pit
	_teleport(Vector2(5 * TILE, 22 * TILE - 21))
	await _frames(20)
	var safe := player.global_position
	var hp_before := player.health
	_teleport(Vector2(20 * TILE, 21 * TILE))
	player._invuln_t = 0.0
	await _frames(80)
	_check("spikes cost a mask (%d -> %d)" % [hp_before, player.health], player.health == hp_before - 1)
	player._invuln_t = 0.0
	_check("respawned on safe ground", player.global_position.distance_to(safe) < 200.0 and player.is_on_floor())

	# --- pogo off spikes
	_teleport(Vector2(20 * TILE, 22 * TILE))
	player.velocity = Vector2(0, 200)
	Input.action_press("move_down")
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	Input.action_release("move_down")
	var bounced := false
	for i in 10:
		await get_tree().physics_frame
		if player.velocity.y < -300.0:
			bounced = true
	_check("down-slash pogos off spikes", bounced)
	await _frames(60)

	# --- enemy contact damage
	crawler = await _spawn_test_crawler()
	if crawler:
		player._invuln_t = 0.0
		var h := player.health
		_teleport(crawler.global_position + Vector2(0, -9))
		await _frames(5)
		_check("touching an enemy hurts (%d -> %d)" % [h, player.health], player.health < h)
		crawler.queue_free()
		await _frames(60)


func _run_octopus() -> void:
	print("  -- octopus moves --")
	var ground_y := 23 * TILE - 21

	# --- watery sinking: a fall starts slow and builds up
	_teleport(Vector2(18 * TILE, 3 * TILE))  # open water above the spike pit
	var fy0 := player.global_position.y
	await _frames(15)
	var early_drop := player.global_position.y - fy0
	await _frames(45)
	var sink_speed := player.velocity.y
	_check("first quarter-second of a fall is gentle (%.0f px)" % early_drop, early_drop > 2.0 and early_drop < 25.0)
	_check("then settles into a steady sink (%.0f px/s)" % sink_speed, sink_speed > 300.0 and sink_speed <= player.max_fall_speed)
	await _frames(60)

	# --- 8-way dash
	_teleport(Vector2(12 * TILE + 16, ground_y))
	await _frames(20)
	var p0 := player.global_position
	Input.action_press("move_up")
	Input.action_press("dash")
	await _frames(2)
	Input.action_release("dash")
	await _frames(16)
	Input.action_release("move_up")
	_check("up-dash rises (%.0f px)" % (p0.y - player.global_position.y), p0.y - player.global_position.y > 80.0)
	await _frames(60)

	_teleport(Vector2(12 * TILE + 16, ground_y))
	await _frames(20)
	p0 = player.global_position
	Input.action_press("move_right")
	Input.action_press("move_up")
	Input.action_press("dash")
	await _frames(2)
	Input.action_release("dash")
	await _frames(16)
	Input.action_release("move_up")
	Input.action_release("move_right")
	var d := player.global_position - p0
	_check("diagonal dash goes up-right (%.0f, %.0f)" % [d.x, d.y], d.x > 50.0 and d.y < -50.0)
	await _frames(60)

	# --- ledge hang on the platform at row 19 (cols 7-11), standing at its right end
	_teleport(Vector2(12 * TILE - 12, 19 * TILE - 21))
	await _frames(15)
	_check("standing on the small platform", player.is_on_floor())
	Input.action_press("move_down")
	await _frames(3)
	_check("hold down at the edge: hangs off the side", player.state == Player.State.CLING and player.global_position.y > 19 * TILE)
	await _frames(25)
	Input.action_release("move_down")
	_check("keep holding down: wraps under onto the ceiling", player.state == Player.State.CEILING)
	var x1 := player.global_position.x
	Input.action_press("move_left")
	await _frames(20)
	_check("crawls along the ceiling (%.0f px)" % (x1 - player.global_position.x),
		player.state == Player.State.CEILING and x1 - player.global_position.x > 40.0)
	Input.action_press("move_up")
	var wrapped := false
	for i in 90:
		await get_tree().physics_frame
		if player.state == Player.State.CLING:
			wrapped = true
			break
	Input.action_release("move_left")
	_check("hold up at the ceiling's end: wraps up onto the side", wrapped)
	await _frames(40)
	Input.action_release("move_up")
	await _frames(20)
	_check("climbs up onto the platform top", player.is_on_floor() and player.global_position.y < 19 * TILE)

	# --- jump into a ceiling holding up, then tap down to drop
	_teleport(Vector2(9 * TILE + 16, ground_y))
	await _frames(15)
	Input.action_press("move_up")
	Input.action_press("jump")
	await _frames(30)
	Input.action_release("jump")
	Input.action_release("move_up")
	await _frames(5)
	_check("jump + hold up sticks to the ceiling", player.state == Player.State.CEILING)
	Input.action_press("move_down")
	await _frames(10)
	Input.action_release("move_down")
	await _frames(5)
	_check("pressing down does NOT let go of the ceiling", player.state == Player.State.CEILING)
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	await _frames(20)
	_check("jump lets go of the ceiling", player.state == Player.State.NORMAL)
	await _frames(30)

	# --- crawl the low ceiling over the spike strip (top right)
	_teleport(Vector2(49 * TILE, 6 * TILE - 21))
	player._invuln_t = 10.0
	await _frames(15)
	Input.action_press("move_up")
	Input.action_press("jump")
	await _frames(20)
	Input.action_release("jump")
	Input.action_release("move_up")
	Input.action_press("move_right")
	await _frames(220)
	Input.action_release("move_right")
	await _frames(40)
	_check("crossed the spike strip on the ceiling (x=%.0f)" % player.global_position.x,
		player.global_position.x > 66 * TILE and player.state == Player.State.NORMAL and player.is_on_floor())
	player._invuln_t = 0.0

	# --- tentacle grapple to a wall (shaft, right wall ~80 px away)
	_teleport(Vector2(40 * TILE + 16, 15 * TILE))
	player.facing = 1
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	var grappled := false
	var clung := false
	for i in 40:
		await get_tree().physics_frame
		if player.state == Player.State.GRAPPLE:
			grappled = true
		if player.state == Player.State.CLING:
			clung = true
			break
	_check("tentacle grapples to the wall", grappled)
	_check("arrives clinging to it", clung and player._wall_dir == 1)
	await _frames(30)

	# --- tentacle out of range does nothing
	_teleport(Vector2(12 * TILE + 16, ground_y))
	await _frames(15)
	player.facing = 1
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	await _frames(20)
	_check("tentacle with nothing in range just retracts", player.state == Player.State.NORMAL)


	# --- dash has a wind-up before it moves
	_teleport(Vector2(12 * TILE + 16, ground_y))
	await _frames(20)
	var wx := player.global_position.x
	player.facing = -1
	Input.action_press("dash")
	await _frames(3)
	Input.action_release("dash")
	_check("dash winds up first (moved %.0f px in 3 frames)" % absf(player.global_position.x - wx),
		player.state == Player.State.DASH and absf(player.global_position.x - wx) < 8.0)
	await _frames(40)

	# --- walk straight onto a wall (left border wall, start area)
	_teleport(Vector2(1 * TILE + 12, ground_y))
	await _frames(10)
	var y_w := player.global_position.y
	await _hold("move_left", 20)
	_check("walks onto a wall without jumping (rose %.0f px)" % (y_w - player.global_position.y),
		player.state == Player.State.CLING and y_w - player.global_position.y > 30.0)
	await _frames(5)

	# --- planks: chamber entrance, row 19 cols 46-48
	var plank_top := 19 * TILE
	_teleport(Vector2(46 * TILE + 16, ground_y))
	await _frames(10)
	Input.action_press("move_up")
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	Input.action_release("move_up")
	await _frames(20)
	_check("tentacle passes through planks", player.state == Player.State.NORMAL and player.is_on_floor())
	Input.action_press("jump")
	await _frames(45)
	Input.action_release("jump")
	await _frames(45)
	_check("jumps up through a plank and lands on it (y=%.0f)" % player.global_position.y,
		player.is_on_floor() and player.global_position.y < plank_top)
	Input.action_press("move_down")
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	Input.action_release("move_down")
	await _frames(60)
	_check("down + jump drops through the plank", player.is_on_floor() and player.global_position.y > plank_top + 20)

	# --- hooks: ring at col 48 row 15 is right above the plank's end
	_teleport(Vector2(48 * TILE + 16, plank_top - 21))
	await _frames(10)
	_check("standing on the entrance plank", player.is_on_floor())
	Input.action_press("move_up")
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	Input.action_release("move_up")
	var hung := false
	for i in 40:
		await get_tree().physics_frame
		if player.state == Player.State.HANG:
			hung = true
			break
	await _frames(10)
	_check("tentacle hooks the ring and hangs from it", hung and player.state == Player.State.HANG
		and absf(player.global_position.x - (48 * TILE + 16)) < 4.0)
	Input.action_press("move_right")
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	var chained := false
	for i in 40:
		await get_tree().physics_frame
		if player.state == Player.State.HANG and absf(player.global_position.x - (51 * TILE + 16)) < 6.0:
			chained = true
			break
	Input.action_release("move_right")
	_check("swings on to the next ring", chained)
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	_check("jump launches off the ring", player.state == Player.State.NORMAL and player.velocity.y < 0.0)
	await _frames(90)

	# --- two tentacles on two rings: hang in the middle, between them
	_teleport(Vector2(48 * TILE + 16, plank_top - 21))
	await _frames(int(player.tentacle_cooldown * 60.0) + 5)
	Input.action_press("move_up")
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	Input.action_release("move_up")
	await _frames(30)
	Input.action_press("move_right")
	Input.action_press("tentacle_2")
	await _frames(2)
	Input.action_release("tentacle_2")
	Input.action_release("move_right")
	await _frames(40)
	var mid := Vector2(49.5 * TILE + 16, 15 * TILE + 16)
	_check("both tentacles hooked: hang halfway between the rings (%.0f, %.0f) vs (%.0f, %.0f)" % [
		player.global_position.x, player.global_position.y, mid.x, mid.y],
		player.state == Player.State.HANG and player.global_position.distance_to(mid) < 8.0
		and player._arms[0].grappling and player._arms[1].grappling)
	# tentacle 1 lets go (and lashes out again): tentacle 2 takes the weight, you swing under its ring
	Game.toggle_ability("tentacle")  # so the re-throw fizzles and we only see the letting go
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	await _frames(int(player.action_buffer_time * 60.0) + 2)  # let the buffered press expire
	Game.toggle_ability("tentacle")
	var swung := false
	for i in 50:
		await get_tree().physics_frame
		if player.state == Player.State.HANG and absf(player.global_position.x - (51 * TILE + 16)) < 6.0:
			swung = true
			break
	_check("let go with one: swing over to hang from the other", swung and player._arms[1].grappling
		and not player._arms[0].grappling)
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	_check("jump lets go of everything", player.state == Player.State.NORMAL
		and player._arms.all(func(a): return not a.grappling))
	await _frames(90)

	# --- can't stand on a hook: fall straight through it
	_teleport(Vector2(54 * TILE + 16, 14 * TILE))
	await _frames(40)
	_check("hooks aren't solid (fell to y=%.0f)" % player.global_position.y, player.global_position.y > 16 * TILE)
	await _frames(60)

	# --- gap tuning: plain jump can't clear the 12-wide pit, jump + dash clears the 11-wide upper gap
	await _run_up_and_jump()
	var froze := false
	for i in 120:
		await get_tree().physics_frame
		if player.velocity.y >= 0.0:
			Input.action_release("jump")  # let go at the peak: holding on would float
		if player.state == Player.State.FROZEN:
			froze = true
	Input.action_release("jump")
	Input.action_release("move_right")
	_check("a running jump can't clear the spike pit", froze)
	await _frames(30)
	# ...but floating (keep holding jump) glides right across it
	await _run_up_and_jump()
	player._invuln_t = 10.0
	froze = false
	var slowest_sink := 0.0
	for i in 150:
		await get_tree().physics_frame
		if player.velocity.y > 0.0 and not player.is_on_floor():
			slowest_sink = maxf(slowest_sink, player.velocity.y)
		if player.state == Player.State.FROZEN:
			froze = true
	Input.action_release("jump")
	Input.action_release("move_right")
	_check("float: holding jump glides across the pit (sink speed <= %.0f px/s)" % slowest_sink,
		not froze and player.global_position.x > 27 * TILE and slowest_sink <= player.float_fall_speed + 1.0)
	await _frames(30)
	await _run_up_and_jump()
	player._invuln_t = 10.0  # the crawler by the far edge mustn't knock us back in
	await _frames(30)
	Input.action_press("dash")
	await _frames(2)
	Input.action_release("dash")
	froze = false
	for i in 100:
		await get_tree().physics_frame
		if player.state == Player.State.FROZEN:
			froze = true
	Input.action_release("jump")
	Input.action_release("move_right")
	_check("...but jump + dash clears it (x=%.0f)" % player.global_position.x, not froze and player.global_position.x > 27 * TILE)
	await _frames(30)
	# plain running jump along the upper platform shouldn't make it
	_teleport(Vector2(4 * TILE, 6 * TILE - 21))
	await _frames(10)
	Input.action_press("move_right")
	while player.global_position.x < 14 * TILE - 14:
		await get_tree().physics_frame
	Input.action_press("jump")
	for i in 90:
		await get_tree().physics_frame
		if player.velocity.y >= 0.0:
			Input.action_release("jump")  # no float
	Input.action_release("jump")
	Input.action_release("move_right")
	_check("a plain running jump can't clear the upper gap (x=%.0f, y=%.0f)" % [player.global_position.x, player.global_position.y],
		player.global_position.y > 7 * TILE)
	await _frames(60)
	_teleport(Vector2(14 * TILE - 12, 6 * TILE - 21))
	await _frames(10)
	Input.action_press("move_right")
	Input.action_press("jump")
	await _frames(25)
	Input.action_press("dash")
	await _frames(2)
	Input.action_release("dash")
	Input.action_release("jump")  # no float
	await _frames(100)
	Input.action_release("move_right")
	_check("jump + dash clears the upper gap (x=%.0f)" % player.global_position.x,
		player.global_position.x > 25 * TILE and player.global_position.y < 6 * TILE and player.is_on_floor())
	await _frames(30)

	# --- tentacle drags an enemy in
	var crawler := await _spawn_test_crawler()
	if crawler:
		player._invuln_t = 10.0
		_teleport(crawler.global_position + Vector2(-95, -9))
		player.facing = 1
		await _frames(1)
		var d0 := absf(crawler.global_position.x - player.global_position.x)
		Input.action_press("tentacle_1")
		await _frames(2)
		Input.action_release("tentacle_1")
		await _frames(40)
		var d1 := absf(crawler.global_position.x - player.global_position.x)
		_check("tentacle drags the enemy in (%.0f -> %.0f px)" % [d0, d1], d1 < d0 - 30.0 and d1 < 70.0)
		crawler.queue_free()
		player._invuln_t = 0.0


# ---------------------------------------------------------------- helpers

func _check(label: String, ok: bool) -> void:
	print(("  ok    " if ok else "  FAIL  ") + label)
	if not ok:
		failures += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _hold(action: String, n: int) -> void:
	Input.action_press(action)
	await _frames(n)
	Input.action_release(action)


func _run_snacks_heal_cooldown() -> void:
	print("  -- snacks, healing, shared cooldown --")
	var ground_y := 23 * TILE - 21

	# --- limbs: with 2, slash and tentacle work together
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await _frames(30)
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	_check("2 limbs: tentacle right after a slash", player._arms[0].state != Player.Tentacle.IDLE and player.limbs_in_use() == 2)
	await _frames(40)
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	_check("2 limbs: slash while the tentacle is out", player._slash_t > 0.0 and player._arms[0].state != Player.Tentacle.IDLE)
	await _frames(40)
	# with a single limb they exclude each other (the old behaviour)
	player.max_limbs = 1
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	_check("1 limb: tentacle blocked while the slash recovers", player._arms[0].state == Player.Tentacle.IDLE)
	await _frames(int(player.attack_cooldown * 60.0) + 2)
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	_check("1 limb: tentacle works once the slash's limb is free", player._arms[0].state != Player.Tentacle.IDLE)
	player.max_limbs = 2
	await _frames(40)

	# --- snacks: a tap of the tentacle eats one for ink; it grows back
	var snack: Snack = null
	for n in level.get_children():
		if n is Snack and n.visible:
			snack = n
			break
	_check("level has snacks", snack != null)
	if snack:
		snack.respawn_time = 0.5
		var home := snack.global_position
		_teleport(home + Vector2(-70, 0))
		player.velocity = Vector2.ZERO
		player.facing = 1
		player.ink = 10.0
		await _frames(1)
		Input.action_press("tentacle_1")
		await _frames(2)
		Input.action_release("tentacle_1")
		var ate := false
		for i in 40:
			await get_tree().physics_frame
			if not snack.visible:
				ate = true
				break
		_check("tapping the tentacle on a snack eats it", ate)
		_check("snack gives ink (10 -> %.0f)" % player.ink, is_equal_approx(player.ink, 10.0 + snack.ink_value))
		await _frames(45)
		_check("snack grows back", snack.visible and snack.global_position.distance_to(home) < 1.0)
		await _frames(30)

		# snack overlapping the octopus: using the tentacle (even aimed away) scoops it up too
		_teleport(home + Vector2(0, 0))
		player.velocity = Vector2.ZERO
		player.facing = -1
		player.ink = 10.0
		await _frames(int(player.tentacle_cooldown * 60.0) + 2)
		_teleport(home)
		player.ink = 10.0
		Input.action_press("tentacle_1")
		await _frames(2)
		Input.action_release("tentacle_1")
		await _frames(2)
		_check("tentacle also picks up a snack on the octopus itself (ink %.0f)" % player.ink,
			not snack.visible and is_equal_approx(player.ink, 10.0 + snack.ink_value))
		await _frames(40)

	# --- healing: hold heal to turn ink into masks
	_teleport(Vector2(5 * TILE, ground_y))
	await _frames(20)
	player.health = 2
	player.ink = 100.0
	Input.action_press("heal")
	await _frames(int(player.heal_time * 60.0) + 3)
	_check("holding heal restores a mask (2 -> %d)" % player.health, player.health == 3)
	_check("...for %.0f ink (left %.0f)" % [player.heal_ink_cost, player.ink], is_equal_approx(player.ink, 100.0 - player.heal_ink_cost))
	await _frames(int(player.heal_time * 60.0) + 3)
	_check("keep holding: heals again (%d)" % player.health, player.health == 4)
	Input.action_release("heal")
	await _frames(5)
	var hp := player.health
	var ink0 := player.ink
	Input.action_press("heal")
	await _frames(int(player.heal_time * 30.0))
	Input.action_release("heal")
	await _frames(5)
	_check("letting go early costs nothing", player.health == hp and is_equal_approx(player.ink, ink0))
	player.ink = player.heal_ink_cost - 1.0
	Input.action_press("heal")
	await _frames(int(player.heal_time * 60.0) + 3)
	Input.action_release("heal")
	_check("can't heal without enough ink", player.health == hp)
	# heal while clinging to a wall
	_teleport(Vector2(43 * TILE - 12, 15 * TILE))
	await _hold("move_right", 10)
	player.health = 2
	player.ink = 100.0
	Input.action_press("heal")
	await _frames(int(player.heal_time * 60.0) + 3)
	Input.action_release("heal")
	await _frames(2)
	_check("can heal while clinging to a wall (hp %d, %s)" % [player.health, Player.State.keys()[player.state]],
		player.health == 3 and player.state == Player.State.CLING)
	player.health = 99
	await _frames(20)

	# --- input queue: a slash pressed a few frames early comes out right on time
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("attack")
	await get_tree().physics_frame
	Input.action_release("attack")
	var cd_frames := int(ceil(player.tentacle_cooldown * 60.0))
	await _frames(cd_frames - 4)  # 4 frames too early
	Input.action_press("attack")
	await get_tree().physics_frame
	Input.action_release("attack")
	var second := -1
	for i in 10:
		await get_tree().physics_frame
		if second < 0 and player._attack_t > 0.0 and player._slash_t > player.SLASH_FADE_TIME - 0.02:
			second = i
	_check("slash pressed 4 frames early comes out when the cooldown ends (after %d more frames)" % second,
		second >= 0 and second <= 5)
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	# pressed way too early: dropped, no surprise attack later
	Input.action_press("attack")
	await get_tree().physics_frame
	Input.action_release("attack")
	await _frames(4)
	Input.action_press("attack")
	await get_tree().physics_frame
	Input.action_release("attack")
	var late_slash := false
	await _frames(int(player.tentacle_cooldown * 60.0) - 6)
	for i in 12:
		await get_tree().physics_frame
		if player._attack_t > 0.0:
			late_slash = true
	_check("a press far too early is dropped (no delayed slash)", not late_slash)
	await _frames(30)

	# --- tap-yank chains into a slash quickly
	var cy := await _spawn_test_crawler()
	_teleport(cy.global_position + Vector2(-95, -9))
	player.facing = 1
	player._invuln_t = 10.0
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	var yank_frame := -1
	var slash_frame := -1
	for i in 40:
		await get_tree().physics_frame
		if yank_frame < 0 and cy._knock_t > 0.0:
			yank_frame = i
		if yank_frame >= 0 and slash_frame < 0:
			Input.action_press("attack")
			await get_tree().physics_frame
			Input.action_release("attack")
			if player._slash_t > 0.0:
				slash_frame = i
	_check("slash follows a yank within ~%.2f s (yank f%d, slash f%d)" % [player.tentacle_recovery, yank_frame, slash_frame],
		yank_frame >= 0 and slash_frame >= 0 and slash_frame - yank_frame <= int(player.tentacle_recovery * 60.0) + 3)
	cy.queue_free()
	player._invuln_t = 0.0
	await _frames(30)

	# --- cone-shaped tentacle: forgiving far out, precise up close
	var far := Snack.new()
	var near := Snack.new()
	level.add_child(far)
	level.add_child(near)
	_teleport(Vector2(5 * TILE, ground_y))
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	var origin := player.global_position
	near.global_position = origin + Vector2(30, -28)   # off-axis, close: outside the narrow end
	far.global_position = origin + Vector2(92, -28)    # same offset, far: inside the wide end
	await _frames(1)
	player.facing = 1
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	await _frames(25)
	_check("cone reaches an off-axis snack far out", not far.visible)
	_check("...but not the same offset up close", near.visible)
	far.queue_free()
	near.queue_free()
	await _frames(20)

	# --- hitbox debug overlay
	var overlay: HitboxDebug = null
	for n in level.get_children():
		if n is HitboxDebug:
			overlay = n
	_check("hitbox overlay exists, hidden by default", overlay != null and not overlay.visible)
	if overlay:
		Game.hitboxes_toggled.emit()
		await _frames(3)
		_check("F6 shows it and it finds the level's real shapes (%d)" % overlay._shapes.size(),
			overlay.visible and overlay._shapes.size() > 20)
		_teleport(Vector2(5 * TILE, ground_y))
		player.facing = 1
		await _frames(int(player.tentacle_cooldown * 60.0) + 2)
		Input.action_press("attack")
		await _frames(2)
		Input.action_release("attack")
		var slash_q: Dictionary = {}
		for q in player.debug_queries():
			if q["kind"] == "slash":
				slash_q = q
		_check("overlay gets the live slash hitbox (size %s)" % str(slash_q.get("shape", RectangleShape2D.new()).size),
			not slash_q.is_empty() and slash_q["shape"] == player._attack_shape
			and (slash_q["xform"] as Transform2D).origin.is_equal_approx(player._attack_query.transform.origin))
		Game.hitboxes_toggled.emit()
		await _frames(2)
		_check("F6 again hides it", not overlay.visible)


func _run_slick() -> void:
	print("  -- slick surfaces --")
	player._invuln_t = 10.0
	var shaft := Vector2(83 * TILE + 16, 15 * TILE)  # between the slick walls (cols 80 and 86)

	# --- can't cling to a slick wall on your own
	_teleport(Vector2(86 * TILE - 12, 12 * TILE))
	await _hold("move_right", 12)
	_check("can't cling to a slick wall without the tentacle", player.state != Player.State.CLING)
	await _frames(60)

	# --- slick tops: you can stand and jump, but it's slippery
	_teleport(Vector2(91 * TILE + 16, 14 * TILE - 21))
	await _frames(10)
	_check("can stand on a slick top", player.is_on_floor())
	player.velocity.x = 300.0
	await _frames(10)
	var slick_vx := player.velocity.x
	_check("slick top is slippery: still sliding at %.0f px/s after 1/6 s" % slick_vx, slick_vx > 120.0)
	player.velocity.x = 0.0
	await _frames(20)
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	_check("can jump off a slick top", player.velocity.y < 0.0)
	await _frames(90)

	# --- tentacle planted + key held: grip the slick wall, climb it
	_teleport(shaft)
	player.facing = -1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	_teleport(shaft)
	Input.action_press("tentacle_1")  # aimed left (facing) at the slick wall, and held
	var gripped := false
	for i in 40:
		await get_tree().physics_frame
		if player.state == Player.State.CLING:
			gripped = true
			break
	_check("tentacle + hold: clings to the slick wall", gripped and player._slick_grip and player._wall_dir == -1)
	var y0 := player.global_position.y
	await _hold("move_up", 30)
	Input.action_press("tentacle_1")
	_check("climbs the slick wall while gripping (%.0f px)" % (y0 - player.global_position.y),
		y0 - player.global_position.y > 60.0 and player.state == Player.State.CLING)
	_check("tentacle stays planted on the surface", player._arms[0].state == Player.Tentacle.ATTACHED
		and absf(player._arms[0].anchor.x - 81 * TILE) < 6.0)
	# --- let go of the key: slip off
	Input.action_release("tentacle_1")
	await _frames(5)
	_check("releasing the key lets go of the slick wall", player.state != Player.State.CLING and not player._slick_grip)
	await _frames(60)

	# --- a tapped tentacle (not held) doesn't grip
	_teleport(shaft)
	player.facing = -1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	_teleport(shaft)
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	await _frames(25)
	_check("a tapped tentacle doesn't grip slick walls", player.state != Player.State.CLING and not player._slick_grip)
	await _frames(60)

	# --- full route: grip the right slick wall, climb to the top, step onto the ledge
	var start := Vector2(85 * TILE + 8, 15 * TILE)
	_teleport(start)
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	_teleport(start)
	Input.action_press("tentacle_1")
	for i in 30:
		await get_tree().physics_frame
		if player.state == Player.State.CLING:
			break
	Input.action_press("move_up")
	for i in 240:
		await get_tree().physics_frame
		if player.state == Player.State.NORMAL and player.global_position.y < 4 * TILE:
			break
	Input.action_release("move_up")
	Input.action_press("move_right")
	await _frames(60)
	Input.action_release("move_right")
	Input.action_release("tentacle_1")
	await _frames(30)
	_check("climbed the slick shaft onto the goal ledge (x %.0f, y %.0f, %s)" % [
		player.global_position.x, player.global_position.y, Player.State.keys()[player.state]],
		player.global_position.x > 87 * TILE and player.global_position.y < 4 * TILE and player.is_on_floor())
	player._invuln_t = 0.0


func _run_boosts_and_pebbles() -> void:
	print("  -- wall/ceiling boosts & pebbles --")
	var ground_y := 23 * TILE - 21

	# --- diagonal tentacle into the wall you're clinging to: climb boost
	_teleport(Vector2(43 * TILE - 12, 15 * TILE))
	await _hold("move_right", 10)
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("move_right")
	Input.action_press("move_up")
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	await _frames(4)
	var climb_v := player.velocity.y
	Input.action_release("move_up")
	Input.action_release("move_right")
	_check("diagonal slap into your wall boosts the climb (%.0f px/s vs %.0f)" % [-climb_v, player.climb_up_speed],
		player.state == Player.State.CLING and -climb_v > player.climb_up_speed * 1.8)
	await _frames(60)

	# --- diagonal tentacle into the ceiling you're under: crawl boost
	_teleport(Vector2(9 * TILE + 16, ground_y))
	await _frames(10)
	Input.action_press("move_up")
	Input.action_press("jump")
	await _frames(30)
	Input.action_release("jump")
	await _frames(int(player.tentacle_cooldown * 60.0))
	Input.action_press("move_right")
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	await _frames(4)
	var crawl_v := player.velocity.x
	Input.action_release("move_right")
	Input.action_release("move_up")
	_check("diagonal slap into the ceiling boosts the crawl (%.0f px/s vs %.0f)" % [crawl_v, player.ceiling_speed],
		player.state == Player.State.CEILING and crawl_v > player.ceiling_speed * 1.8)
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	await _frames(60)

	# --- pebbles: carry with a held tentacle, drop on release, throw with the throw key
	var rock := Pebble.new()
	level.add_child(rock)
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	rock.global_position = Vector2(8 * TILE, 23 * TILE - Pebble.RADIUS - 0.5)
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("tentacle_1")
	await _frames(20)
	_check("held tentacle picks up a pebble", player._arms[0].state == Player.Tentacle.HOLD and player._arms[0].held == rock and rock.is_held())
	Input.action_press("move_right")
	await _frames(25)
	Input.action_release("move_right")
	await _frames(10)
	var gap := rock.global_position.x - player.global_position.x
	_check("pebble is carried along in front (%.0f px ahead)" % gap, gap > 25.0 and gap < 70.0 and rock.is_held())
	Input.action_release("tentacle_1")
	await _frames(30)
	_check("letting go drops it", not rock.is_held() and not rock.freeze)
	await _frames(30)
	# throw it at a crawler (staged on flat ground in the start area)
	rock.teleport(Vector2(3 * TILE, 23 * TILE - Pebble.RADIUS - 0.5))
	await _frames(2)
	var target := await _spawn_test_crawler()
	target.global_position.x = rock.global_position.x + 150.0
	_teleport(rock.global_position + Vector2(-40, -14))
	player.facing = 1
	player._invuln_t = 10.0
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("tentacle_1")
	await _frames(15)
	var hp := target.health
	Input.action_press("throw")
	await _frames(2)
	Input.action_release("throw")
	var thrown_speed := rock.linear_velocity.length()
	Input.action_release("tentacle_1")
	_check("throw key flings the pebble (%.0f px/s)" % thrown_speed, thrown_speed > 400.0 and not rock.is_held())
	var hurt := false
	for i in 40:
		await get_tree().physics_frame
		if is_instance_valid(target) and target.health < hp:
			hurt = true
			break
	_check("thrown pebble hurts an enemy", hurt)
	if is_instance_valid(target):
		target.queue_free()
	rock.queue_free()
	player._invuln_t = 0.0
	await _frames(30)


func _run_holds_spikes_waddler() -> void:
	print("  -- directional holds, spikes vs enemies, waddler --")
	var ground_y := 23 * TILE - 21
	player._invuln_t = 30.0

	# --- hold a pebble overhead / diagonally
	var rock := Pebble.new()
	level.add_child(rock)
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	rock.teleport(Vector2(7 * TILE, 23 * TILE - Pebble.RADIUS - 0.5))
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("tentacle_1")
	await _frames(15)
	Input.action_press("move_up")
	await _frames(25)
	var d := rock.global_position - player.global_position
	_check("pebble held overhead while pressing up (%.0f, %.0f)" % [d.x, d.y], rock.is_held() and d.y < -30.0 and absf(d.x) < 12.0)
	Input.action_press("move_left")
	await _frames(25)
	d = rock.global_position - player.global_position
	_check("...and up-left diagonally (%.0f, %.0f)" % [d.x, d.y], rock.is_held() and d.y < -20.0 and d.x < -20.0)
	Input.action_release("move_left")
	Input.action_release("move_up")
	Input.action_release("tentacle_1")
	rock.queue_free()
	await _frames(30)

	# --- hold an enemy overhead
	var c := await _spawn_test_crawler()
	_teleport(c.global_position + Vector2(-95, -9))
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("tentacle_1")
	await _frames(20)
	Input.action_press("move_up")
	await _frames(25)
	d = c.global_position - player.global_position
	_check("enemy held overhead too (%.0f, %.0f)" % [d.x, d.y], c.is_held() and d.y < -30.0)
	Input.action_release("move_up")
	Input.action_release("tentacle_1")
	c.queue_free()
	await _frames(30)

	# --- spikes hurt enemies
	c = await _spawn_test_crawler()
	c.global_position = Vector2(20 * TILE, 21 * TILE)  # above the spike pit
	var hp := c.health
	var hurt := false
	for i in 60:
		await get_tree().physics_frame
		if not is_instance_valid(c) or c.health < hp:
			hurt = true
			break
	_check("an enemy dropped onto spikes gets hurt", hurt)
	if is_instance_valid(c):
		c.queue_free()
	await _frames(10)

	# --- patrolling enemies turn around before walking onto spikes (block top, spikes from col 50)
	c = await _spawn_test_crawler()
	c.global_position = Vector2(48 * TILE, 6 * TILE - 11.5)
	c._dir = 1
	await _frames(150)
	_check("crawler turns back at spikes instead of walking in (x %.0f, hp %d)" % [c.global_position.x, c.health],
		c.global_position.x < 50 * TILE and c.health == c.max_health)
	c.queue_free()
	await _frames(10)

	# --- waddler chases you
	var w: Waddler = (load("res://enemies/waddler.tscn") as PackedScene).instantiate()
	level.add_child(w)
	w.global_position = Vector2(10 * TILE, 23 * TILE - 13.5)
	_teleport(Vector2(3 * TILE, ground_y))
	await _frames(5)
	var wx0 := w.global_position.x
	await _frames(60)
	_check("waddler waddles toward you (moved %.0f px)" % (wx0 - w.global_position.x), wx0 - w.global_position.x > 70.0)
	_check("...faster than a crawler patrols (%.0f px/s)" % absf(w.velocity.x), absf(w.velocity.x) > 100.0 or wx0 - w.global_position.x > 100.0)
	_check("...with a waddle (rocking %.2f rad)" % w.visual.rotation, absf(w.visual.rotation) > 0.01 or w.global_position.x < 4 * TILE)
	w.queue_free()
	await _frames(10)

	# --- ...but stops at a ledge rather than following you off it
	w = (load("res://enemies/waddler.tscn") as PackedScene).instantiate()
	level.add_child(w)
	w.global_position = Vector2(46 * TILE, 6 * TILE - 13.5)  # block top; the shaft drops away at col 43
	_teleport(Vector2(37 * TILE, 6 * TILE - 21))  # on the middle platform, across the shaft
	await _frames(150)
	_check("waddler waits at the ledge (x %.0f, y %.0f)" % [w.global_position.x, w.global_position.y],
		w.global_position.y < 6 * TILE and w.global_position.x > 43 * TILE and w.global_position.x < 45 * TILE)
	w.queue_free()
	player._invuln_t = 0.0
	await _frames(10)


func _spawn_enemy_at(path: String, pos: Vector2) -> Crawler:
	var e: Crawler = (load(path) as PackedScene).instantiate()
	level.add_child(e)
	e.global_position = pos
	await _frames(2)
	return e


func _run_weight_classes() -> void:
	print("  -- weight classes & float --")
	var ground_y := 23 * TILE - 21
	var floor_y := 23 * TILE
	player._invuln_t = 60.0

	# --- float: F7 off means a normal fall
	_teleport(Vector2(18 * TILE, 3 * TILE))
	Input.action_press("jump")
	await _frames(60)
	var float_v := player.velocity.y
	Game.toggle_ability("float")
	await _frames(30)
	var no_float_v := player.velocity.y
	Game.toggle_ability("float")
	Input.action_release("jump")
	_check("float caps the sink at %.0f px/s (got %.0f); without it %.0f" % [player.float_fall_speed, float_v, no_float_v],
		float_v <= player.float_fall_speed + 1.0 and no_float_v > float_v * 3.0)
	await _frames(90)

	# --- slashing cancels the glide; pressing jump again resumes it
	_teleport(Vector2(18 * TILE, 3 * TILE))
	Input.action_press("jump")
	await _frames(60)
	var gliding := player._floating
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	await _frames(25)
	var after_slash_v := player.velocity.y
	_check("a slash cancels the glide (sinking %.0f px/s)" % after_slash_v,
		gliding and not player._floating and after_slash_v > player.float_fall_speed * 2.0)
	Input.action_release("jump")
	await _frames(2)
	Input.action_press("jump")
	await _frames(40)
	_check("press jump again to glide on (%.0f px/s)" % player.velocity.y,
		player._floating and player.velocity.y <= player.float_fall_speed + 1.0)
	Input.action_release("jump")
	await _frames(90)

	# --- polish: jumping into a ceiling corner by a few px slides past it
	# (the small platform at row 19 starts at x = 7 * TILE; its underside is at 20 * TILE)
	_teleport(Vector2(7 * TILE - 11 + 5, ground_y))  # head overlaps the corner by 5 px
	await _frames(10)
	var y_start := player.global_position.y
	var peak := y_start
	Input.action_press("jump")
	for i in 40:
		await get_tree().physics_frame
		peak = minf(peak, player.global_position.y)
	Input.action_release("jump")
	_check("corner forgiveness: clipped jump slides past the corner (rose %.0f px)" % (y_start - peak), y_start - peak > 100.0)
	await _frames(60)

	# --- polish: a dash into a low lip steps up onto it
	var lip := StaticBody2D.new()
	var lip_shape := CollisionShape2D.new()
	var lip_rect := RectangleShape2D.new()
	lip_rect.size = Vector2(64, 8)
	lip_shape.shape = lip_rect
	lip.add_child(lip_shape)
	lip.collision_layer = Player.LAYER_WORLD
	level.add_child(lip)
	lip.global_position = Vector2(9 * TILE, 23 * TILE - 4)
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await _frames(10)
	Input.action_press("dash")
	await _frames(2)
	Input.action_release("dash")
	await _frames(25)
	_check("dash steps up onto a low lip instead of stopping (x %.0f)" % player.global_position.x,
		player.global_position.x > 9 * TILE)
	lip.queue_free()
	await _frames(30)

	# --- TINY: grab, carry, throw into another enemy (both get hurt)
	var mite := await _spawn_enemy_at("res://enemies/mite.tscn", Vector2(6 * TILE, floor_y - 6.5))
	var victim := await _spawn_enemy_at("res://enemies/crawler.tscn", Vector2(10 * TILE, floor_y - 11.5))
	_teleport(Vector2(3 * TILE, ground_y))
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("tentacle_1")
	await _frames(20)
	_check("tiny enemy can be grabbed", mite.is_held())
	var victim_hp := victim.health
	var mite_hp := mite.health
	Input.action_press("throw")
	await _frames(2)
	Input.action_release("throw")
	Input.action_release("tentacle_1")
	var hit := false
	for i in 40:
		await get_tree().physics_frame
		if not is_instance_valid(victim) or victim.health < victim_hp:
			hit = true
			break
	_check("thrown tiny enemy hurts the one it hits", hit)
	_check("...and gets hurt itself", not is_instance_valid(mite) or mite.health < mite_hp)
	for e in [mite, victim]:
		if is_instance_valid(e):
			e.queue_free()
	await _frames(20)

	# --- SMALL: grab yes, throw no
	var small := await _spawn_test_crawler()
	_teleport(small.global_position + Vector2(-95, -9))
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("tentacle_1")
	await _frames(20)
	Input.action_press("throw")
	await _frames(2)
	Input.action_release("throw")
	_check("small enemy can be grabbed but not thrown", small.is_held() and player._arms[0].state == Player.Tentacle.HOLD)
	Input.action_release("tentacle_1")
	small.queue_free()
	await _frames(30)

	# --- NORMAL: heavy (lags, slows you), breaks free sooner and hits you
	var brute := await _spawn_enemy_at("res://enemies/brute.tscn", Vector2(9 * TILE, floor_y - 15.5))
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	player._invuln_t = 0.0
	player.health = 99
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("tentacle_1")
	await _frames(10)
	_check("normal enemy can be grabbed", brute.is_held())
	Input.action_press("move_left")
	await _frames(30)
	_check("holding it slows you down (%.0f px/s)" % absf(player.velocity.x), absf(player.velocity.x) < player.run_speed * 0.7)
	Input.action_release("move_left")
	var hp_before := player.health
	await _frames(int(brute.struggle_time * 60.0) + 10)
	_check("it breaks free after %.1f s" % brute.struggle_time, not brute.is_held())
	_check("...and hits you as it does (%d -> %d)" % [hp_before, player.health], player.health < hp_before)
	Input.action_release("tentacle_1")
	brute.queue_free()
	player._invuln_t = 60.0
	player.health = 99
	await _frames(30)

	# --- LARGE: can't grab; latching pulls you on and staggers it; let go to push off
	var shell := await _spawn_enemy_at("res://enemies/shellback.tscn", Vector2(10 * TILE, floor_y - 20.5))
	_teleport(Vector2(6 * TILE, ground_y))
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("tentacle_1")
	await _frames(20)
	var gap := shell.global_position.x - player.global_position.x
	_check("large enemy: latch pulls you onto it (%.0f px from its centre)" % gap,
		player.state == Player.State.LATCH and not shell.is_held() and gap < shell.half_size().x + 20.0)
	_check("...and staggers it", shell.is_staggered())
	var hp_s := shell.health
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	await _frames(5)
	_check("...giving a free slash (%d -> %d)" % [hp_s, shell.health], shell.health < hp_s)
	Input.action_release("tentacle_1")
	await _frames(2)
	_check("letting go pushes you off it, up and away (v %.0f, %.0f)" % [player.velocity.x, player.velocity.y],
		player.state == Player.State.NORMAL and player.velocity.y < -200.0 and player.velocity.x < -100.0)
	shell.queue_free()
	await _frames(60)

	# --- HUGE: latch gives i-frames, no stagger
	var huge := await _spawn_enemy_at("res://enemies/leviathan.tscn", Vector2(11 * TILE, floor_y - 28.5))
	_teleport(Vector2(6 * TILE, ground_y))
	player.facing = 1
	player._invuln_t = 0.0
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	_teleport(Vector2(6 * TILE, ground_y))
	player._invuln_t = 0.0
	Input.action_press("tentacle_1")
	await _frames(6)
	_check("huge enemy: latching on gives i-frames (%.2f s)" % player._invuln_t, player._invuln_t > 0.3)
	await _frames(14)
	_check("...pulls you on but doesn't stagger it", player.state == Player.State.LATCH and not huge.is_staggered())
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	Input.action_release("tentacle_1")
	_check("jump also pushes off (v %.0f, %.0f)" % [player.velocity.x, player.velocity.y], player.velocity.y < -200.0)
	huge.queue_free()
	player._invuln_t = 0.0
	await _frames(60)


func _run_two_tentacles() -> void:
	print("  -- two tentacles, knockback, juggling --")
	var ground_y := 23 * TILE - 21
	player._invuln_t = 10.0

	# --- each key drives its own arm: grab one pebble with each
	var near := Pebble.new()
	var far := Pebble.new()
	level.add_child(near)
	level.add_child(far)
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	near.teleport(Vector2(7 * TILE, 23 * TILE - Pebble.RADIUS - 0.5))
	far.teleport(Vector2(8 * TILE, 23 * TILE - Pebble.RADIUS - 0.5))
	await _frames(40)
	Input.action_press("tentacle_1")
	await _frames(20)
	_check("tentacle 1 grabs the near pebble", player._arms[0].held == near and near.is_held()
		and player._arms[1].state == Player.Tentacle.IDLE)
	Input.action_press("tentacle_2")
	await _frames(20)
	_check("tentacle 2 grabs the other one at the same time", player._arms[1].held == far and far.is_held()
		and near.is_held() and player.limbs_in_use() == 2)
	var cd := player._attack_cd
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	_check("both tentacles busy: no limb left to slash (2 limbs)", player._attack_cd <= cd)
	Input.action_press("throw")
	await _frames(2)
	Input.action_release("throw")
	_check("throw flings the first-grabbed pebble only", not near.is_held() and near.linear_velocity.length() > 400.0
		and far.is_held())
	Input.action_release("tentacle_2")
	await _frames(5)
	_check("releasing tentacle 2 drops its pebble", not far.is_held())
	Input.action_release("tentacle_1")
	near.queue_free()
	far.queue_free()
	await _frames(40)

	# --- softer hit knockback
	_teleport(Vector2(5 * TILE, ground_y))
	await _frames(20)
	player._invuln_t = 0.0
	player.take_damage(1, player.global_position + Vector2(-20, 0))
	_check("hit knockback (%.0f, %.0f)" % [player.velocity.x, player.velocity.y],
		is_equal_approx(player.velocity.x, player.hurt_knockback.x) and player.hurt_knockback.x < 320.0)
	player.health = 99
	player._invuln_t = 10.0
	await _frames(60)

	# --- side slashes pop airborne enemies up (juggle), grounded ones stay down
	var c := await _spawn_test_crawler()
	_teleport(Vector2(c.global_position.x - 45, ground_y))
	player.facing = 1
	await _frames(int(player.attack_cooldown * 60.0) + 10)
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	_check("grounded enemy: side slash doesn't lift it (vy %.0f)" % c.velocity.y, c.velocity.y > -1.0)
	await _frames(40)
	_teleport(Vector2(c.global_position.x - 45, ground_y))
	player.facing = 1
	await _frames(5)
	c.take_hit(1, Vector2.UP)  # pop it into the air
	await _frames(4)
	var vy_before := c.velocity.y
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	# (two frames of sinking after the pop; without the knock-up it'd be ~-130)
	_check("airborne enemy: side slash knocks it up (vy %.0f -> %.0f)" % [vy_before, c.velocity.y],
		c.velocity.y <= -c.air_knock_up + 50.0)
	# and a real thrown pebble does the same, knocking it away from the thrower
	await _frames(60)
	_teleport(Vector2(c.global_position.x - 110, ground_y))
	await _frames(5)
	var rock := Pebble.new()
	level.add_child(rock)
	c.take_hit(0, Vector2.UP)
	await _frames(3)
	rock.teleport(c.global_position + Vector2(-60, 0))
	rock.throw(Vector2(player.throw_speed, -60.0))
	var hp_c := c.health
	var knocked := Vector2.ZERO
	for i in 30:
		await get_tree().physics_frame
		if c.health < hp_c:
			knocked = c.velocity
			break
	_check("airborne enemy: thrown pebble knocks it up and away (v %.0f, %.0f)" % [knocked.x, knocked.y],
		c.health < hp_c and knocked.x > 100.0 and knocked.y <= -c.air_knock_up + 50.0)
	rock.queue_free()
	c.queue_free()
	await _frames(30)

	# --- slashing a held enemy doesn't push you back
	c = await _spawn_test_crawler()
	_teleport(c.global_position + Vector2(-95, -9))
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("tentacle_1")
	await _frames(30)
	var hp_h := c.health
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	_check("slashing a held enemy: no recoil (hp %d -> %d, vx %.0f)" % [hp_h, c.health, player.velocity.x],
		c.health < hp_h and c.is_held() and player.velocity.x > -60.0 and player._control_lock_t <= 0.0)
	Input.action_release("tentacle_1")
	c.queue_free()
	await _frames(40)

	# --- slash a pebble on the ground: it flies off and hurts an enemy
	rock = Pebble.new()
	level.add_child(rock)
	_teleport(Vector2(4 * TILE, ground_y))
	player.facing = 1
	await _frames(10)
	rock.teleport(player.global_position + Vector2(40, 21 - Pebble.RADIUS - 0.5))
	c = await _spawn_test_crawler()
	c.global_position.x = player.global_position.x + 220.0
	await _frames(int(player.attack_cooldown * 60.0) + 2)
	hp_c = c.health
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	_check("slash knocks a pebble flying (%.0f px/s)" % rock.linear_velocity.x, rock.linear_velocity.x > 400.0)
	var pebble_hurt := false
	for i in 40:
		await get_tree().physics_frame
		if c.health < hp_c:
			pebble_hurt = true
			break
	_check("...and the slashed pebble hurts an enemy", pebble_hurt)
	c.queue_free()
	await _frames(30)

	# --- a pebble you're holding isn't knocked away by your own slash
	_teleport(Vector2(4 * TILE, ground_y))
	player.facing = 1
	rock.teleport(player.global_position + Vector2(60, 21 - Pebble.RADIUS - 0.5))
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("tentacle_1")
	await _frames(20)
	var was_held := rock.is_held()
	await _frames(int(player.attack_cooldown * 60.0))
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	await _frames(5)
	_check("slashing doesn't knock a held pebble away", was_held and rock.is_held()
		and player._arms[0].state == Player.Tentacle.HOLD)

	# --- something held gets stuck: the arm never stretches past its reach, you stop instead
	rock.set_physics_process(false)  # wedge it in place
	Input.action_press("move_left")
	await _frames(60)
	var stuck_d := player.global_position.distance_to(rock.global_position)
	_check("stuck pebble: you stop at arm's length (%.0f px, reach %.0f)" % [stuck_d, player.tentacle_range],
		stuck_d <= player.tentacle_range + 1.0 and stuck_d > player.tentacle_range - 20.0
		and absf(player.velocity.x) < 20.0 and rock.is_held())
	Input.action_release("move_left")
	Input.action_release("tentacle_1")
	await _frames(5)
	rock.set_physics_process(true)
	_check("...until you let go", not rock.is_held())
	rock.queue_free()
	await _frames(30)

	# --- slashes go where you aim, even into the surface you're on
	_teleport(Vector2(5 * TILE, ground_y))
	await _frames(int(player.attack_cooldown * 60.0) + 5)
	Input.action_press("move_down")
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	Input.action_release("move_down")
	_check("down + attack on the ground slashes into the floor", player._attack_dir == Vector2.DOWN and player.is_on_floor())
	await _frames(int(player.attack_cooldown * 60.0) + 5)
	_teleport(Vector2(43 * TILE - 12, 15 * TILE))
	await _hold("move_right", 10)
	Input.action_press("move_right")
	await _frames(int(player.attack_cooldown * 60.0) + 2)
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	_check("on a wall, press toward it: look and slash into the wall (facing %d)" % player.facing,
		player.state == Player.State.CLING and player.facing == 1 and player._attack_dir == Vector2.RIGHT)
	Input.action_release("move_right")
	await _frames(int(player.attack_cooldown * 60.0) + 5)
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	_check("...and let go of the direction to slash away from it",
		player.state == Player.State.CLING and player._attack_dir == Vector2.LEFT)
	await _frames(int(player.attack_cooldown * 60.0) + 5)
	_teleport(Vector2(9 * TILE + 16, ground_y))
	await _frames(15)
	Input.action_press("move_up")
	Input.action_press("jump")
	await _frames(30)
	Input.action_release("jump")
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	Input.action_release("move_up")
	_check("on a ceiling, up + attack slashes into it", player.state == Player.State.CEILING and player._attack_dir == Vector2.UP)
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	player._invuln_t = 0.0
	await _frames(40)


## Run at full speed from the start area and jump off the spike pit's edge.
## Leaves move_right and jump held.
func _run_up_and_jump() -> void:
	_teleport(Vector2(3 * TILE, 23 * TILE - 21))
	await _frames(10)
	Input.action_press("move_right")
	while player.global_position.x < 13 * TILE - 14:
		await get_tree().physics_frame
	Input.action_press("jump")


func _teleport(pos: Vector2) -> void:
	player.ink = player.max_ink  # each test starts with a full ink meter
	player._can_air_dash = true
	player.global_position = pos
	player.velocity = Vector2.ZERO
	player.state = Player.State.NORMAL


func _find_player() -> Player:
	for c in level.get_children():
		if c is Player:
			return c
	return null


func _run_ink() -> void:
	print("  -- ink & eating --")
	var ground_y := 23 * TILE - 21

	# --- dashing spends ink
	_teleport(Vector2(5 * TILE, ground_y))
	await _frames(10)
	var ink0 := player.ink
	Input.action_press("dash")
	await _frames(2)
	Input.action_release("dash")
	_check("dash spends ink (%.0f -> %.0f)" % [ink0, player.ink], is_equal_approx(player.ink, ink0 - player.dash_ink_cost))
	await _frames(40)

	# --- no ink, no dash
	_teleport(Vector2(5 * TILE, ground_y))
	await _frames(10)
	player.ink = player.dash_ink_cost - 1.0
	Input.action_press("dash")
	await _frames(2)
	Input.action_release("dash")
	_check("can't dash without enough ink", player.state != Player.State.DASH)
	await _frames(30)

	# --- eat threshold is 1-1.5x the nail damage and shows on the enemy
	var t := Game.eat_threshold
	_check("eat threshold %.1f is 1-1.5x nail damage %d" % [t, player.attack_damage],
		t >= player.attack_damage * 1.0 and t <= player.attack_damage * 1.5)
	var c := await _spawn_test_crawler()
	_check("full-health crawler isn't edible", not c.can_be_eaten())
	c.take_hit(player.attack_damage, Vector2.ZERO)
	_check("one nail hit: still not edible (hp %d)" % c.health, not c.can_be_eaten())
	c.take_hit(player.attack_damage, Vector2.ZERO)
	await _frames(2)
	_check("two nail hits: edible (hp %d), bar turns pink" % c.health,
		c.can_be_eaten() and c._bar_fill.color.r > 0.6 and c._bar_fill.color.g < 0.5)
	c.queue_free()
	await _frames(5)

	# --- holding the tentacle on a healthy enemy pins it in front of you
	c = await _spawn_test_crawler()
	player._invuln_t = 10.0
	_teleport(c.global_position + Vector2(-95, -9))
	player.facing = 1
	await _frames(1)
	Input.action_press("tentacle_1")
	await _frames(30)
	var gap := c.global_position.x - player.global_position.x
	_check("holding the tentacle grabs the enemy", c.is_held() and player._arms[0].state == Player.Tentacle.HOLD)
	_check("held enemy pinned in slash range (%.0f px)" % gap, gap > 25.0 and gap < 70.0)
	# two limbs: slash the enemy you're holding
	var hp := c.health
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	await _frames(10)
	_check("2 limbs: slash an enemy while holding it (%d -> %d)" % [hp, c.health], c.health < hp and c.is_held())
	Input.action_release("tentacle_1")
	await _frames(2)
	_check("letting go releases it", is_instance_valid(c) and not c.is_held())
	c.queue_free()
	await _frames(30)

	# --- hold a weak enemy: it gets reeled in and eaten, healing a mask
	c = await _spawn_test_crawler()
	c.health = 4
	_teleport(c.global_position + Vector2(-95, -9))
	player.facing = 1
	player.health = 2
	player.ink = 0.0
	await _frames(1)
	Input.action_press("tentacle_1")
	var eaten := false
	var chew_start := -1
	var chew_frames := 0
	for i in 60 + int(player.eat_time * 60.0):
		await get_tree().physics_frame
		if chew_start < 0 and player._arms[0].eat_t > 0.0:
			chew_start = i
		if not is_instance_valid(c) or c.is_queued_for_deletion():
			eaten = true
			chew_frames = i - chew_start
			break
	Input.action_release("tentacle_1")
	_check("holding a weak enemy eats it", eaten)
	_check("eating isn't instant: chewed for %.2f s" % (chew_frames / 60.0),
		chew_start >= 0 and chew_frames >= int(player.eat_time * 60.0) - 2)
	_check("eating heals a mask (2 -> %d)" % player.health, player.health == 3)
	_check("eating also refills plenty of ink (%.0f)" % player.ink, player.ink >= 40.0)
	player.health = 99

	# --- slashing an enemy refills ink
	c = await _spawn_test_crawler()
	_teleport(c.global_position + Vector2(-50, -9))
	player.facing = 1
	player.ink = 20.0
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)  # shared delay from the tentacle
	Input.action_press("attack")
	await _frames(2)
	Input.action_release("attack")
	await _frames(5)
	_check("slash hit refills ink (20 -> %.0f)" % player.ink, is_equal_approx(player.ink, 20.0 + player.ink_per_hit))
	c.queue_free()
	await _frames(30)

	# --- healthy enemies wriggle free eventually
	c = await _spawn_test_crawler()
	_teleport(c.global_position + Vector2(-95, -9))
	player.facing = 1
	await _frames(1)
	Input.action_press("tentacle_1")
	await _frames(int(c.struggle_time * 60.0) - 10)
	var still_held := c.is_held()
	await _frames(30)
	_check("healthy enemy wriggles free after %.1f s" % c.struggle_time,
		still_held and is_instance_valid(c) and not c.is_held() and c.struggle_time <= 1.5)
	Input.action_release("tentacle_1")
	c.queue_free()
	player._invuln_t = 0.0


func _run_dash_and_slap() -> void:
	print("  -- held dash & tentacle slap --")
	var air := Vector2(2 * TILE, 3 * TILE + 16)  # open air near the top-left, no gravity while dashing

	# --- tapped dash: base cost and distance
	_teleport(air)
	player.facing = 1
	var x0 := player.global_position.x
	Input.action_press("dash")
	await _frames(2)
	Input.action_release("dash")
	await _frames(20)
	var tap_dist := player.global_position.x - x0
	_check("tapped dash costs %.0f ink (left %.0f)" % [player.dash_ink_cost, player.ink],
		is_equal_approx(player.ink, player.max_ink - player.dash_ink_cost))
	await _frames(60)

	# --- held dash: drains faster the longer you hold, caps at 50, goes further
	_teleport(air)
	player.facing = 1
	x0 = player.global_position.x
	Input.action_press("dash")
	await _frames(8)  # wind-up + a moment
	var i1 := player.ink
	await _frames(10)
	var early := i1 - player.ink
	var i2 := player.ink
	await _frames(10)
	var later := i2 - player.ink
	await _frames(40)
	Input.action_release("dash")
	await _frames(20)
	var hold_dist := player.global_position.x - x0
	var spent := player.max_ink - player.ink
	_check("holding drains faster over time (%.1f then %.1f ink per 10 frames)" % [early, later], later > early and early > 0.0)
	_check("one dash spends at most %.0f ink (spent %.1f)" % [player.dash_max_ink, spent], absf(spent - player.dash_max_ink) < 0.5)
	_check("held dash goes further (%.0f px vs %.0f tapped)" % [hold_dist, tap_dist], hold_dist > tap_dist * 2.0)
	await _frames(60)

	# --- partial hold lands in between
	_teleport(air)
	player.facing = 1
	Input.action_press("dash")
	await _frames(14)
	Input.action_release("dash")
	await _frames(30)
	spent = player.max_ink - player.ink
	_check("short hold spends between %.0f and %.0f (%.1f)" % [player.dash_ink_cost, player.dash_max_ink, spent],
		spent > player.dash_ink_cost + 1.0 and spent < player.dash_max_ink - 1.0)
	await _frames(60)

	# --- tentacle slap: aim down-forward on the ground for a speed burst
	_teleport(Vector2(3 * TILE, 23 * TILE - 21))
	await _frames(15)
	Input.action_press("move_right")
	await _frames(20)
	Input.action_press("move_down")
	Input.action_press("tentacle_1")
	await _frames(2)
	Input.action_release("tentacle_1")
	Input.action_release("move_down")
	await _frames(4)
	var boosted := player.velocity.x
	_check("ground slap boosts speed (%.0f vs run %.0f)" % [boosted, player.run_speed],
		boosted > player.run_speed * 1.5 and player.state == Player.State.NORMAL)
	await _frames(15)
	_check("extra speed fades gently while running (%.0f)" % player.velocity.x,
		player.velocity.x > player.run_speed and player.velocity.x < boosted)
	Input.action_release("move_right")
	await _frames(60)


func _run_steer_and_ledges() -> void:
	print("  -- dash steering & ledge grabs --")
	# --- held dash steers toward the pressed direction (open water above the pit)
	_teleport(Vector2(15 * TILE, 2 * TILE))
	player.facing = 1
	var p0 := player.global_position
	Input.action_press("dash")
	await _frames(12)
	Input.action_press("move_down")
	await _frames(20)
	var v := player.velocity
	Input.action_release("move_down")
	Input.action_release("dash")
	_check("held dash turns toward the held direction (v = %.0f, %.0f)" % [v.x, v.y],
		player.state == Player.State.DASH or v.y > 400.0)
	_check("...and actually curved down (moved %.0f right, %.0f down)" % [player.global_position.x - p0.x, player.global_position.y - p0.y],
		player.global_position.y - p0.y > 60.0 and player.global_position.x - p0.x > 60.0)
	await _frames(90)

	# --- reversing a held dash sheds speed, swings round, then builds it back up
	# (open water in the gap above the spike pit, well clear of the ceiling)
	_teleport(Vector2(14 * TILE + 16, 12 * TILE))
	player.facing = 1
	Input.action_press("dash")
	await _frames(10)
	Input.action_press("move_left")
	var min_speed := 9999.0
	var turned_frames := -1
	for i in 40:
		await get_tree().physics_frame
		if player.state == Player.State.DASH:
			min_speed = minf(min_speed, player.velocity.length())
			if turned_frames < 0 and player.velocity.x < -300.0:
				turned_frames = i
	Input.action_release("move_left")
	Input.action_release("dash")
	_check("U-turn slows into the turn without stalling (lowest %.0f px/s)" % min_speed,
		min_speed < player.dash_speed * 0.8 and min_speed >= 150.0)
	_check("...and swings back round (heading back after %d frames)" % turned_frames, turned_frames > 5 and turned_frames < 40)
	await _frames(90)

	# --- a tapped dash doesn't steer once it has launched
	_teleport(Vector2(15 * TILE, 2 * TILE))
	player.facing = 1
	p0 = player.global_position
	Input.action_press("dash")
	await _frames(2)
	Input.action_release("dash")
	await _frames(5)  # past the wind-up (aiming during the wind-up is allowed)
	Input.action_press("move_down")
	await _frames(7)
	Input.action_release("move_down")
	_check("tapped dash stays straight (dy %.0f)" % (player.global_position.y - p0.y), absf(player.global_position.y - p0.y) < 12.0)
	await _frames(90)

	# --- walking off a ledge and steering back doesn't grab its side...
	# (block top, walk left off its edge at col 43 into the shaft; its side wall is tall)
	_teleport(Vector2(45 * TILE, 6 * TILE - 21))
	player._invuln_t = 10.0  # the block-top crawler mustn't knock us around mid-test
	await _frames(10)
	Input.action_press("move_left")
	for i in 60:
		await get_tree().physics_frame
		if not player.is_on_floor():
			break
	Input.action_release("move_left")
	Input.action_press("move_right")
	await _frames(12)
	_check("steering back after walking off a ledge doesn't grab it", player.state != Player.State.CLING)
	# ...unless you also hold down
	Input.action_press("move_down")
	for i in 40:
		await get_tree().physics_frame
		if player.state == Player.State.CLING:
			break
	_check("steering back + down does grab it", player.state == Player.State.CLING and player._wall_dir == 1)
	Input.action_release("move_down")
	Input.action_release("move_right")
	await _frames(30)

	# --- walking to a ledge edge without down: walk right off, no hang
	_teleport(Vector2(9 * TILE, 19 * TILE - 21))
	await _frames(10)
	var hung := false
	Input.action_press("move_right")
	for i in 30:
		await get_tree().physics_frame
		if player.state == Player.State.CLING:
			hung = true
	Input.action_release("move_right")
	_check("walking off a ledge without down doesn't hang", not hung)
	await _frames(60)


## A fresh crawler in the flat start area, 4 tiles right of the player's test spot.
func _spawn_test_crawler() -> Crawler:
	var c: Crawler = (load("res://enemies/crawler.tscn") as PackedScene).instantiate()
	c.position = Vector2(11 * TILE, 23 * TILE - 11.5)
	level.add_child(c)
	await _frames(2)
	return c


func _find_crawler() -> Crawler:
	for c in level.get_children():
		if c is Crawler and not c.is_queued_for_deletion():
			return c
	return null
