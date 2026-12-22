extends Node
## Automated playtest: loads the test room, presses buttons, and checks that each
## mechanic behaves. Run headless with:
##   godot --headless --path . res://tests/playtest.tscn

const TILE := 32
const PEBBLE_SCENE := preload("res://world/pebble.tscn")
const SNACK_SCENE := preload("res://world/snack.tscn")

var level: Node2D
var player: Player
var failures := 0


func _ready() -> void:
	level = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(level)
	await _frames(30)
	player = _find_player()
	player.health = 99  # tests shouldn't die and reload the scene
	for n in level.get_children():
		if n is Crawler and n.floats:
			n.free()  # they'd come over and join in
	await _run()
	await _run_octopus()
	await _run_ink()
	await _run_dash_and_planted()
	await _run_steer_and_ledges()
	await _run_snacks_heal_cooldown()
	await _run_slick()
	await _run_planted_and_pebbles()
	await _run_holds_spikes_waddler()
	await _run_weight_classes()
	await _run_shield_drops_menu()
	await _run_two_tentacles()
	await _run_attackers()
	await _run_flyers()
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
	_check("runs right (moved %.0f px in 0.5 s)" % dx, dx > player.run_speed * 0.33)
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
	_check("full jump ~%.0f px (got %.0f), enough for a 4-tile platform" % [player.jump_height, floor_y - peak],
		absf(floor_y - peak - player.jump_height) < 15.0 and floor_y - peak > 4 * TILE)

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
	await _frames(75)  # it may have ended up in the spike pit: let the respawn finish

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
		Input.action_press("arm_2")
		await _frames(1)
		Input.action_release("arm_2")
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
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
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

	# --- all the way round the platform at row 19 (cols 7-11) on one planted tentacle
	_teleport(Vector2(12 * TILE - 12, 19 * TILE - 21))
	await _let_go()
	_check("standing on the small platform", player.is_on_floor())
	await _hold("move_down", 20)
	_check("down at the edge does nothing without a planted tentacle", player.state == Player.State.NORMAL and player.is_on_floor())
	_teleport(Vector2(10 * TILE, 19 * TILE - 21))
	await _frames(10)
	Input.action_press("move_down")
	await _tap("arm_3")
	await _frames(10)
	_check("planting an arm doesn't take you over the edge", player.state == Player.State.NORMAL)
	Input.action_release("move_down")
	await _frames(3)
	var biggest := [0.0]
	Input.action_press("move_right")
	Input.action_press("move_down")
	_check("down at the edge: swings round onto the side", await _until_state(Player.State.CLING, 60, biggest) and player._wall_dir == -1)
	await _frames(4)
	_check("...and the key that took you there doesn't pull you off it (%s)" % Player.State.keys()[player.state],
		player.state in [Player.State.CLING, Player.State.CORNER])  # (it's a thin platform: already on to the next one)
	Input.action_release("move_right")
	_check("keep going down: round onto the underside", await _until_state(Player.State.CEILING, 60, biggest))
	Input.action_release("move_down")
	await _frames(3)
	var x1 := player.global_position.x
	Input.action_press("move_left")
	await _frames(20)
	_check("crawls along the ceiling (%.0f px)" % (x1 - player.global_position.x),
		player.state == Player.State.CEILING and x1 - player.global_position.x > 40.0)
	_check("keep going left: round onto the far side", await _until_state(Player.State.CLING, 90, biggest) and player._wall_dir == 1)
	Input.action_release("move_left")
	Input.action_press("move_up")
	await _until_state(Player.State.CORNER, 60, biggest)
	_check("up: back round onto the top", await _until_state(Player.State.NORMAL, 60, biggest) and player.global_position.y < 19 * TILE)
	await _frames(15)
	Input.action_release("move_up")
	_check("...standing on it, the tentacle still attached", player.state == Player.State.NORMAL and player.is_on_floor()
		and player._grips.size() == 1)
	_check("never jumps: at most %.0f px in a frame" % biggest[0], biggest[0] < 9.0)
	await _let_go()
	await _frames(20)

	# --- the same while up on two tentacles
	_teleport(Vector2(10 * TILE, 19 * TILE - 21))
	await _frames(10)
	Input.action_press("move_down")
	await _tap("arm_3")
	await _tap("arm_4")
	Input.action_release("move_down")
	await _frames(12)
	biggest = [0.0]
	Input.action_press("move_up")
	await _frames(20)
	Input.action_press("move_right")
	for i in 70:
		await _until_state(Player.State.FROZEN, 1, biggest)
	_check("walking on two arms goes round the corner too (off the side by %.0f px, %.0f px a frame)" % [player.global_position.x - 12 * TILE, biggest[0]],
		player.state == Player.State.LEAN and player._lean_away == Vector2.RIGHT and player.global_position.x > 12 * TILE + 40 and biggest[0] < 9.0)
	Input.action_release("move_up")
	Input.action_release("move_right")
	await _until_state(Player.State.CLING, 60, biggest)
	_check("...and letting go puts you on the side", player.state == Player.State.CLING and player._grips.size() == 2)
	await _let_go()
	await _frames(60)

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
	await _frames(300)
	Input.action_release("move_right")
	await _frames(40)
	_check("crossed the spike strip on the ceiling (x=%.0f)" % player.global_position.x,
		player.global_position.x > 66 * TILE and player.state == Player.State.NORMAL and player.is_on_floor())
	player._invuln_t = 0.0

	# --- tentacle grapple to a wall (shaft, right wall ~80 px away)
	_teleport(Vector2(40 * TILE + 16, 15 * TILE))
	player.facing = 1
	Input.action_press("arm_3")
	await _frames(2)
	Input.action_release("arm_3")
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
	Input.action_press("arm_3")
	await _frames(2)
	Input.action_release("arm_3")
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
	_teleport(Vector2(47 * TILE + 16, ground_y))  # clear of the overhang, which it would catch
	await _frames(10)
	Input.action_press("move_up")
	Input.action_press("arm_3")
	await _frames(2)
	Input.action_release("arm_3")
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
	_check("down + jump drops through the plank, carried rock and all", player.is_on_floor() and player.global_position.y > plank_top + 20)

	await _let_go()

	# --- hooks: ring at col 48 row 15 is right above the plank's end
	_teleport(Vector2(48 * TILE + 16, plank_top - 21))
	await _frames(10)
	_check("standing on the entrance plank", player.is_on_floor())
	Input.action_press("move_up")
	Input.action_press("arm_3")
	await _frames(2)
	Input.action_release("arm_3")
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
	await _tap("arm_4")
	await _frames(20)
	await _tap("arm_3")  # hand over hand: the first arm lets go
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
	Input.action_press("arm_3")
	await _frames(2)
	Input.action_release("arm_3")
	Input.action_release("move_up")
	await _frames(30)
	Input.action_press("move_right")
	Input.action_press("arm_4")
	await _frames(2)
	Input.action_release("arm_4")
	Input.action_release("move_right")
	await _frames(40)
	var mid := Vector2(49.5 * TILE + 16, 15 * TILE + 16)
	_check("both tentacles hooked: hang halfway between the rings (%.0f, %.0f) vs (%.0f, %.0f)" % [
		player.global_position.x, player.global_position.y, mid.x, mid.y],
		player.state == Player.State.HANG and player.global_position.distance_to(mid) < 8.0
		and player._arms[2].grappling and player._arms[3].grappling)
	# tentacle 1 lets go: tentacle 2 takes the weight, you swing under its ring
	await _tap("arm_3")
	var swung := false
	for i in 50:
		await get_tree().physics_frame
		if player.state == Player.State.HANG and absf(player.global_position.x - (51 * TILE + 16)) < 6.0:
			swung = true
			break
	_check("let go with one: swing over to hang from the other", swung and player._arms[3].grappling
		and not player._arms[2].grappling)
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

	# --- a jump pushes off smoothly instead of hitting top speed in one frame
	_teleport(Vector2(3 * TILE, ground_y))
	await _frames(30)
	var jump_y := player.global_position.y
	var top_y := jump_y
	var speeds: Array[float] = []
	Input.action_press("jump")
	for i in 45:
		await get_tree().physics_frame
		top_y = minf(top_y, player.global_position.y)
		if i >= 1 and i <= 5:
			speeds.append(-player.velocity.y)
	Input.action_release("jump")
	_check("jump builds up speed over a few frames (%.0f -> %.0f px/s)" % [speeds[0], speeds.max()],
		speeds[0] > 150.0 and speeds[0] < speeds.max() * 0.75)
	_check("...and still reaches full height (%.0f px)" % (jump_y - top_y),
		absf(jump_y - top_y - player.jump_height) < 6.0)
	await _frames(90)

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
	await _frames(18)  # a tapped dash is too short: hold it a little
	Input.action_release("dash")
	Input.action_release("jump")  # no float
	await _frames(100)
	Input.action_release("move_right")
	_check("jump + held dash clears the upper gap (x=%.0f)" % player.global_position.x,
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
		Input.action_press("arm_3")
		await _frames(2)
		Input.action_release("arm_3")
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


func _tap(action: String) -> void:
	await _hold(action, 2)


## Waits for a state. `biggest` collects the furthest we moved in one frame.
func _until_state(state: Player.State, n: int, biggest: Array) -> bool:
	for i in n:
		var before := player.global_position
		await get_tree().physics_frame
		biggest[0] = maxf(biggest[0], player.global_position.distance_to(before))
		if player.state == state:
			return true
	return false


## Whatever the arms are holding, let go of it.
func _let_go() -> void:
	player._cancel_tentacles()
	await _frames(int(player.tentacle_recovery * 60.0) + 6)


func _hold(action: String, n: int) -> void:
	Input.action_press(action)
	await _frames(n)
	Input.action_release(action)


func _run_snacks_heal_cooldown() -> void:
	print("  -- snacks, healing, shared cooldown --")
	var ground_y := 23 * TILE - 21

	# --- arms work independently: slash and tentacle together
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await _frames(30)
	await _tap("arm_2")
	await _tap("arm_3")
	_check("tentacle right after a slash", player._arms[2].state != Player.Tentacle.IDLE and player.busy_arms() == 0b110)
	await _frames(40)
	await _tap("arm_3")
	await _tap("arm_2")
	_check("slash while the tentacle is out", player._slash_t > 0.0 and player._arms[2].state != Player.Tentacle.IDLE)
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
		Input.action_press("arm_3")
		await _frames(2)
		Input.action_release("arm_3")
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
		Input.action_press("arm_3")
		await _frames(2)
		Input.action_release("arm_3")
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
	Input.action_press("arm_2")
	await get_tree().physics_frame
	Input.action_release("arm_2")
	var cd_frames := int(ceil(player.tentacle_cooldown * 60.0))
	await _frames(cd_frames - 4)  # 4 frames too early
	Input.action_press("arm_2")
	await get_tree().physics_frame
	Input.action_release("arm_2")
	var second := -1
	for i in 10:
		await get_tree().physics_frame
		if second < 0 and player._attack_t > 0.0 and player._slash_t > player.SLASH_FADE_TIME - 0.02:
			second = i
	_check("slash pressed 4 frames early comes out when the cooldown ends (after %d more frames)" % second,
		second >= 0 and second <= 5)
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	# pressed way too early: dropped, no surprise attack later
	Input.action_press("arm_2")
	await get_tree().physics_frame
	Input.action_release("arm_2")
	await _frames(4)
	Input.action_press("arm_2")
	await get_tree().physics_frame
	Input.action_release("arm_2")
	var late_slash := false
	await _frames(int(player.tentacle_cooldown * 60.0) - 6)
	for i in 12:
		await get_tree().physics_frame
		if player._attack_t > 0.0:
			late_slash = true
	_check("a press far too early is dropped (no delayed slash)", not late_slash)
	await _frames(30)

	# --- a grab chains straight into a slash
	var cy := await _spawn_test_crawler()
	_teleport(cy.global_position + Vector2(-95, -9))
	player.facing = 1
	player._invuln_t = 10.0
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	await _tap("arm_3")
	await _frames(10)
	var cy_hp := cy.health
	await _tap("arm_2")
	await _frames(4)
	_check("grab, then slash it right away (%d -> %d)" % [cy_hp, cy.health], cy.is_held() and cy.health < cy_hp)
	await _let_go()
	cy.queue_free()
	player._invuln_t = 0.0
	await _frames(30)

	# --- roughly aimed is good enough: it finds things off to the side, enemies first
	_teleport(Vector2(5 * TILE, ground_y))
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	var off_axis := await _spawn_enemy_at("res://enemies/mite.tscn", player.global_position + Vector2(80, -38))
	off_axis.gravity = 0.0
	off_axis.speed = 0.0
	var critter := SNACK_SCENE.instantiate() as Snack
	critter.position = player.global_position + Vector2(45, 0)
	level.add_child(critter)
	player.facing = 1
	await _frames(1)
	await _tap("arm_3")
	await _frames(8)
	_check("a tentacle thrown ahead finds an enemy 25 degrees off, before a closer critter",
		off_axis.is_held() and critter.visible)
	await _let_go()
	off_axis.free()
	critter.queue_free()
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
		Input.action_press("arm_2")
		await _frames(2)
		Input.action_release("arm_2")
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

	# --- one arm on a slick wall: you dangle off it, and can't climb
	_teleport(shaft)
	player.facing = -1
	await _let_go()
	_teleport(shaft)
	await _tap("arm_3")  # aimed left (facing) at the slick wall
	await _frames(40)
	var wall_x := 81.0 * TILE
	_check("one arm on a slick wall: dangles %.0f px off it" % (player.global_position.x - 10.0 - wall_x),
		player.state == Player.State.LEAN and player._grips.size() == 1 and player.global_position.x - 10.0 - wall_x > 12.0)
	var y0 := player.global_position.y
	await _hold("move_up", 60)
	_check("...and can't climb it (%.0f px)" % (y0 - player.global_position.y), absf(y0 - player.global_position.y) < 6.0)
	Input.action_press("jump")
	var highest := 0.0
	for i in 25:
		await get_tree().physics_frame
		highest = maxf(highest, y0 - player.global_position.y)
	Input.action_release("jump")
	_check("...or jump up it (%.0f px)" % highest, highest < 25.0 and player.state != Player.State.LEAN)
	await _frames(60)

	# --- a second one: now you can climb, still hanging off it
	_teleport(shaft)
	Input.action_press("move_left")
	Input.action_press("arm_4")
	await _tap("arm_3")
	Input.action_release("arm_4")
	await _frames(20)
	Input.action_release("move_left")
	await _frames(25)
	y0 = player.global_position.y
	await _hold("move_up", 60)
	var climbed := y0 - player.global_position.y
	_check("two arms climb it at normal climbing speed (%.0f px in a second), hanging off it" % climbed,
		player.state == Player.State.LEAN and absf(climbed - player.climb_up_speed) < 25.0 and player.global_position.x - 10.0 - wall_x > 12.0)
	await _tap("arm_3")
	await _tap("arm_4")
	await _frames(5)
	_check("pressing both again lets go", player.state == Player.State.NORMAL and player._grips.is_empty())
	await _frames(60)

	# --- pressing again while it's still on its way out pulls it back
	_teleport(Vector2(9 * TILE, 23 * TILE - 21))
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	await _tap("arm_3")
	var going_out: bool = player._arms[2].state == Player.Tentacle.EXTEND
	await _frames(1)
	await _tap("arm_3")
	_check("pressing again mid-flight pulls the tentacle back", going_out and player._arms[2].state != Player.Tentacle.EXTEND)
	await _frames(60)

	# --- full route: up the right slick wall on two arms, over the top, onto the ledge
	_teleport(Vector2(85 * TILE + 8, 15 * TILE))
	await _let_go()
	_teleport(Vector2(85 * TILE + 8, 15 * TILE))
	Input.action_press("move_right")
	Input.action_press("arm_4")
	await _tap("arm_3")
	Input.action_release("arm_4")
	await _frames(20)
	Input.action_release("move_right")
	Input.action_press("move_up")
	for i in 240:
		await get_tree().physics_frame
		if player.state == Player.State.NORMAL and player.global_position.y < 4 * TILE:
			break
	Input.action_release("move_up")
	await _hold("move_right", 20)  # (there's another wall further along)
	await _frames(40)
	_check("climbed the slick shaft onto the goal ledge (x %.0f, y %.0f, %s)" % [
		player.global_position.x, player.global_position.y, Player.State.keys()[player.state]],
		player.global_position.x > 87 * TILE and player.global_position.y < 4 * TILE and player.is_on_floor())
	await _let_go()

	# --- stopping at the very top and pressing toward the ledge goes over it too
	_teleport(Vector2(85 * TILE + 8, 6 * TILE))
	Input.action_press("move_right")
	Input.action_press("arm_4")
	await _tap("arm_3")
	Input.action_release("arm_4")
	await _frames(20)
	Input.action_release("move_right")
	Input.action_press("move_up")
	for i in 120:
		await get_tree().physics_frame
		if player.global_position.y < 4 * TILE - 6:
			break
	Input.action_release("move_up")
	await _frames(20)
	var waiting := player.state == Player.State.LEAN
	await _hold("move_right", 30)
	await _frames(40)
	_check("from the top of the wall, toward the ledge takes you onto it (x %.0f, y %.0f)" % [player.global_position.x, player.global_position.y],
		waiting and player.is_on_floor() and player.global_position.x > 87 * TILE and player.global_position.y < 4 * TILE)
	await _let_go()

	# --- one arm on each slick wall: climbs between them
	_teleport(shaft)
	player.facing = -1
	await _tap("arm_3")
	await _frames(35)
	Input.action_press("move_right")
	await _tap("arm_4")
	Input.action_release("move_right")
	await _frames(30)
	y0 = player.global_position.y
	await _hold("move_up", 60)
	_check("one arm on each slick wall climbs too (%.0f px)" % (y0 - player.global_position.y),
		player.state == Player.State.SPAN and y0 - player.global_position.y > 120.0)
	await _let_go()
	await _frames(60)
	player._invuln_t = 0.0


func _run_planted_and_pebbles() -> void:
	print("  -- planted tentacles & pebbles --")
	var ground_y := 23 * TILE - 21

	# --- arms planted on the wall you're clinging to: each one climbs faster
	_teleport(Vector2(43 * TILE - 12, 16 * TILE))
	await _hold("move_right", 10)
	await _let_go()
	Input.action_press("move_right")
	await _frames(3)
	var speeds: Array[float] = [-player.velocity.y]
	for arm in ["arm_3", "arm_4"]:
		await _tap(arm)
		await _frames(16)
		speeds.append(-player.velocity.y)
	_check("every arm planted on the wall climbs faster (%s px/s)" % str(speeds.map(roundf)),
		player.state == Player.State.CLING and player._grips.size() == 2
		and is_equal_approx(speeds[1], speeds[0] * 1.4) and is_equal_approx(speeds[2], speeds[0] * 1.8))
	await _tap("arm_3")
	await _frames(16)
	_check("taking one off slows you down again (%.0f)" % -player.velocity.y, player._grips.size() == 1
		and is_equal_approx(-player.velocity.y, speeds[1]))
	Input.action_release("move_right")
	await _let_go()
	await _frames(40)

	# --- and on the ceiling
	_teleport(Vector2(9 * TILE + 16, ground_y))
	await _frames(10)
	Input.action_press("move_up")
	Input.action_press("jump")
	await _frames(30)
	Input.action_release("jump")
	await _frames(int(player.tentacle_cooldown * 60.0))
	Input.action_press("arm_4")
	await _tap("arm_3")
	Input.action_release("arm_4")
	await _hold("move_right", 14)
	var crawl_v := player.velocity.x
	Input.action_release("move_up")
	_check("two arms planted on the ceiling crawl faster (%.0f px/s vs %.0f)" % [crawl_v, player.ceiling_speed],
		player.state == Player.State.CEILING and player._grips.size() == 2 and is_equal_approx(crawl_v, player.ceiling_speed * 1.8))
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	await _frames(60)

	# --- pebbles: carry with a held tentacle, press again to throw
	var rock := PEBBLE_SCENE.instantiate() as Pebble
	level.add_child(rock)
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	rock.global_position = Vector2(8 * TILE, 23 * TILE - Pebble.RADIUS - 0.5)
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("arm_3")
	await _frames(20)
	_check("held tentacle picks up a pebble", player._arms[2].state == Player.Tentacle.HOLD and player._arms[2].held == rock and rock.is_held())
	Input.action_press("move_right")
	await _frames(25)
	Input.action_release("move_right")
	await _frames(10)
	var gap := rock.global_position.x - player.global_position.x
	_check("pebble is carried along in front (%.0f px ahead)" % gap, gap > 25.0 and gap < 70.0 and rock.is_held())
	Input.action_release("arm_3")
	await _frames(10)
	_check("releasing the key keeps hold of it", rock.is_held())
	await _let_go()
	await _frames(30)
	# grabbing a thrown rock again doesn't snap it (and you) back to where you threw it
	level.remove_child(rock)
	level.add_child(rock)
	level.move_child(rock, 0)
	rock.teleport(Vector2(3 * TILE, 23 * TILE - Pebble.RADIUS - 0.5))
	_teleport(rock.global_position + Vector2(-50, -14))
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	await _tap("arm_3")
	await _frames(20)
	var carried_first := rock.is_held()
	await _tap("arm_3")
	await _frames(30)
	rock.linear_velocity = Vector2.ZERO
	_teleport(Vector2(rock.global_position.x - 70.0, ground_y))
	player.facing = 1
	await _frames(5)
	var rock_at := rock.global_position
	var me_at := player.global_position
	var rock_moved := 0.0
	var me_moved := 0.0
	await _tap("arm_3")
	for i in 15:
		await get_tree().physics_frame
		rock_moved = maxf(rock_moved, rock.global_position.distance_to(rock_at))
		me_moved = maxf(me_moved, player.global_position.distance_to(me_at))
	_check("throw a rock and grab it again: nobody teleports (rock %.0f px, you %.0f px)" % [rock_moved, me_moved],
		carried_first and rock.is_held() and rock_moved < 60.0 and me_moved < 10.0)
	await _let_go()
	# throw it at a crawler (staged on flat ground in the start area)
	rock.teleport(Vector2(3 * TILE, 23 * TILE - Pebble.RADIUS - 0.5))
	await _frames(2)
	var target := await _spawn_test_crawler()
	target.global_position.x = rock.global_position.x + 150.0
	_teleport(rock.global_position + Vector2(-40, -14))
	player.facing = 1
	player._invuln_t = 10.0
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	await _tap("arm_3")
	await _frames(13)
	var hp := target.health
	await _tap("arm_3")
	var thrown_speed := rock.linear_velocity.length()
	_check("pressing again flings the pebble (%.0f px/s)" % thrown_speed, thrown_speed > 400.0 and not rock.is_held())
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
	var rock := PEBBLE_SCENE.instantiate() as Pebble
	level.add_child(rock)
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	rock.teleport(Vector2(7 * TILE, 23 * TILE - Pebble.RADIUS - 0.5))
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("arm_3")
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
	Input.action_release("arm_3")
	await _let_go()
	rock.queue_free()
	await _frames(30)

	# --- hold an enemy overhead
	var c := await _spawn_test_crawler()
	_teleport(c.global_position + Vector2(-95, -9))
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("arm_3")
	await _frames(20)
	Input.action_press("move_up")
	await _frames(25)
	d = c.global_position - player.global_position
	_check("enemy held overhead too (%.0f, %.0f)" % [d.x, d.y], c.is_held() and d.y < -30.0)
	Input.action_release("move_up")
	Input.action_release("arm_3")
	await _let_go()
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
	await _frames(150)  # falls into the spikes: let the respawn finish

	# --- slashing cancels the glide; pressing jump again resumes it
	_teleport(Vector2(18 * TILE, 3 * TILE))
	Input.action_press("jump")
	await _frames(60)
	var gliding := player._floating
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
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
	_teleport(Vector2(6 * TILE, ground_y))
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
	Input.action_press("arm_3")
	await _frames(20)
	_check("tiny enemy can be grabbed", mite.is_held())
	var victim_hp := victim.health
	var mite_hp := mite.health
	Input.action_release("arm_3")
	await _frames(1)
	await _tap("arm_3")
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

	# --- SMALL: one arm, and it can be thrown too
	var small := await _spawn_test_crawler()
	small.global_position = Vector2(5 * TILE, floor_y - 11.5)
	_teleport(Vector2(2 * TILE + 8, ground_y))  # room to land before the spikes
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	await _tap("arm_3")
	await _frames(18)
	_check("small enemy: one arm picks it up", small.is_held())
	await _tap("arm_3")
	_check("...and throws it (%.0f px/s)" % small.velocity.length(), not small.is_held() and small.velocity.x > 300.0)
	# it skims, lands and stays put instead of sliding
	for i in 90:
		await get_tree().physics_frame
		if not is_instance_valid(small) or not small._thrown:
			break
	var landed_x := small.global_position.x
	await _frames(20)
	_check("...it doesn't slide after landing (%.0f px)" % absf(small.global_position.x - landed_x),
		absf(small.global_position.x - landed_x) < 12.0)
	small.queue_free()
	await _frames(30)

	# --- NORMAL: one arm only slows it, two pick it up; heavy, and it breaks free
	var brute := await _spawn_enemy_at("res://enemies/brute.tscn", Vector2(8 * TILE, floor_y - 15.5))
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	player.health = 99
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	brute.global_position.x = player.global_position.x + 85.0
	await _tap("arm_3")
	await _frames(8)
	_check("normal enemy: one arm doesn't pick it up, but slows it (x%.2f)" % brute.grip_mult(),
		not brute.is_held() and brute.arms_on == 1 and absf(brute.velocity.x) < brute.speed * 0.6)
	await _tap("arm_4")
	await _frames(8)
	_check("...a second arm does", brute.is_held() and player._arms_on(brute).size() == 2)
	player._invuln_t = 0.0
	Input.action_press("move_left")
	await _frames(20)
	_check("holding it slows you down (%.0f px/s)" % absf(player.velocity.x), absf(player.velocity.x) < player.run_speed * 0.7)
	Input.action_release("move_left")
	var hp_before := player.health
	await _frames(int(brute.struggle_time * 60.0) + 10)
	_check("it breaks free after %.1f s, from both arms" % brute.struggle_time, not brute.is_held()
		and brute.arms_on == 0 and player._arms_on(brute).is_empty())
	_check("...and hits you as it does (%d -> %d)" % [hp_before, player.health], player.health < hp_before)
	# two arms on it: pressing either one throws it
	_check("just broke loose: on its guard", brute.is_wary())
	await _frames(int(brute.wary_time * 60.0) + 2)
	player._invuln_t = 60.0
	_teleport(Vector2(3 * TILE, ground_y))
	brute.global_position = player.global_position + Vector2(85, 4)
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	brute.global_position = player.global_position + Vector2(85, 4)
	await _tap("arm_3")
	await _frames(4)
	await _tap("arm_4")
	await _frames(12)
	var both := brute.is_held()
	await _tap("arm_4")
	_check("pressing either arm throws it (%.0f px/s)" % brute.velocity.x, both and not brute.is_held()
		and brute.velocity.x > 200.0 and player._arms_on(brute).is_empty())
	await _frames(40)
	brute.queue_free()
	player._invuln_t = 60.0
	player.health = 99
	await _frames(60)

	# --- LARGE: the first arm pulls you on and staggers it; three pick it up
	var shell := await _spawn_enemy_at("res://enemies/shellback.tscn", Vector2(10 * TILE, floor_y - 20.5))
	_teleport(Vector2(6 * TILE, ground_y))
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	await _tap("arm_3")
	await _frames(18)
	var gap := shell.global_position.x - player.global_position.x
	_check("large enemy: latch pulls you onto it (%.0f px from its centre)" % gap,
		player.state == Player.State.LATCH and not shell.is_held() and gap < shell.half_size().x + 20.0)
	_check("...and staggers it", shell.is_staggered())
	var hp_s := shell.health
	await _tap("arm_2")
	await _frames(5)
	_check("...giving a free slash (%d -> %d)" % [hp_s, shell.health], shell.health < hp_s)
	await _tap("arm_4")
	await _frames(4)
	_check("a second arm slows it more (x%.2f) but can't lift it" % shell.grip_mult(),
		shell.arms_on == 2 and player.state == Player.State.LATCH and shell.grip_mult() < 0.4)
	await _tap("arm_4")
	_check("pressing it again takes that arm off", shell.arms_on == 1 and player.state == Player.State.LATCH)
	await _tap("arm_3")
	_check("taking the last one off pushes you away (v %.0f, %.0f)" % [player.velocity.x, player.velocity.y],
		player.state == Player.State.NORMAL and shell.arms_on == 0
		and player.velocity.y < -player.push_off_velocity.y * 0.7 and player.velocity.x < -player.push_off_velocity.x * 0.7)
	await _frames(60)
	# with the shield put away there are three bare arms
	Game.equip(0, Tools.NONE)
	shell.global_position = Vector2(8 * TILE, floor_y - 20.5)
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await _frames(5)
	await _tap("arm_1")
	await _frames(10)
	await _tap("arm_3")
	await _tap("arm_4")
	await _frames(6)
	_check("three arms lift a large enemy", shell.is_held() and player.state == Player.State.NORMAL
		and player._arms_on(shell).size() == 3)
	shell.health = 4
	var ate := false
	for i in 120:
		await get_tree().physics_frame
		if not is_instance_valid(shell):
			ate = true
			break
	_check("...and a weak one gets eaten", ate)
	await _frames(40)

	# --- HUGE: each arm slows it more, four stun it
	Game.equip(1, Tools.NONE)
	var titan := await _spawn_enemy_at("res://enemies/leviathan.tscn", Vector2(9 * TILE, floor_y - 28.5))
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await _frames(5)
	var grips: Array[float] = []
	for action: String in ["arm_1", "arm_2", "arm_3", "arm_4"]:
		await _tap(action)
		await _frames(12)
		grips.append(titan.grip_mult())
	_check("huge enemy: every arm slows it more (%s)" % str(grips), grips == ([0.75, 0.5, 0.25, 0.0] as Array[float]))
	var tx := titan.global_position.x
	await _frames(30)
	_check("...four stun it, but you can't carry it", absf(titan.global_position.x - tx) < 1.0
		and player.state == Player.State.LATCH and not titan.is_held())
	await _let_go()
	player.state = Player.State.NORMAL
	titan.queue_free()
	Game.equip(0, Tools.SHIELD)
	Game.equip(1, Tools.SLASH)
	await _frames(40)

	# --- HUGE: latch gives i-frames, no stagger
	var huge := await _spawn_enemy_at("res://enemies/leviathan.tscn", Vector2(11 * TILE, floor_y - 28.5))
	_teleport(Vector2(6 * TILE, ground_y))
	player.facing = 1
	player._invuln_t = 0.0
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	_teleport(Vector2(6 * TILE, ground_y))
	player._invuln_t = 0.0
	Input.action_press("arm_3")
	await _frames(6)
	_check("huge enemy: latching on gives i-frames (%.2f s)" % player._invuln_t, player._invuln_t > 0.3)
	await _frames(14)
	_check("...pulls you on but doesn't stagger it", player.state == Player.State.LATCH and not huge.is_staggered())
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	Input.action_release("arm_3")
	_check("jump also pushes off (v %.0f, %.0f)" % [player.velocity.x, player.velocity.y], player.velocity.y < -player.push_off_velocity.y * 0.8)
	huge.queue_free()
	player._invuln_t = 0.0
	await _frames(60)


## Waits until `e` reaches a phase of its attack; false if it takes too long.
func _until_phase(e: Attacker, phase: Attacker.Phase, limit := 180) -> bool:
	for i in limit:
		if e.phase == phase:
			return true
		await get_tree().physics_frame
	return false


func _run_attackers() -> void:
	print("  -- enemies with attacks --")
	var ground_y := 23 * TILE - 21
	var floor_y := 23 * TILE
	player.health = 99
	player._invuln_t = 0.0

	# --- snapper: winds up first, only hurts once it strikes
	_teleport(Vector2(4 * TILE, ground_y))
	player._invuln_t = 0.0
	var snap := await _spawn_enemy_at("res://enemies/snapper.tscn", Vector2(6 * TILE + 16, floor_y - 13.5)) as Attacker
	var hp := player.health
	_check("snapper winds up when you're close", await _until_phase(snap, Attacker.Phase.WINDUP))
	var windup := 0
	while snap.phase == Attacker.Phase.WINDUP and player.health == hp and windup < 120:
		windup += 1
		await get_tree().physics_frame
	_check("...long enough to react to (%d frames), harmless until it strikes" % windup, windup >= 25 and player.health == hp)
	await _until_phase(snap, Attacker.Phase.RECOVER)
	_check("standing still gets you hit (%d -> %d)" % [hp, player.health], player.health == hp - 1)

	# --- stepping out of reach during the windup makes it miss
	_teleport(Vector2(4 * TILE, ground_y))
	await _until_phase(snap, Attacker.Phase.READY)
	await _until_phase(snap, Attacker.Phase.WINDUP)
	player._invuln_t = 0.0
	hp = player.health
	_teleport(snap.global_position + Vector2(150 * -snap._dir, -9))  # slipped behind it
	await _until_phase(snap, Attacker.Phase.RECOVER)
	_check("it commits to a direction: slip behind it and it misses", player.health == hp)

	# --- touching it between attacks is harmless
	_teleport(snap.global_position + Vector2(0, -9))
	await _frames(5)
	_check("its body doesn't hurt while it recovers", snap.phase == Attacker.Phase.RECOVER and player.health == hp)

	# --- a slash doesn't stop the windup, a tentacle yank does
	await _until_phase(snap, Attacker.Phase.READY)
	_teleport(snap.global_position + Vector2(-75, -9))
	await _until_phase(snap, Attacker.Phase.WINDUP)
	var shp := snap.health
	snap.take_hit(4, Vector2.RIGHT)
	await _frames(2)
	_check("slashing it mid-windup hurts but doesn't stop it", snap.health == shp - 4 and snap.phase == Attacker.Phase.WINDUP)
	snap.set_arms(1)
	snap.grab()
	await _frames(2)
	_check("grabbing it mid-windup does", snap.phase == Attacker.Phase.RECOVER)
	snap.queue_free()
	await _frames(10)

	# --- lancer: takes aim in any direction, locks it, charges along that line
	for spot: Vector2 in [Vector2(150, -40), Vector2(30, -120), Vector2(-100, -60)]:
		_teleport(Vector2(5 * TILE, ground_y))
		player._invuln_t = 60.0
		var lance := await _spawn_enemy_at("res://enemies/lancer.tscn", player.global_position + spot) as Lancer
		lance.chase_speed = 0.0
		_check("lancer hovers and takes aim from %s" % spot, await _until_phase(lance, Attacker.Phase.WINDUP) and not lance.is_on_floor())
		while lance.phase == Attacker.Phase.WINDUP and not lance.is_locked():
			await get_tree().physics_frame
		await _frames(1)
		var at := lance.global_position
		var aim := lance._aim
		_check("...right at you", absf(aim.angle_to(player.global_position - at)) < 0.12)
		_teleport(Vector2(11 * TILE, ground_y))  # too late to follow you now
		await _until_phase(lance, Attacker.Phase.STRIKE)
		await _frames(6)
		_check("...and charges that way, not after you", absf(aim.angle_to(lance.global_position - at)) < 0.1 and lance.velocity.length() > 500.0)
		await _until_phase(lance, Attacker.Phase.RECOVER)
		if spot.x == 30.0:
			_check("diving into the ground stuns it for longer (%.1f s)" % lance._phase_len, lance._phase_len > lance.recover_time and lance._crashed)
		lance.queue_free()
		await _frames(10)

	# --- standing still gets you hit; moving off the line once it locks doesn't
	for dodge: bool in [false, true]:
		_teleport(Vector2(2 * TILE + 8, ground_y))
		var lance := await _spawn_enemy_at("res://enemies/lancer.tscn", player.global_position + Vector2(140, -95)) as Lancer
		await _until_phase(lance, Attacker.Phase.WINDUP)
		player._invuln_t = 0.0
		hp = player.health
		while lance.phase == Attacker.Phase.WINDUP and not lance.is_locked():
			await get_tree().physics_frame
		await _frames(12)  # reacting
		if dodge:
			Input.action_press("move_right")  # under it
		await _until_phase(lance, Attacker.Phase.RECOVER)
		Input.action_release("move_right")
		_check("moving under the locked line dodges it" if dodge else "standing on the line gets you hit", (player.health == hp) == dodge)
		lance.queue_free()
		await _frames(60)
	player._invuln_t = 0.0


func _run_flyers() -> void:
	print("  -- pufferfish --")
	var ground_y := 23 * TILE - 21
	player.health = 99
	player._invuln_t = 60.0

	# --- floats: hangs around at its height
	_teleport(Vector2(2 * TILE, ground_y))
	var far := await _spawn_enemy_at("res://enemies/puffer.tscn", Vector2(20 * TILE, 17 * TILE)) as Puffer
	await _frames(240)
	_check("floats around where it was put (moved %.0f, %.0f)" % [far.global_position.x - 20 * TILE, far.global_position.y - 17 * TILE],
		absf(far.global_position.x - 20 * TILE) < far.roam_distance + 20.0 and absf(far.global_position.y - 17 * TILE) < 25.0)
	far.free()

	# --- comes over, stays above you, swells, bursts, sinks
	_teleport(Vector2(6 * TILE, ground_y))
	await _let_go()
	var puff := await _spawn_enemy_at("res://enemies/puffer.tscn", player.global_position + Vector2(180, -60)) as Puffer
	_check("puffer comes over and swells up", await _until_phase(puff, Attacker.Phase.WINDUP, 400) and puff.global_position.y < player.global_position.y - 30.0)
	player._invuln_t = 0.0
	var hp := player.health
	await _until_phase(puff, Attacker.Phase.STRIKE)
	_check("...harmless until it bursts", player.health == hp)
	await _until_phase(puff, Attacker.Phase.RECOVER)
	_check("standing under it gets you hit", player.health == hp - 1)
	player._invuln_t = 60.0
	_teleport(Vector2(puff.global_position.x - 90, ground_y))
	await _frames(60)
	_check("out of air it sinks to where you can slash it (%.0f px above you)" % (player.global_position.y - puff.global_position.y),
		player.global_position.y - puff.global_position.y < 22.0)

	# --- spiky: tentacles slip off, a slash bats it into others
	_teleport(Vector2(6 * TILE, ground_y))
	player.facing = 1
	puff.global_position = player.global_position + Vector2(72, 0)
	puff._enter(Attacker.Phase.STRIKE, 2.0)
	await _frames(int(player.tentacle_cooldown * 60.0))
	puff.global_position = player.global_position + Vector2(72, 0)
	await _tap("arm_3")
	await _frames(8)
	_check("tentacles slip off its spikes", not puff.is_held() and player._arms[2].state != Player.Tentacle.HOLD)
	var other := await _spawn_enemy_at("res://enemies/brute.tscn", player.global_position + Vector2(200, 4))
	other.speed = 0.0
	puff.global_position = player.global_position + Vector2(72, 0)
	puff.velocity = Vector2.ZERO
	var before := other.health
	await _tap("arm_2")
	await _frames(30)
	_check("a slash bats it into another enemy (%d -> %d)" % [before, other.health], other.health == before - puff.bat_damage)
	other.free()

	# --- down-slash bounces off it, spikes and all
	puff.health = puff.max_health
	_teleport(Vector2(8 * TILE, ground_y - 160))
	puff.global_position = player.global_position + Vector2(0, 62)
	puff.velocity = Vector2.ZERO
	puff._enter(Attacker.Phase.STRIKE, 2.0)
	player._attack_cd = 0.0
	Input.action_press("move_down")
	await _tap("arm_2")
	Input.action_release("move_down")
	var rise := 0.0
	for i in 6:
		rise = minf(rise, player.velocity.y)
		await get_tree().physics_frame
	_check("down-slash bounces off its spikes (%.0f px/s)" % rise, rise < -200.0)

	# --- grabbed: lets the air out, and you sink slower
	puff._enter(Attacker.Phase.WINDUP, 5.0)
	await _frames(40)
	_teleport(Vector2(18 * TILE, 4 * TILE))
	await _let_go()
	_teleport(Vector2(18 * TILE, 4 * TILE))
	player.facing = 1
	puff.global_position = player.global_position + Vector2(60, 0)
	puff._enter(Attacker.Phase.WINDUP, 5.0)
	await _tap("arm_3")
	await _frames(45)
	_check("grabbing it mid-swell stops it", puff.is_held() and not puff.is_attacking())
	_check("carrying it you sink slowly (%.0f px/s)" % player.velocity.y, player.velocity.y > 0.0 and player.velocity.y <= player.lifted_fall_speed + 1.0)
	# --- thrown, it coasts on through the air
	await _tap("arm_3")
	var from := puff.global_position
	await _frames(40)
	_check("thrown, it coasts to a stop in the air (%.0f px, %.0f down)" % [puff.global_position.x - from.x, puff.global_position.y - from.y],
		not puff._thrown and puff.global_position.x - from.x > 40.0 and absf(puff.global_position.y - from.y) < 60.0)
	puff.free()
	_teleport(Vector2(5 * TILE, ground_y))
	player._invuln_t = 0.0
	await _frames(30)


func _dropped_snacks() -> Array[Snack]:
	var out: Array[Snack] = []
	for n in level.get_children():
		if n is Snack and n._dropped and not n.is_queued_for_deletion():
			out.append(n)
	return out


func _run_shield_drops_menu() -> void:
	print("  -- shell shield, snack drops, tool menu --")
	var ground_y := 23 * TILE - 21
	player.health = player.max_health
	player._invuln_t = 0.0
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await _frames(20)

	# --- blocks the front, not the back
	Input.action_press("arm_1")
	await _frames(3)
	_check("holding the shield's key raises it", player._shield_up and player.shield.visible)
	var hp := player.health
	var ink0 := player.ink
	player.take_damage(1, player.global_position + Vector2(40, 0))
	_check("blocks a hit from the front, for ink (%.0f -> %.0f)" % [ink0, player.ink],
		player.health == hp and is_equal_approx(player.ink, ink0 - player.shield_ink_cost))
	await _frames(40)
	var slash_cd := player._attack_cd
	await _tap("arm_2")
	_check("can't slash behind it", player._attack_cd <= slash_cd)
	Input.action_press("move_left")
	await _frames(30)
	_check("backs away slowly without turning (%.0f px/s)" % player.velocity.x, player.facing == 1
		and player.velocity.x < -20.0 and absf(player.velocity.x) < player.run_speed * 0.6)
	Input.action_release("move_left")
	await _frames(10)
	player.take_damage(1, player.global_position + Vector2(-40, 0))
	_check("doesn't block a hit from behind", player.health == hp - 1)
	Input.action_release("arm_1")
	await _frames(60)
	player._invuln_t = 0.0

	# --- instant, whatever you were doing
	for doing: String in ["arm_2", "dash", "heal", "move_left"]:
		_teleport(Vector2(8 * TILE, ground_y))
		player.facing = 1
		player.health = 2
		await _frames(60)
		Input.action_press(doing)
		await _frames(1 if doing == "move_left" else 4)
		Input.action_press("arm_1")
		await get_tree().physics_frame
		await get_tree().physics_frame
		var first := player.shield.visible
		await _frames(4)
		_check("shield is up at once during %s, and stays up" % doing, first and player._shield_up
			and player.facing == (-1 if doing == "move_left" else 1))
		Input.action_release(doing)
		Input.action_release("arm_1")
	player.health = player.max_health
	await _frames(40)

	# --- hold up to block from above
	player.facing = 1
	Input.action_press("move_up")
	Input.action_press("arm_1")
	await _frames(3)
	hp = player.health
	player.take_damage(1, player.global_position + Vector2(0, -40))
	_check("hold up: blocks from above", player.health == hp and player._shield_dir == Vector2.UP)
	Input.action_release("move_up")
	await _frames(40)

	# --- out of ink: stops one more hit, then it's down for a while
	player.ink = 2.0
	player.take_damage(1, player.global_position + Vector2(40, 0))
	await _frames(3)
	_check("out of ink: stops the hit but the shield breaks", player.health == hp and not player._shield_up)
	await _frames(int(player.shield_break_time * 60.0) + 5)
	_check("...and comes back later", player._shield_up)
	Input.action_release("arm_1")
	await _frames(10)

	# --- real attacks: a blocked strike dazes the attacker
	for kind: String in ["snapper", "lancer"]:
		player._invuln_t = 0.0
		player.health = player.max_health
		_teleport(Vector2(4 * TILE, ground_y))
		player.facing = 1
		var e := await _spawn_enemy_at("res://enemies/%s.tscn" % kind, Vector2(8 * TILE, ground_y)) as Attacker
		Input.action_press("arm_1")
		var stunned := false
		for i in 400:
			await get_tree().physics_frame
			if e.phase == Attacker.Phase.RECOVER and player._shield_rest_t > 0.0:
				stunned = true
				break
		_check("shield stops a real %s attack and dazes it" % kind, stunned and player.health == player.max_health)
		Input.action_release("arm_1")
		e.queue_free()
		await _frames(30)

	# --- killed enemies leave snacks; touching them gives ink
	player._invuln_t = 30.0
	for s in _dropped_snacks():
		s.queue_free()
	_teleport(Vector2(2 * TILE, ground_y))
	var c := await _spawn_enemy_at("res://enemies/crawler.tscn", Vector2(9 * TILE, ground_y))
	c.take_hit(999, Vector2.ZERO)
	await _frames(60)
	var drops := _dropped_snacks()
	_check("a killed enemy drops snacks (%d)" % drops.size(), drops.size() == Crawler.SNACKS_DROPPED[c.weight if is_instance_valid(c) else 1])
	_check("...that settle on the floor", drops.all(func(s: Snack) -> bool: return s.global_position.y < 23 * TILE and s.global_position.y > 21 * TILE))
	if not drops.is_empty():
		_teleport(Vector2(drops[0].global_position.x, ground_y))
		player.ink = 10.0
		await _frames(40)
		_check("walking over them refills ink (10 -> %.0f)" % player.ink, player.ink >= 10.0 + Crawler.DROPPED_SNACK_INK)
	for s in _dropped_snacks():
		s.queue_free()
	c = await _spawn_enemy_at("res://enemies/crawler.tscn", Vector2(9 * TILE, ground_y))
	c.get_eaten()
	await _frames(5)
	_check("an eaten enemy drops nothing", _dropped_snacks().is_empty())

	# --- aiming with two direction keys held: an enemy straight ahead still gets hit
	_teleport(Vector2(4 * TILE, ground_y))
	player.facing = 1
	var ahead := await _spawn_enemy_at("res://enemies/crawler.tscn", player.global_position + Vector2(50, 9))
	ahead.speed = 0.0
	Input.action_press("move_right")
	Input.action_press("move_down")
	await _tap("arm_2")
	await _frames(3)
	_check("down + forward slash hits an enemy in front (aimed %s)" % player._attack_dir, ahead.health < ahead.max_health)
	Input.action_release("move_right")
	Input.action_release("move_down")
	ahead.free()
	await _frames(40)

	await _run_aim_and_lean(ground_y)

	# --- a rock caught from beyond arm's reach comes to you, not you to it
	_teleport(Vector2(4 * TILE, ground_y))
	await _let_go()
	var far_rock := PEBBLE_SCENE.instantiate() as Pebble
	far_rock.position = player.global_position + Vector2(170, 10)
	level.add_child(far_rock)
	await _frames(5)
	var far_arm: Player.Arm = player._arms[2]
	player._attach(far_arm, far_rock)
	far_rock.grab()
	var yank := 0.0
	for i in 40:
		var before := player.global_position
		await get_tree().physics_frame
		yank = maxf(yank, player.global_position.distance_to(before))
	_check("a rock caught from too far away comes to you (you move %.0f px a frame at most)" % yank,
		yank < 7.0 and far_rock.is_held() and far_rock.global_position.distance_to(player.global_position) < 80.0)
	await _let_go()
	far_rock.queue_free()
	await _frames(20)

	# --- walking away from something you've only got one arm on: it lets go quickly
	for path: String in ["brute", "lancer", "shellback", "leviathan"]:
		_teleport(Vector2(9 * TILE, ground_y))
		player.facing = 1
		await _let_go()
		var big := await _spawn_enemy_at("res://enemies/%s.tscn" % path, player.global_position + Vector2(90, -20))
		big.speed = 0.0
		big.global_position.y = 23 * TILE - big.half_size().y - 1.0
		await _frames(3)
		await _tap("arm_3")
		await _frames(25)
		var had := big.arms_on
		Input.action_press("move_left")
		var took := -1
		var slowest := 999.0
		for i in 120:
			await get_tree().physics_frame
			if i > 5 and big.arms_on > 0:
				slowest = minf(slowest, absf(player.velocity.x))
			if big.arms_on == 0:
				took = i
				break
		await _frames(25)
		_check("walking away from a %s: it drags on you (down to %.0f px/s), then lets go after %d frames" % [path, slowest, took],
			had == 1 and took >= 8 and took < 45 and slowest < player.run_speed * 0.75 and player.state == Player.State.NORMAL and player.velocity.x < -player.run_speed * 0.85)
		Input.action_release("move_left")
		big.free()
		await _frames(30)

	# --- the hotbar shows what each arm has grabbed
	var bar: Array[ArmSlot] = []
	for n in level.find_children("*", "", true, false):
		if n is ArmSlot:
			bar.append(n)
	_check("hotbar has a slot per arm", bar.size() == Tools.ARM_SLOTS)
	var rock := PEBBLE_SCENE.instantiate() as Pebble
	level.add_child(rock)
	_teleport(Vector2(4 * TILE, ground_y))
	player.facing = 1
	await _frames(20)
	rock.teleport(player.global_position + Vector2(60, 14))
	await _tap("arm_3")
	await _frames(12)
	_check("grabbing a pebble shows it in that arm's slot", bar[2]._thing.visible and not bar[2]._tool.visible
		and bar[2]._thing._shapes.size() == 1 and not bar[3]._thing.visible)
	await _tap("arm_3")
	await _frames(3)
	_check("...and throwing it clears the slot", not bar[2]._thing.visible and bar[2]._tool.visible)
	rock.queue_free()
	await _frames(40)
	var big := await _spawn_enemy_at("res://enemies/brute.tscn", player.global_position + Vector2(85, 4))
	big.icon = Tools.icon(Tools.SLASH)
	player.facing = 1
	await _tap("arm_3")
	await _frames(6)
	_check("an enemy that needs more arms shows faded, with its own icon if it has one",
		bar[2]._thing.texture == big.icon and bar[2]._thing.modulate.a < 0.9)
	await _tap("arm_4")
	await _frames(6)
	_check("...and fully in both slots once it's lifted", bar[2]._thing.modulate.a == 1.0 and bar[3]._thing.visible)
	big.free()
	await _frames(3)
	_check("...and clears when it's gone", not bar[2]._thing.visible and not bar[3]._thing.visible)
	await _frames(30)

	# --- the menu
	var menu := Game.get_node("ToolMenu") as ToolMenu
	await _menu_tap("menu")
	_check("menu opens and pauses", menu.visible and get_tree().paused)
	_check("lists every tool", menu._tools.size() == Tools.INFO.size())
	await _menu_tap("arm_4")  # the first tool, Slash, is highlighted
	_check("arm key puts the highlighted tool there; the slots swap", Game.loadout[3] == Tools.SLASH and Game.loadout[1] == Tools.NONE)
	await _menu_tap("move_down")
	await _menu_tap("arm_2")
	_check("move down highlights the next tool", Game.loadout[1] == Tools.SHIELD and Game.loadout[0] == Tools.NONE)
	menu._slots[2].pressed.emit()
	menu._tools[0].pressed.emit()
	_check("clicking a slot, then a tool", Game.loadout[2] == Tools.SLASH and Game.loadout[3] == Tools.NONE)
	await _menu_tap("menu")
	_check("closes and unpauses", not menu.visible and not get_tree().paused)
	await _frames(30)
	await _tap("arm_3")
	_check("the arm uses its new tool", player._attack_cd > 0.0 and player._arms[2].state == Player.Tentacle.IDLE)
	Game.equip(0, Tools.SHIELD)
	Game.equip(1, Tools.SLASH)
	_check("back to the starting tools", Game.loadout.slice(0, 4) == ([Tools.SHIELD, Tools.SLASH, Tools.NONE, Tools.NONE] as Array[StringName]))
	player._invuln_t = 0.0
	await _frames(30)


## The menu runs while the game is paused, on idle frames.
func _menu_tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame
	await get_tree().process_frame


func _run_two_tentacles() -> void:
	print("  -- two tentacles, knockback, juggling --")
	var ground_y := 23 * TILE - 21
	player._invuln_t = 10.0

	# --- each key drives its own arm: grab one pebble with each
	var near := PEBBLE_SCENE.instantiate() as Pebble
	var far := PEBBLE_SCENE.instantiate() as Pebble
	level.add_child(near)
	level.add_child(far)
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	near.teleport(Vector2(7 * TILE, 23 * TILE - Pebble.RADIUS - 0.5))
	far.teleport(Vector2(8 * TILE, 23 * TILE - Pebble.RADIUS - 0.5))
	await _frames(40)
	Input.action_press("arm_3")
	await _frames(20)
	_check("tentacle 1 grabs the near pebble", player._arms[2].held == near and near.is_held()
		and player._arms[3].state == Player.Tentacle.IDLE)
	Input.action_press("arm_4")
	await _frames(20)
	_check("tentacle 2 grabs the other one at the same time", player._arms[3].held == far and far.is_held()
		and near.is_held() and player.busy_arms() == 0b1100)
	Input.action_release("arm_3")
	Input.action_release("arm_4")
	await _tap("arm_2")
	_check("...and you can still slash", player._attack_cd > 0.0)
	await _tap("arm_3")
	_check("each arm throws its own pebble", not near.is_held() and near.linear_velocity.length() > 400.0 and far.is_held())
	await _frames(20)
	await _tap("arm_4")
	_check("...always, first press", not far.is_held() and far.linear_velocity.length() > 400.0)
	near.queue_free()
	far.queue_free()
	await _frames(40)

	# --- things carried side by side don't overlap, wherever you point
	var pair: Array[Crawler] = []
	for i in 2:
		pair.append(await _spawn_test_crawler())
		_teleport(pair[i].global_position + Vector2(-95, -9))
		player.facing = 1
		await _frames(int(player.tentacle_cooldown * 60.0) + 2)
		await _tap("arm_%d" % (i + 3))
		await _frames(12)
	for keys: Array in [[], ["move_up"], ["move_left"], ["move_right", "move_up"]]:
		for key: String in keys:
			Input.action_press(key)
		for i in 30:
			for arm in player._arms:
				arm.hold_t = 0.0
			await get_tree().physics_frame
		var boxes: Array[Rect2] = []
		for one in pair:
			boxes.append(Rect2(one.global_position + one.drawn_rect().position, one.drawn_rect().size))
		_check("two enemies held apart, pointing %s" % ("ahead" if keys.is_empty() else str(keys)),
			pair[0].is_held() and pair[1].is_held() and not boxes[0].intersects(boxes[1]))
		if boxes[0].intersects(boxes[1]):
			print("    me %s, %s -> %s, %s -> %s" % [player.global_position, pair[0].global_position, pair[0].hold_point, pair[1].global_position, pair[1].hold_point])
		for key: String in keys:
			Input.action_release(key)
	await _let_go()
	for one in pair:
		one.queue_free()
	await _frames(30)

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
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
	_check("grounded enemy: side slash doesn't lift it (vy %.0f)" % c.velocity.y, c.velocity.y > -1.0)
	await _frames(40)
	_teleport(Vector2(c.global_position.x - 45, ground_y))
	player.facing = 1
	await _frames(5)
	c.take_hit(1, Vector2.UP)  # pop it into the air
	await _frames(4)
	var vy_before := c.velocity.y
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
	# (two frames of sinking after the pop; without the knock-up it'd be ~-130)
	_check("airborne enemy: side slash knocks it up (vy %.0f -> %.0f)" % [vy_before, c.velocity.y],
		c.velocity.y <= -c.air_knock_up + 50.0)
	# and a real thrown pebble does the same, knocking it away from the thrower
	await _frames(60)
	_teleport(Vector2(c.global_position.x - 110, ground_y))
	await _frames(5)
	var rock := PEBBLE_SCENE.instantiate() as Pebble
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
	Input.action_press("arm_3")
	await _frames(30)
	var hp_h := c.health
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
	_check("slashing a held enemy: no recoil (hp %d -> %d, vx %.0f)" % [hp_h, c.health, player.velocity.x],
		c.health < hp_h and c.is_held() and player.velocity.x > -60.0 and player._control_lock_t <= 0.0)
	Input.action_release("arm_3")
	await _let_go()
	c.queue_free()
	await _frames(40)

	# --- slash a pebble on the ground: it flies off and hurts an enemy
	rock = PEBBLE_SCENE.instantiate() as Pebble
	level.add_child(rock)
	_teleport(Vector2(4 * TILE, ground_y))
	player.facing = 1
	await _frames(10)
	rock.teleport(player.global_position + Vector2(40, 21 - Pebble.RADIUS - 0.5))
	c = await _spawn_test_crawler()
	c.global_position.x = player.global_position.x + 220.0
	await _frames(int(player.attack_cooldown * 60.0) + 2)
	hp_c = c.health
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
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
	Input.action_press("arm_3")
	await _frames(20)
	var was_held := rock.is_held()
	await _frames(int(player.attack_cooldown * 60.0))
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
	await _frames(5)
	_check("slashing doesn't knock a held pebble away", was_held and rock.is_held()
		and player._arms[2].state == Player.Tentacle.HOLD)

	# --- something held gets stuck: the arm never stretches past its reach, and
	# pulling on lets go of it instead of holding you there
	rock.set_physics_process(false)  # wedge it in place
	Input.action_release("arm_3")
	Input.action_press("move_left")
	var longest := 0.0
	var pulled := -1
	for i in 90:
		await get_tree().physics_frame
		if not rock.is_held():
			pulled = i
			break
		longest = maxf(longest, player.global_position.distance_to(rock.global_position))
	await _frames(6)
	_check("stuck pebble: the arm stretches to %.0f px (reach %.0f), then lets go and you walk on" % [longest, player.tentacle_range],
		pulled >= 0 and longest <= player.tentacle_range + 4.0 and player.velocity.x < -player.run_speed * 0.5)
	Input.action_release("move_left")
	rock.set_physics_process(true)
	await _frames(10)
	rock.queue_free()
	await _frames(30)

	# --- slashes go where you aim, even into the surface you're on
	_teleport(Vector2(5 * TILE, ground_y))
	await _frames(int(player.attack_cooldown * 60.0) + 5)
	Input.action_press("move_down")
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
	Input.action_release("move_down")
	_check("down + attack on the ground slashes into the floor", player._attack_dir == Vector2.DOWN and player.is_on_floor())
	await _frames(int(player.attack_cooldown * 60.0) + 5)
	_teleport(Vector2(43 * TILE - 12, 15 * TILE))
	await _hold("move_right", 10)
	Input.action_press("move_right")
	await _frames(int(player.attack_cooldown * 60.0) + 2)
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
	_check("on a wall, press toward it: look and slash into the wall (facing %d)" % player.facing,
		player.state == Player.State.CLING and player.facing == 1 and player._attack_dir == Vector2.RIGHT)
	Input.action_release("move_right")
	await _frames(int(player.attack_cooldown * 60.0) + 5)
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
	_check("...and let go of the direction to slash away from it",
		player.state == Player.State.CLING and player._attack_dir == Vector2.LEFT)
	await _frames(int(player.attack_cooldown * 60.0) + 5)
	_teleport(Vector2(9 * TILE + 16, ground_y))
	await _frames(15)
	Input.action_press("move_up")
	Input.action_press("jump")
	await _frames(30)
	Input.action_release("jump")
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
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


func _run_aim_and_lean(ground_y: float) -> void:
	print("  -- target marker, aiming, enemies that fight back, leaning out --")
	player._invuln_t = 120.0
	# --- the marker shows what the next tentacle grabs, and it grabs exactly that
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await _let_go()
	var a := await _spawn_enemy_at("res://enemies/mite.tscn", player.global_position + Vector2(85, 0))
	var b := await _spawn_enemy_at("res://enemies/mite.tscn", player.global_position + Vector2(18, -76))
	for e: Crawler in [a, b]:
		e.gravity = 0.0
		e.speed = 0.0
	await _frames(3)
	_check("marker is on the enemy ahead", player.marker.grab_target == a)
	Input.action_press("move_up")
	await _frames(3)
	var marked := player.marker.grab_target
	await _tap("arm_3")
	await _frames(10)
	Input.action_release("move_up")
	_check("aiming up moves it to the one above, and that's the one grabbed", marked == b and b.is_held() and not a.is_held())
	await _let_go()
	a.free()
	b.free()
	await _frames(5)

	# --- no aim help on slashes and throws: they go where you point
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	var corner := await _spawn_enemy_at("res://enemies/mite.tscn", player.global_position + Vector2(48, -36))
	corner.gravity = 0.0
	corner.speed = 0.0
	await _frames(20)
	corner.global_position = player.global_position + Vector2(48, -36)
	await _frames(1)
	await _tap("arm_2")
	await _frames(6)
	_check("a sideways slash misses an enemy above it", corner.health == corner.max_health)
	corner.free()
	for spot: Vector2 in [Vector2(210, 6), Vector2(120, -75)]:
		_teleport(Vector2(5 * TILE, ground_y))
		player.facing = 1
		await _let_go()
		var rock := PEBBLE_SCENE.instantiate() as Pebble
		rock.position = player.global_position + Vector2(40, 10)
		level.add_child(rock)
		await _frames(2)
		await _tap("arm_3")
		await _frames(25)
		var held := rock.is_held()
		var foe := await _spawn_enemy_at("res://enemies/crawler.tscn", player.global_position + spot)
		foe.gravity = 0.0
		foe.speed = 0.0
		await _tap("arm_3")
		await _frames(45)
		var was_hit := foe.health < foe.max_health
		_check("a rock thrown straight ahead %s the enemy at %s" % ["hits" if was_hit else "misses", spot], held and was_hit == (spot.y > 0.0))
		foe.free()
		rock.queue_free()
		await _frames(10)

	# --- tentacles still help a little: a bit off is fine, way off isn't
	for deg: float in [15.0, 40.0]:
		_teleport(Vector2(5 * TILE, ground_y))
		player.facing = 1
		await _let_go()
		var off := Vector2.from_angle(deg_to_rad(-deg)) * 85.0
		var mark := await _spawn_enemy_at("res://enemies/mite.tscn", player.global_position + off)
		mark.gravity = 0.0
		mark.speed = 0.0
		mark.global_position = player.global_position + off
		await _frames(2)
		await _tap("arm_3")
		await _frames(12)
		_check("tentacle at an enemy %d degrees off: %s" % [deg, "grabs it" if mark.is_held() else "misses"], mark.is_held() == (deg < 20.0))
		await _let_go()
		mark.free()

	# --- healthy enemies fight being held; weak ones don't
	var flew: Array[float] = []
	for hp: int in [28, 5]:
		_teleport(Vector2(3 * TILE, ground_y))
		player.facing = 1
		await _let_go()
		var foe := await _spawn_enemy_at("res://enemies/snapper.tscn", player.global_position + Vector2(70, 4))
		foe.health = hp
		await _tap("arm_3")
		await _frames(8)
		var skewed := 0.0
		for i in 14:
			await get_tree().physics_frame
			skewed = maxf(skewed, absf(foe.visual.skew))
		var got := foe.is_held()
		if hp > 5:
			_check("a healthy enemy squirms in your grip (%.2f)" % skewed, got and skewed > 0.1)
			await _tap("arm_3")
			flew.append(foe.velocity.x)
			await _frames(6)
			_check("...and is on its guard once it's loose", foe.is_wary() and not foe.is_held())
			_teleport(foe.global_position + Vector2(-70, -4))
			await _frames(4)
			await _tap("arm_3")
			await _frames(10)
			_check("a tentacle slips off it", not foe.is_held() and player._arms[2].state != Player.Tentacle.HOLD)
			await _frames(int(foe.wary_time * 60.0))
			_check("...but only for a moment", not foe.is_wary())
		else:
			_check("a weak one hangs still", got and skewed < 0.05)
			foe.throw(Vector2(foe.throw_speed_mult() * player.throw_speed, 0.0))
			flew.append(foe.velocity.x)
			await _frames(2)
			_check("...flies further (%.0f, healthy %.0f px/s) and can be grabbed again right away" % [flew[1], flew[0]],
				flew[1] > flew[0] * 1.6 and not foe.is_wary())
		await _let_go()
		foe.free()
		await _frames(20)

	# --- a planted tentacle lets you lean out from the wall and swings you back
	_teleport(Vector2(41 * TILE, 15 * TILE))
	Input.action_press("move_right")
	await _tap("arm_3")
	for i in 40:
		await get_tree().physics_frame
		if player.state == Player.State.CLING:
			break
	Input.action_release("move_right")
	await _frames(int(player.wrap_grace * 60.0) + 4)
	var home := player.global_position
	_check("the tentacle stays planted on a normal wall", player.state == Player.State.CLING and player._grips == ([player._arms[2]] as Array[Player.Arm]))
	await _hold("move_left", 45)
	var out := home.x - player.global_position.x
	_check("holding away leans out without letting go (%.0f px)" % out,
		player.state == Player.State.LEAN and out > 40.0 and out < player.lean_reach + 6.0)
	Input.action_press("move_left")
	await _tap("arm_2")
	_check("can slash while leaning out", player._attack_t > 0.0 and player.state == Player.State.LEAN)
	Input.action_release("move_left")
	await _frames(45)
	_check("letting go swings back onto the wall", player.state == Player.State.CLING and player.global_position.distance_to(home) < 6.0)
	await _hold("move_left", 30)
	await _tap("jump")
	_check("jump leaves the wall and frees the arm", player.state == Player.State.NORMAL and player.velocity.y < 0.0
		and player.velocity.x < 0.0 and player._grips.is_empty())
	await _frames(60)

	# --- both arms thrown at a wall at once: pulled there once, both stay on it
	_teleport(Vector2(41 * TILE, 15 * TILE))
	Input.action_press("move_right")
	Input.action_press("arm_4")
	await _tap("arm_3")
	Input.action_release("arm_4")
	await _frames(30)
	_check("two arms thrown at a wall both stay planted", player.state == Player.State.CLING and player._grips.size() == 2)
	Input.action_release("move_right")
	await _hold("move_left", 30)
	var out2 := player.state == Player.State.LEAN
	await _tap("arm_4")
	await _frames(2)
	_check("leaning out: one arm letting go leaves you on the other", out2 and player.state == Player.State.LEAN and player._grips.size() == 1)
	await _let_go()
	await _frames(60)

	# --- up off the ground on planted arms, and down from a ceiling
	_teleport(Vector2(5 * TILE, ground_y))
	await _let_go()
	Input.action_press("move_down")
	await _tap("arm_3")
	await _tap("arm_4")
	Input.action_release("move_down")
	await _frames(15)
	var ground := player.global_position
	await _hold("move_up", 40)
	var risen := ground.y - player.global_position.y
	_check("planted on the ground: hold up to rise off it (%.0f px)" % risen,
		player.state == Player.State.LEAN and player._grips.size() == 2 and risen > 40.0 and risen < player.lean_reach + 6.0)
	Input.action_press("move_up")
	await _hold("move_right", 40)
	var walked := player.global_position - ground
	Input.action_release("move_up")
	_check("two arms: walks along up there, ducking under the ledge (%.0f px, %.0f px up)" % [walked.x, -walked.y],
		player.state == Player.State.LEAN and walked.x > 120.0 and walked.y < -25.0)
	await _frames(50)
	_check("letting go sets you back down where you are, still attached", player.state == Player.State.NORMAL and player.is_on_floor()
		and player._grips.size() == 2 and player.global_position.x - ground.x > 110.0)
	_teleport(Vector2(5 * TILE, ground_y))  # clear of the ledge again
	await _let_go()
	Input.action_press("move_down")
	await _tap("arm_3")
	Input.action_release("move_down")
	await _frames(12)
	await _hold("move_up", 20)
	await _hold("jump", 12)  # (a quick tap is a small hop)
	_check("jumping from up there frees them", player.velocity.y < -100.0 and player._grips.is_empty())
	await _frames(80)
	await _hold("move_up", 15)
	_check("without planted arms, up does nothing on the ground", player.state == Player.State.NORMAL and player.is_on_floor())
	_teleport(Vector2(9 * TILE + 16, ground_y))
	await _frames(10)
	Input.action_press("move_up")
	Input.action_press("jump")
	await _frames(30)
	Input.action_release("jump")
	await _tap("arm_3")
	await _frames(12)
	Input.action_release("move_up")
	var roof := player.global_position
	Input.action_press("move_right")
	await _hold("move_down", 35)
	Input.action_release("move_right")
	var hung := player.global_position - roof
	_check("planted on a ceiling: lean down, sideways too (%.0f, %.0f)" % [hung.x, hung.y],
		player.state == Player.State.LEAN and hung.y > 30.0 and hung.x > 20.0)
	await _frames(50)
	_check("...and back up to it", player.state == Player.State.CEILING and player._grips.size() == 1)
	await _let_go()
	await _tap("jump")
	await _frames(60)

	# --- one arm can't walk: it only leans
	_teleport(Vector2(5 * TILE, ground_y))
	await _let_go()
	Input.action_press("move_down")
	await _tap("arm_3")
	Input.action_release("move_down")
	await _frames(12)
	Input.action_press("move_up")
	await _hold("move_right", 60)
	Input.action_release("move_up")
	_check("one arm only leans out (%.0f px)" % (player.global_position.x - 5 * TILE),
		player.state == Player.State.LEAN and player.global_position.x - 5 * TILE < player.lean_reach + 6.0)
	await _let_go()
	await _frames(40)

	# --- walking on tentacles stops at the spike pit instead of going into it
	_teleport(Vector2(10 * TILE, ground_y))
	Input.action_press("move_down")
	await _tap("arm_3")
	await _tap("arm_4")
	Input.action_release("move_down")
	await _frames(12)
	var health_before := player.health
	Input.action_press("move_up")
	await _hold("move_right", 90)
	_check("walking up there stops at the edge of the pit (x %.0f, edge at %d)" % [player.global_position.x, 13 * TILE],
		player.state == Player.State.LEAN and player.health == health_before
		and player.global_position.x > 13 * TILE - 10 and player.global_position.x < 13 * TILE + 45)
	Input.action_release("move_up")
	await _let_go()
	await _frames(40)

	# --- along a wall, off it
	_teleport(Vector2(41 * TILE, 16 * TILE))
	Input.action_press("move_right")
	Input.action_press("arm_4")
	await _tap("arm_3")
	Input.action_release("arm_4")
	await _frames(12)
	Input.action_release("move_right")
	await _frames(20)
	var off_wall := player.global_position
	Input.action_press("move_left")
	await _hold("move_up", 50)
	Input.action_release("move_left")
	_check("two arms on a wall: climbs %.0f px while %.0f px off it" % [off_wall.y - player.global_position.y, off_wall.x - player.global_position.x],
		player.state == Player.State.LEAN and off_wall.y - player.global_position.y > 120.0 and off_wall.x - player.global_position.x > 35.0)
	await _let_go()
	await _frames(60)

	# --- between floor and ceiling (on the upper platform)
	_teleport(Vector2(5 * TILE, 6 * TILE - 21))
	await _frames(10)
	Input.action_press("move_down")
	await _tap("arm_3")
	Input.action_release("move_down")
	await _frames(12)
	Input.action_press("move_up")
	await _tap("arm_4")
	Input.action_release("move_up")
	await _frames(40)
	var mid_y := (player._span_lo + player._span_hi) * 0.5
	_check("an arm thrown up from the floor holds you between floor and ceiling (%.0f px high)" % (player._span_hi - player._span_lo),
		player.state == Player.State.SPAN and player._span_axis == Vector2.DOWN and absf(player.global_position.y - mid_y) < 4.0)
	var from_x := player.global_position.x
	var highest := 0.0
	var lowest := 0.0
	Input.action_press("move_right")
	for i in 50:
		await get_tree().physics_frame
		highest = minf(highest, player.global_position.y - mid_y)
		lowest = maxf(lowest, player.global_position.y - mid_y)
	Input.action_release("move_right")
	_check("moves along between them (%.0f px), swinging %.0f px up and %.0f down" % [player.global_position.x - from_x, -highest, lowest],
		player.state == Player.State.SPAN and absf(player.global_position.x - from_x - player.run_speed * 50.0 / 60.0) < 30.0 and highest < -6.0 and lowest > 6.0)
	await _tap("arm_3")
	await _frames(50)
	_check("letting go of the floor pulls you up to the ceiling", player.state == Player.State.CEILING and player._grips.size() == 1)
	await _let_go()
	await _tap("jump")
	await _frames(80)

	# --- one arm on each wall of the shaft: climb between them, swinging
	for n in level.get_children():
		if n is Snack and absf(n.global_position.x - 40 * TILE) < 100.0:
			n.queue_free()  # it would catch the critter in there instead
	_teleport(Vector2(41 * TILE, 16 * TILE))
	Input.action_press("move_right")
	await _tap("arm_3")
	await _frames(12)
	Input.action_release("move_right")
	await _frames(20)
	await _tap("arm_4")  # no direction: away from the wall you're on
	await _frames(35)
	var middle := (player._span_lo + player._span_hi) * 0.5
	_check("an arm thrown across from your wall holds you between both (%.0f px wide)" % (player._span_hi - player._span_lo),
		player.state == Player.State.SPAN and player._grips.size() == 2 and absf(player.global_position.x - middle) < 4.0)
	await _frames(30)
	var from_y := player.global_position.y
	Input.action_press("move_up")
	var left_most := 0.0
	var right_most := 0.0
	for i in 60:
		await get_tree().physics_frame
		left_most = minf(left_most, player.global_position.x - middle)
		right_most = maxf(right_most, player.global_position.x - middle)
	Input.action_release("move_up")
	_check("climbs up between them (%.0f px in a second), swinging %.0f px left and %.0f right" % [
		from_y - player.global_position.y, -left_most, right_most],
		player.state == Player.State.SPAN and absf(from_y - player.global_position.y - player.climb_up_speed) < 25.0 and left_most < -6.0 and right_most > 6.0)
	await _hold("move_down", 20)
	await _hold("move_left", 25)
	_check("left moves over toward the left wall", player.state == Player.State.SPAN and player.global_position.x < middle - 25.0)
	await _tap("arm_3")
	await _frames(45)
	_check("letting go of the right wall swings you onto the left one", player.state == Player.State.CLING
		and player._wall_dir == -1 and player._grips.size() == 1)
	await _tap("arm_3")
	await _frames(30)
	var again := player.state == Player.State.SPAN
	await _tap("jump")
	_check("jump lets go of both", again and player.state == Player.State.NORMAL and player._grips.is_empty() and player.velocity.y < 0.0)
	await _frames(70)

	# --- pressing the planted arm again lets go; without a tentacle nothing changed
	_teleport(Vector2(41 * TILE, 15 * TILE))
	Input.action_press("move_right")
	await _tap("arm_3")
	await _frames(40)
	Input.action_release("move_right")
	await _hold("move_left", 30)
	var leaning := player.state == Player.State.LEAN
	await _tap("arm_3")
	await _frames(2)
	_check("pressing its arm again lets go", leaning and player.state == Player.State.NORMAL and player._grips.is_empty())
	await _frames(60)
	_teleport(Vector2(43 * TILE - 12, 14 * TILE))
	await _hold("move_right", 15)
	var clung := player.state == Player.State.CLING
	await _hold("move_left", 4)
	_check("clinging without a tentacle still lets go straight away", clung and player.state == Player.State.NORMAL)
	await _frames(60)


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
	Input.action_press("arm_3")
	await _frames(30)
	var gap := c.global_position.x - player.global_position.x
	_check("holding the tentacle grabs the enemy", c.is_held() and player._arms[2].state == Player.Tentacle.HOLD)
	_check("held enemy pinned in slash range (%.0f px)" % gap, gap > 25.0 and gap < 70.0)
	# slash the enemy you're holding
	var hp := c.health
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
	await _frames(10)
	_check("slash an enemy while holding it (%d -> %d)" % [hp, c.health], c.health < hp and c.is_held())
	Input.action_release("arm_3")
	await _tap("arm_3")
	_check("pressing again throws it", is_instance_valid(c) and not c.is_held())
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
	Input.action_press("arm_3")
	var eaten := false
	var chew_start := -1
	var chew_frames := 0
	for i in 60 + int(player.eat_time * 60.0):
		await get_tree().physics_frame
		if chew_start < 0 and player._arms[2].eat_t > 0.0:
			chew_start = i
		if not is_instance_valid(c) or c.is_queued_for_deletion():
			eaten = true
			chew_frames = i - chew_start
			break
	Input.action_release("arm_3")
	_check("holding a weak enemy eats it", eaten)
	_check("eating isn't instant: chewed for %.2f s" % (chew_frames / 60.0),
		chew_start >= 0 and chew_frames >= int(player.eat_time * 60.0) - 2)
	_check("eating heals a mask (2 -> %d)" % player.health, player.health == 3)
	_check("eating also refills plenty of ink (%.0f)" % player.ink, player.ink >= 40.0)
	player.health = 99

	# --- while chewing: slow, and no slashing or tentacles until it's down
	c = await _spawn_test_crawler()
	c.health = 4
	_teleport(c.global_position + Vector2(-90, -9))
	player.facing = 1
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("arm_3")
	for i in 60:
		await get_tree().physics_frame
		if player._is_eating():
			break
	Input.action_press("move_left")
	await _frames(20)
	var chew_v := absf(player.velocity.x)
	Input.action_press("arm_2")
	Input.action_press("arm_4")
	await _frames(3)
	_check("chewing: you crawl along (%.0f px/s vs %.0f)" % [chew_v, player.run_speed],
		player._is_eating() and chew_v > 20.0 and chew_v < player.run_speed * 0.4)
	_check("chewing: can't slash", player._is_eating() and player._attack_cd <= 0.0)
	_check("chewing: can't throw the other tentacle", player._is_eating() and player._arms[3].state == Player.Tentacle.IDLE)
	Input.action_release("arm_2")
	Input.action_release("arm_4")
	var chew_y := player.global_position.y
	var chew_peak := chew_y
	Input.action_press("jump")
	for i in 20:
		await get_tree().physics_frame
		chew_peak = minf(chew_peak, player.global_position.y)
	Input.action_release("jump")
	_check("chewing: only a tiny hop (%.0f px vs %.0f)" % [chew_y - chew_peak, player.jump_height],
		player._is_eating() and chew_y - chew_peak > 3.0 and chew_y - chew_peak < player.jump_height * 0.25)
	for i in 90:
		await get_tree().physics_frame
		if not player._is_eating():
			break
	Input.action_release("arm_3")
	await _frames(30)
	_check("...full speed again once it's eaten (%.0f px/s)" % absf(player.velocity.x),
		not is_instance_valid(c) and absf(player.velocity.x) > player.run_speed * 0.9)
	Input.action_release("move_left")
	await _frames(20)
	Input.action_press("arm_2")
	await _frames(2)
	_check("...and you can slash again", player._attack_cd > 0.0)
	Input.action_release("arm_2")
	await _frames(30)

	# --- slashing an enemy refills ink
	c = await _spawn_test_crawler()
	_teleport(c.global_position + Vector2(-50, -9))
	player.facing = 1
	player.ink = 20.0
	await _frames(int(player.tentacle_cooldown * 60.0) + 2)  # shared delay from the tentacle
	Input.action_press("arm_2")
	await _frames(2)
	Input.action_release("arm_2")
	await _frames(5)
	_check("slash hit refills ink (20 -> %.0f)" % player.ink, is_equal_approx(player.ink, 20.0 + player.ink_per_hit))
	c.queue_free()
	await _frames(30)

	# --- healthy enemies wriggle free eventually
	c = await _spawn_test_crawler()
	_teleport(c.global_position + Vector2(-95, -9))
	player.facing = 1
	await _frames(1)
	Input.action_press("arm_3")
	await _frames(int(c.struggle_time * 60.0) - 10)
	var still_held := c.is_held()
	await _frames(30)
	_check("healthy enemy wriggles free after %.1f s" % c.struggle_time,
		still_held and is_instance_valid(c) and not c.is_held() and c.struggle_time <= 1.5)
	Input.action_release("arm_3")
	await _let_go()
	c.queue_free()
	player._invuln_t = 0.0


func _run_dash_and_planted() -> void:
	print("  -- held dash & running on tentacles --")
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

	# --- arms planted on the ground while you run: faster with each, up to four
	for i in 4:
		Game.equip(i, Tools.NONE)
	_teleport(Vector2(3 * TILE, 23 * TILE - 21))
	await _let_go()
	player.facing = 1
	Input.action_press("move_down")
	for i in 4:
		await _tap("arm_%d" % (i + 1))
	Input.action_release("move_down")
	await _frames(12)
	var planted := player._grips.size()
	Input.action_press("move_right")
	await _frames(30)
	var top := player.velocity.x
	var stretched := 0.0
	for i in 10:
		await get_tree().physics_frame
		for arm in player._grips:
			stretched = maxf(stretched, (arm.anchor - player.global_position).length())
	_check("four arms on the ground: %.0f px/s (running is %.0f)" % [top, player.run_speed],
		planted == 4 and absf(top - player.run_speed * 2.6) < 20.0)
	_check("they step along with you (never further than %.0f px)" % stretched, stretched < 85.0 and player._grips.size() == 4)
	await _tap("jump")
	await _frames(14)
	_check("jumping frees them, but keeps the speed (%.0f)" % player.velocity.x,
		player._grips.is_empty() and player.velocity.x > player.run_speed * 1.4)
	Input.action_release("move_right")
	await _frames(70)

	# --- pressing down + forward while running plants one without stopping
	_teleport(Vector2(3 * TILE, 23 * TILE - 21))
	await _let_go()
	Input.action_press("move_right")
	await _frames(20)
	Input.action_press("move_down")
	await _tap("arm_3")
	Input.action_release("move_down")
	await _frames(25)
	_check("down + arm while running plants it on the move (%.0f)" % player.velocity.x,
		player._grips.size() == 1 and absf(player.velocity.x - player.run_speed * 1.4) < 8.0)
	Input.action_release("move_right")
	await _let_go()
	Game.equip(0, Tools.SHIELD)
	Game.equip(1, Tools.SLASH)
	await _frames(40)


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
