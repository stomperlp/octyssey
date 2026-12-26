extends TestCase
## Automated playtest: loads the test room (tests/test_room.tscn, open it to see what is where), presses buttons, and checks that each
## mechanic behaves. Run headless with:
##   godot --headless --path . res://tests/player_test.tscn

const TILE := 32
const PEBBLE_SCENE := preload("res://world/pebble.tscn")
const SNACK_SCENE := preload("res://world/snack.tscn")

var level: Node2D
var player: Player


func _ready() -> void:
	level = (load("res://tests/test_room.tscn") as PackedScene).instantiate()
	add_child(level)
	await frames(30)
	player = _find_player()
	player.health = 99  # tests shouldn't die and reload the scene
	for n in level.get_children():
		if n is Creature and n.floats:
			n.free()  # they'd come over and join in
		elif n is Spot:
			(n as Spot).on = false  # up is for climbing here, not for leaving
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
	await _run_tangles()
	await _run_water()
	await _run_mushrooms()
	await _run_invulnerable()
	finish()


func _run() -> void:
	# --- settings.cfg drives the controls
	check("controls loaded from settings.cfg (jump = %s)" % Settings.keys_text("jump"), Settings.keys_text("jump") == "Space/Z")
	check("every action has bindings", Settings.GAMEPLAY_ACTIONS.all(func(a): return InputMap.action_get_events(a).size() > 0))

	# --- spawn
	check("player spawned and standing", player != null and player.is_on_floor())

	# --- run
	var x0 := player.global_position.x
	await hold("move_right", 30)
	var dx := player.global_position.x - x0
	check("runs right (moved %.0f px in 0.5 s)" % dx, dx > player.run_speed * 0.33)
	await frames(20)

	# --- full jump height (open space at column 13, away from low platforms)
	_teleport(Vector2(12 * TILE + 16, 23 * TILE - 21))
	await frames(20)
	var floor_y := player.global_position.y
	var peak := floor_y
	Input.action_press("jump")
	for i in 40:
		await get_tree().physics_frame
		peak = minf(peak, player.global_position.y)
	Input.action_release("jump")
	await frames(40)
	check("full jump ~%.0f px (got %.0f), enough for a 4-tile platform" % [player.jump_height, floor_y - peak],
		absf(floor_y - peak - player.jump_height) < 15.0 and floor_y - peak > 4 * TILE)

	# --- short hop
	await until(func() -> bool: return player.is_on_floor(), 60)  # (in the air it would be a second jump)
	await frames(5)
	peak = floor_y
	Input.action_press("jump")
	await frames(3)
	Input.action_release("jump")
	for i in 40:
		await get_tree().physics_frame
		peak = minf(peak, player.global_position.y)
	check("tap jump is a short hop (got %.0f)" % (floor_y - peak), floor_y - peak < 80.0)
	await frames(30)

	# --- dash
	x0 = player.global_position.x
	Input.action_press("dash")
	await frames(2)
	Input.action_release("dash")
	check("dash state entered", player.state == Player.State.DASH)
	await frames(16)
	dx = player.global_position.x - x0
	check("dash covers distance (%.0f px)" % dx, dx > 90.0)
	await frames(75)  # it may have ended up in the spike pit: let the respawn finish

	# --- wall cling in the shaft (right wall face is at x = 43 * TILE)
	player._invuln_t = 10.0  # the block-top crawler mustn't knock us off mid-climb
	_teleport(Vector2(43 * TILE - 12, 15 * TILE))
	await hold("move_right", 10)
	check("clings to wall", player.state == Player.State.CLING)
	Input.action_press("move_right")
	var y0 := player.global_position.y
	await hold("move_up", 30)
	check("climbs up (%.0f px)" % (y0 - player.global_position.y), y0 - player.global_position.y > 60.0)
	# climb to the top and pop onto the ledge; let go once we're over it
	Input.action_press("move_up")
	for i in 200:
		await get_tree().physics_frame
		if player.state == Player.State.NORMAL:
			break
	Input.action_release("move_up")
	Input.action_release("move_right")
	await frames(60)
	check("climbed onto the block top (y=%.0f, on floor=%s)" % [player.global_position.y, player.is_on_floor()],
		player.is_on_floor() and player.global_position.y < 6 * TILE)
	player._invuln_t = 0.0

	# --- wall jump
	_teleport(Vector2(43 * TILE - 12, 15 * TILE))
	await hold("move_right", 10)
	Input.action_press("jump")
	await frames(2)
	Input.action_release("jump")
	check("wall jump leaps away (vx=%.0f)" % player.velocity.x, player.velocity.x < -100.0 and player.velocity.y < 0.0)
	await frames(60)

	# --- cling off
	Game.set_unlocked(Abilities.WALL_CLING, not Game.has(Abilities.WALL_CLING))
	_teleport(Vector2(43 * TILE - 12, 15 * TILE))
	await hold("move_right", 10)
	check("no cling when ability is off", player.state != Player.State.CLING)
	Game.set_unlocked(Abilities.WALL_CLING, not Game.has(Abilities.WALL_CLING))
	await frames(60)

	# --- attack an enemy
	check("level crawlers exist", _find_crawler() != null)
	var crawler := await _spawn_test_crawler()
	if crawler:
		var hp := crawler.health
		_teleport(crawler.global_position + Vector2(-50, -9))
		player.facing = 1
		await frames(2)
		Input.action_press("arm_2")
		await frames(1)
		Input.action_release("arm_2")
		await frames(5)
		check("slash damages crawler (%d -> %d)" % [hp, crawler.health], crawler.health < hp)
		crawler.queue_free()
		await frames(30)

	# --- spikes: fall into the pit
	_teleport(Vector2(5 * TILE, 22 * TILE - 21))
	await frames(20)
	var safe := player.global_position
	var hp_before := player.health
	_teleport(Vector2(20 * TILE, 21 * TILE))
	player._invuln_t = 0.0
	await frames(80)
	check("spikes cost a mask (%d -> %d)" % [hp_before, player.health], player.health == hp_before - 1)
	player._invuln_t = 0.0
	check("respawned on safe ground", player.global_position.distance_to(safe) < 200.0 and player.is_on_floor())

	# --- pogo off spikes
	_teleport(Vector2(20 * TILE, 22 * TILE))
	player.velocity = Vector2(0, 200)
	Input.action_press("move_down")
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	Input.action_release("move_down")
	var bounced := false
	for i in 10:
		await get_tree().physics_frame
		if player.velocity.y < -230.0:
			bounced = true
	check("down-slash pogos off spikes", bounced)
	await frames(60)

	# --- enemy contact damage
	crawler = await _spawn_test_crawler()
	if crawler:
		player._invuln_t = 0.0
		var h := player.health
		_teleport(crawler.global_position + Vector2(0, -9))
		await frames(5)
		check("touching an enemy hurts (%d -> %d)" % [h, player.health], player.health < h)
		crawler.queue_free()
		await frames(60)


func _run_octopus() -> void:
	print("  -- octopus moves --")
	var ground_y := 23 * TILE - 21

	# --- watery sinking: a fall starts slow and builds up
	_teleport(Vector2(18 * TILE, 3 * TILE))  # open water above the spike pit
	var fy0 := player.global_position.y
	await frames(15)
	var early_drop := player.global_position.y - fy0
	await frames(45)
	var sink_speed := player.velocity.y
	check("first quarter-second of a fall is gentle (%.0f px)" % early_drop, early_drop > 2.0 and early_drop < 25.0)
	check("then settles into a steady sink (%.0f px/s)" % sink_speed, sink_speed > 180.0 and sink_speed <= player.max_fall_speed)
	await frames(60)

	# --- 8-way dash
	_teleport(Vector2(12 * TILE + 16, ground_y))
	await frames(20)
	var p0 := player.global_position
	Input.action_press("move_up")
	Input.action_press("dash")
	await frames(2)
	Input.action_release("dash")
	await frames(16)
	Input.action_release("move_up")
	check("up-dash rises (%.0f px)" % (p0.y - player.global_position.y), p0.y - player.global_position.y > 80.0)
	await frames(60)

	_teleport(Vector2(12 * TILE + 16, ground_y))
	await frames(20)
	p0 = player.global_position
	Input.action_press("move_right")
	Input.action_press("move_up")
	Input.action_press("dash")
	await frames(2)
	Input.action_release("dash")
	await frames(16)
	Input.action_release("move_up")
	Input.action_release("move_right")
	var d := player.global_position - p0
	check("diagonal dash goes up-right (%.0f, %.0f)" % [d.x, d.y], d.x > 50.0 and d.y < -50.0)
	await frames(60)

	# --- all the way round the platform at row 19 (cols 7-11) on one planted tentacle
	_teleport(Vector2(12 * TILE - 12, 19 * TILE - 21))
	await _let_go()
	check("standing on the small platform", player.is_on_floor())
	await hold("move_down", 20)
	check("down at the edge does nothing without a planted tentacle", player.state == Player.State.NORMAL and player.is_on_floor())
	_teleport(Vector2(10 * TILE, 19 * TILE - 21))
	await frames(10)
	Input.action_press("move_down")
	await tap("arm_3")
	await frames(10)
	check("planting an arm doesn't take you over the edge", player.state == Player.State.NORMAL)
	Input.action_release("move_down")
	await frames(3)
	var biggest := [0.0]
	Input.action_press("move_right")
	Input.action_press("move_down")
	check("down at the edge: swings round onto the side", await _until_state(Player.State.CLING, 60, biggest) and player._wall_dir == -1)
	await frames(4)
	check("...and the key that took you there doesn't pull you off it (%s)" % Player.State.keys()[player.state],
		player.state in [Player.State.CLING, Player.State.CORNER])  # (it's a thin platform: already on to the next one)
	Input.action_release("move_right")
	check("keep going down: round onto the underside", await _until_state(Player.State.CEILING, 60, biggest))
	Input.action_release("move_down")
	await frames(3)
	var x1 := player.global_position.x
	Input.action_press("move_left")
	await frames(20)
	check("crawls along the ceiling (%.0f px)" % (x1 - player.global_position.x),
		player.state == Player.State.CEILING and x1 - player.global_position.x > 40.0)
	check("keep going left: round onto the far side", await _until_state(Player.State.CLING, 90, biggest) and player._wall_dir == 1)
	Input.action_release("move_left")
	Input.action_press("move_up")
	await _until_state(Player.State.CORNER, 60, biggest)
	check("up: back round onto the top", await _until_state(Player.State.NORMAL, 60, biggest) and player.global_position.y < 19 * TILE)
	await frames(15)
	Input.action_release("move_up")
	check("...standing on it, the tentacle still attached", player.state == Player.State.NORMAL and player.is_on_floor()
		and player.grips.arms.size() == 1)
	check("never jumps: at most %.0f px in a frame" % biggest[0], biggest[0] < 9.0)
	await _let_go()
	await frames(20)

	# --- the same while up on two tentacles
	_teleport(Vector2(10 * TILE, 19 * TILE - 21))
	await frames(10)
	Input.action_press("move_down")
	await tap("arm_3")
	await tap("arm_4")
	Input.action_release("move_down")
	await frames(12)
	biggest = [0.0]
	Input.action_press("move_up")
	await frames(20)
	Input.action_press("move_right")
	for i in 70:
		await _until_state(Player.State.FROZEN, 1, biggest)
	check("walking on two arms goes round the corner too (off the side by %.0f px, %.0f px a frame)" % [player.global_position.x - 12 * TILE, biggest[0]],
		player.state == Player.State.LEAN and player.grips.lean_away == Vector2.RIGHT and player.global_position.x > 12 * TILE + 40 and biggest[0] < 9.0)
	Input.action_release("move_up")
	Input.action_release("move_right")
	await _until_state(Player.State.CLING, 60, biggest)
	check("...and letting go puts you on the side", player.state == Player.State.CLING and player.grips.arms.size() == 2)
	await _let_go()
	await frames(60)

	# --- jump into a ceiling holding up, then tap down to drop
	_teleport(Vector2(9 * TILE + 16, ground_y))
	await frames(15)
	Input.action_press("move_up")
	Input.action_press("jump")
	await frames(30)
	Input.action_release("jump")
	Input.action_release("move_up")
	await frames(5)
	check("jump + hold up sticks to the ceiling", player.state == Player.State.CEILING)
	Input.action_press("move_down")
	await frames(10)
	Input.action_release("move_down")
	await frames(5)
	check("pressing down does NOT let go of the ceiling", player.state == Player.State.CEILING)
	Input.action_press("jump")
	await frames(2)
	Input.action_release("jump")
	await frames(20)
	check("jump lets go of the ceiling", player.state == Player.State.NORMAL)
	await frames(30)

	# --- crawl the low ceiling over the spike strip (top right)
	_teleport(Vector2(49 * TILE, 6 * TILE - 21))
	player._invuln_t = 10.0
	await frames(15)
	Input.action_press("move_up")
	Input.action_press("jump")
	await frames(20)
	Input.action_release("jump")
	Input.action_release("move_up")
	Input.action_press("move_right")
	await frames(300)
	Input.action_release("move_right")
	await frames(40)
	check("crossed the spike strip on the ceiling (x=%.0f)" % player.global_position.x,
		player.global_position.x > 66 * TILE and player.state == Player.State.NORMAL and player.is_on_floor())
	player._invuln_t = 0.0

	# --- tentacle grapple to a wall (shaft, right wall ~80 px away)
	_teleport(Vector2(40 * TILE + 16, 15 * TILE))
	player.facing = 1
	Input.action_press("arm_3")
	await frames(2)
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
	check("tentacle grapples to the wall", grappled)
	check("arrives clinging to it", clung and player._wall_dir == 1)
	await frames(30)

	# --- tentacle out of range does nothing
	_teleport(Vector2(12 * TILE + 16, ground_y))
	await frames(15)
	player.facing = 1
	Input.action_press("arm_3")
	await frames(2)
	Input.action_release("arm_3")
	await frames(20)
	check("tentacle with nothing in range just retracts", player.state == Player.State.NORMAL)


	# --- dash has a wind-up before it moves
	_teleport(Vector2(12 * TILE + 16, ground_y))
	await frames(20)
	var wx := player.global_position.x
	player.facing = -1
	Input.action_press("dash")
	await frames(3)
	Input.action_release("dash")
	check("dash winds up first (moved %.0f px in 3 frames)" % absf(player.global_position.x - wx),
		player.state == Player.State.DASH and absf(player.global_position.x - wx) < 8.0)
	await frames(40)

	# --- walk straight onto a wall (left border wall, start area)
	_teleport(Vector2(1 * TILE + 12, ground_y))
	await frames(10)
	var y_w := player.global_position.y
	await hold("move_left", 20)
	check("walks onto a wall without jumping (rose %.0f px)" % (y_w - player.global_position.y),
		player.state == Player.State.CLING and y_w - player.global_position.y > 30.0)
	await frames(5)

	# --- planks: chamber entrance, row 19 cols 46-48
	var plank_top := 19 * TILE
	_teleport(Vector2(47 * TILE + 16, ground_y))  # clear of the overhang, which it would catch
	await frames(10)
	Input.action_press("move_up")
	Input.action_press("arm_3")
	await frames(2)
	Input.action_release("arm_3")
	Input.action_release("move_up")
	await frames(20)
	check("tentacle passes through planks", player.state == Player.State.NORMAL and player.is_on_floor())
	Input.action_press("jump")
	await frames(45)
	Input.action_release("jump")
	await frames(45)
	check("jumps up through a plank and lands on it (y=%.0f)" % player.global_position.y,
		player.is_on_floor() and player.global_position.y < plank_top)
	Input.action_press("move_down")
	Input.action_press("jump")
	await frames(3)
	Input.action_release("jump")
	Input.action_release("move_down")
	await frames(60)
	check("down + jump drops through the plank, carried rock and all", player.is_on_floor() and player.global_position.y > plank_top + 20)

	await _let_go()

	# --- hooks: ring at col 48 row 15 is right above the plank's end
	_teleport(Vector2(48 * TILE + 16, plank_top - 21))
	await frames(10)
	check("standing on the entrance plank", player.is_on_floor())
	Input.action_press("move_up")
	Input.action_press("arm_3")
	await frames(2)
	Input.action_release("arm_3")
	Input.action_release("move_up")
	var hung := false
	for i in 40:
		await get_tree().physics_frame
		if player.state == Player.State.HANG:
			hung = true
			break
	await frames(10)
	check("tentacle hooks the ring and hangs from it", hung and player.state == Player.State.HANG
		and absf(player.global_position.x - (48 * TILE + 16)) < 4.0)
	Input.action_press("move_right")
	await tap("arm_4")
	await frames(20)
	await tap("arm_3")  # hand over hand: the first arm lets go
	var chained := false
	for i in 40:
		await get_tree().physics_frame
		if player.state == Player.State.HANG and absf(player.global_position.x - (51 * TILE + 16)) < 6.0:
			chained = true
			break
	Input.action_release("move_right")
	check("swings on to the next ring", chained)
	Input.action_press("jump")
	await frames(3)
	Input.action_release("jump")
	check("jump launches off the ring", player.state == Player.State.NORMAL and player.velocity.y < 0.0)
	await frames(90)

	# --- two tentacles on two rings: hang in the middle, between them
	_teleport(Vector2(48 * TILE + 16, plank_top - 21))
	await frames(int(player.tentacle_cooldown * 60.0) + 5)
	Input.action_press("move_up")
	Input.action_press("arm_3")
	await frames(2)
	Input.action_release("arm_3")
	Input.action_release("move_up")
	await frames(30)
	Input.action_press("move_right")
	Input.action_press("arm_4")
	await frames(2)
	Input.action_release("arm_4")
	Input.action_release("move_right")
	await frames(40)
	var mid := Vector2(49.5 * TILE + 16, 15 * TILE + 16)
	check("both tentacles hooked: hang halfway between the rings (%.0f, %.0f) vs (%.0f, %.0f)" % [
		player.global_position.x, player.global_position.y, mid.x, mid.y],
		player.state == Player.State.HANG and player.global_position.distance_to(mid) < 8.0
		and player._arms[2].grappling and player._arms[3].grappling)
	# tentacle 1 lets go: tentacle 2 takes the weight, you swing under its ring
	await tap("arm_3")
	var swung := false
	for i in 50:
		await get_tree().physics_frame
		if player.state == Player.State.HANG and absf(player.global_position.x - (51 * TILE + 16)) < 6.0:
			swung = true
			break
	check("let go with one: swing over to hang from the other", swung and player._arms[3].grappling
		and not player._arms[2].grappling)
	Input.action_press("jump")
	await frames(3)
	Input.action_release("jump")
	check("jump lets go of everything", player.state == Player.State.NORMAL
		and player._arms.all(func(a): return not a.grappling))
	await frames(90)

	# --- can't stand on a hook: fall straight through it
	_teleport(Vector2(54 * TILE + 16, 14 * TILE))
	await frames(60)
	check("hooks aren't solid (fell to y=%.0f)" % player.global_position.y, player.global_position.y > 16 * TILE)
	await frames(60)

	# --- a jump pushes off smoothly instead of hitting top speed in one frame
	_teleport(Vector2(3 * TILE, ground_y))
	await frames(30)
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
	check("jump builds up speed over a few frames (%.0f -> %.0f px/s)" % [speeds[0], speeds.max()],
		speeds[0] > 150.0 and speeds[0] < speeds.max() * 0.75)
	check("...and still reaches full height (%.0f px)" % (jump_y - top_y),
		absf(jump_y - top_y - player.jump_height) < 6.0)
	await frames(90)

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
	check("a running jump can't clear the spike pit", froze)
	await frames(30)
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
	check("float: holding jump glides across the pit (sink speed <= %.0f px/s)" % slowest_sink,
		not froze and player.global_position.x > 27 * TILE and slowest_sink <= player.float_fall_speed + 1.0)
	await frames(30)
	await _run_up_and_jump()
	player._invuln_t = 10.0  # the crawler by the far edge mustn't knock us back in
	await frames(30)
	Input.action_press("dash")
	await frames(2)
	Input.action_release("dash")
	froze = false
	for i in 100:
		await get_tree().physics_frame
		if player.state == Player.State.FROZEN:
			froze = true
	Input.action_release("jump")
	Input.action_release("move_right")
	check("...but jump + dash clears it (x=%.0f)" % player.global_position.x, not froze and player.global_position.x > 27 * TILE)
	await frames(30)
	# plain running jump along the upper platform shouldn't make it
	_teleport(Vector2(4 * TILE, 6 * TILE - 21))
	await frames(10)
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
	check("a plain running jump can't clear the upper gap (x=%.0f, y=%.0f)" % [player.global_position.x, player.global_position.y],
		player.global_position.y > 7 * TILE)
	await frames(60)
	_teleport(Vector2(14 * TILE - 12, 6 * TILE - 21))
	await frames(10)
	Input.action_press("move_right")
	Input.action_press("jump")
	await frames(25)
	Input.action_press("dash")
	await frames(18)  # a tapped dash is too short: hold it a little
	Input.action_release("dash")
	Input.action_release("jump")  # no float
	await frames(100)
	Input.action_release("move_right")
	check("jump + held dash clears the upper gap (x=%.0f)" % player.global_position.x,
		player.global_position.x > 25 * TILE and player.global_position.y < 6 * TILE and player.is_on_floor())
	await frames(30)

	# --- tentacle drags an enemy in
	var crawler := await _spawn_test_crawler()
	if crawler:
		player._invuln_t = 10.0
		_teleport(crawler.global_position + Vector2(-95, -9))
		player.facing = 1
		await frames(1)
		var d0 := absf(crawler.global_position.x - player.global_position.x)
		Input.action_press("arm_3")
		await frames(2)
		Input.action_release("arm_3")
		await frames(40)
		var d1 := absf(crawler.global_position.x - player.global_position.x)
		check("tentacle drags the enemy in (%.0f -> %.0f px)" % [d0, d1], d1 < d0 - 30.0 and d1 < 70.0)
		crawler.queue_free()
		player._invuln_t = 0.0


# ---------------------------------------------------------------- helpers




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
	player.tentacles.cancel()
	await frames(int(player.tentacle_recovery * 60.0) + 6)



func _run_snacks_heal_cooldown() -> void:
	print("  -- snacks, healing, shared cooldown --")
	var ground_y := 23 * TILE - 21

	# --- arms work independently: slash and tentacle together
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await frames(30)
	await tap("arm_2")
	await tap("arm_3")
	check("tentacle right after a slash", player._arms[2].state != Arm.State.IDLE and player.busy_arms() == 0b110)
	await frames(40)
	await tap("arm_3")
	await tap("arm_2")
	check("slash while the tentacle is out", player.slash.fade_t > 0.0 and player._arms[2].state != Arm.State.IDLE)
	await frames(40)

	# --- snacks: a tap of the tentacle eats one for ink; it grows back
	var snack: Snack = null
	for n in level.get_children():
		if n is Snack and n.visible:
			snack = n
			break
	check("level has snacks", snack != null)
	if snack:
		snack.respawn_time = 0.5
		var home := snack.global_position
		_teleport(home + Vector2(-70, 0))
		player.velocity = Vector2.ZERO
		player.facing = 1
		player.ink = 10.0
		await frames(1)
		Input.action_press("arm_3")
		await frames(2)
		Input.action_release("arm_3")
		var ate := false
		for i in 40:
			await get_tree().physics_frame
			if not snack.visible:
				ate = true
				break
		check("tapping the tentacle on a snack eats it", ate)
		check("snack gives ink (10 -> %.0f)" % player.ink, is_equal_approx(player.ink, 10.0 + snack.ink_value))
		await frames(45)
		check("snack grows back", snack.visible and snack.global_position.distance_to(home) < 1.0)
		await frames(30)

		# snack overlapping the octopus: using the tentacle (even aimed away) scoops it up too
		_teleport(home + Vector2(0, 0))
		player.velocity = Vector2.ZERO
		player.facing = -1
		player.ink = 10.0
		await frames(int(player.tentacle_cooldown * 60.0) + 2)
		_teleport(home)
		player.ink = 10.0
		Input.action_press("arm_3")
		await frames(2)
		Input.action_release("arm_3")
		await frames(2)
		check("tentacle also picks up a snack on the octopus itself (ink %.0f)" % player.ink,
			not snack.visible and is_equal_approx(player.ink, 10.0 + snack.ink_value))
		await frames(40)

	# --- healing: hold heal to turn ink into masks
	check("one section of the ink bar heals once", player.heal_ink_cost == Hud.INK_SECTION
		and get_tree().root.find_children("InkMark*", "ColorRect", true, false).size() == ceili(player.max_ink / Hud.INK_SECTION) - 1)
	_teleport(Vector2(5 * TILE, ground_y))
	await frames(20)
	player.max_health = 5
	player.health = 2
	player.ink = 100.0
	Input.action_press("heal")
	await frames(int(player.heal_time * 60.0) + 3)
	check("holding heal restores a mask (2 -> %d)" % player.health, player.health == 3)
	check("...for %.0f ink (left %.0f)" % [player.heal_ink_cost, player.ink], is_equal_approx(player.ink, 100.0 - player.heal_ink_cost))
	await frames(int(player.heal_time * 60.0) + 3)
	check("keep holding: heals again (%d)" % player.health, player.health == 4)
	Input.action_release("heal")
	await frames(5)
	var hp := player.health
	var ink0 := player.ink
	Input.action_press("heal")
	await frames(int(player.heal_time * 30.0))
	Input.action_release("heal")
	await frames(5)
	check("letting go early costs nothing", player.health == hp and is_equal_approx(player.ink, ink0))
	player.ink = player.heal_ink_cost - 1.0
	Input.action_press("heal")
	await frames(int(player.heal_time * 60.0) + 3)
	Input.action_release("heal")
	check("can't heal without enough ink", player.health == hp)
	# heal while clinging to a wall
	_teleport(Vector2(43 * TILE - 12, 15 * TILE))
	await hold("move_right", 10)
	player.health = 2
	player.ink = 100.0
	Input.action_press("heal")
	await frames(int(player.heal_time * 60.0) + 3)
	Input.action_release("heal")
	await frames(2)
	check("can heal while clinging to a wall (hp %d, %s)" % [player.health, Player.State.keys()[player.state]],
		player.health == 3 and player.state == Player.State.CLING)
	player.health = 99
	await frames(20)

	# --- input queue: a slash pressed a few frames early comes out right on time
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("arm_2")
	await get_tree().physics_frame
	Input.action_release("arm_2")
	var cd_frames := int(ceil(player.tentacle_cooldown * 60.0))
	await frames(cd_frames - 4)  # 4 frames too early
	Input.action_press("arm_2")
	await get_tree().physics_frame
	Input.action_release("arm_2")
	var second := -1
	for i in 10:
		await get_tree().physics_frame
		if second < 0 and player.slash.active_t > 0.0 and player.slash.fade_t > player.slash.FADE_TIME - 0.02:
			second = i
	check("slash pressed 4 frames early comes out when the cooldown ends (after %d more frames)" % second,
		second >= 0 and second <= 5)
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	# pressed way too early: dropped, no surprise attack later
	Input.action_press("arm_2")
	await get_tree().physics_frame
	Input.action_release("arm_2")
	await frames(4)
	Input.action_press("arm_2")
	await get_tree().physics_frame
	Input.action_release("arm_2")
	var late_slash := false
	await frames(int(player.tentacle_cooldown * 60.0) - 6)
	for i in 12:
		await get_tree().physics_frame
		if player.slash.active_t > 0.0:
			late_slash = true
	check("a press far too early is dropped (no delayed slash)", not late_slash)
	await frames(30)

	# --- a grab chains straight into a slash
	var cy := await _spawn_test_crawler()
	_teleport(cy.global_position + Vector2(-95, -9))
	player.facing = 1
	player._invuln_t = 10.0
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	await tap("arm_3")
	await frames(10)
	var cy_hp := cy.health
	await tap("arm_2")
	await frames(4)
	check("grab, then slash it right away (%d -> %d)" % [cy_hp, cy.health], cy.is_held() and cy.health < cy_hp)
	await _let_go()
	cy.queue_free()
	player._invuln_t = 0.0
	await frames(30)

	# --- roughly aimed is good enough: it finds things off to the side, enemies first
	_teleport(Vector2(5 * TILE, ground_y))
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	var off_axis := await _spawn_enemy_at("res://tests/dummies/tiny.tscn", player.global_position + Vector2(80, -38))
	off_axis.gravity = 0.0
	off_axis.speed = 0.0
	var critter := SNACK_SCENE.instantiate() as Snack
	critter.position = player.global_position + Vector2(45, 0)
	level.add_child(critter)
	player.facing = 1
	await frames(1)
	await tap("arm_3")
	await frames(8)
	check("a tentacle thrown ahead finds an enemy 25 degrees off, before a closer critter",
		off_axis.is_held() and critter.visible)
	await _let_go()
	off_axis.free()
	critter.queue_free()
	await frames(20)

	# --- hitbox debug overlay
	var overlay: HitboxDebug = null
	for n in level.get_children():
		if n is HitboxDebug:
			overlay = n
	check("hitbox overlay exists, hidden by default", overlay != null and not overlay.visible)
	if overlay:
		Debug.hitboxes = not Debug.hitboxes
		await frames(3)
		check("F6 shows it and it finds what can be hit (%d)" % overlay._shapes.size(),
			overlay.visible and overlay._shapes.size() > 5)
		_teleport(Vector2(5 * TILE, ground_y))
		player.facing = 1
		await frames(int(player.tentacle_cooldown * 60.0) + 2)
		Input.action_press("arm_2")
		await frames(2)
		Input.action_release("arm_2")
		var slash: Array = overlay.live().filter(func(h: Hitbox) -> bool: return h.kind == Hitbox.Kind.YOURS)
		check("overlay gets the live slash", slash.size() == 1 and (slash[0].shape as RectangleShape2D).size == Vector2(64, 40)
			and slash[0].place.origin.is_equal_approx(player.slash.query.transform.origin))
		Debug.hitboxes = not Debug.hitboxes
		await frames(2)
		check("F6 again hides it", not overlay.visible)


func _run_slick() -> void:
	print("  -- slick surfaces --")
	player._invuln_t = 10.0
	var shaft := Vector2(83 * TILE + 16, 15 * TILE)  # between the slick walls (cols 80 and 86)

	# --- can't cling to a slick wall on your own
	_teleport(Vector2(86 * TILE - 12, 12 * TILE))
	await hold("move_right", 12)
	check("can't cling to a slick wall without the tentacle", player.state != Player.State.CLING)
	await frames(60)

	# --- slick tops: you can stand and jump, but it's slippery
	_teleport(Vector2(91 * TILE + 16, 14 * TILE - 21))
	await frames(10)
	check("can stand on a slick top", player.is_on_floor())
	player.velocity.x = 300.0
	await frames(10)
	var slick_vx := player.velocity.x
	check("slick top is slippery: still sliding at %.0f px/s after 1/6 s" % slick_vx, slick_vx > 120.0)
	player.velocity.x = 0.0
	await frames(20)
	Input.action_press("jump")
	await frames(3)
	Input.action_release("jump")
	check("can jump off a slick top", player.velocity.y < 0.0)
	await frames(90)

	# --- one arm on a slick wall: you dangle off it, and can't climb
	_teleport(shaft)
	player.facing = -1
	await _let_go()
	_teleport(shaft)
	await tap("arm_3")  # aimed left (facing) at the slick wall
	await frames(40)
	var wall_x := 81.0 * TILE
	check("one arm on a slick wall: dangles %.0f px off it" % (player.global_position.x - 10.0 - wall_x),
		player.state == Player.State.LEAN and player.grips.arms.size() == 1 and player.global_position.x - 10.0 - wall_x > 12.0)
	var y0 := player.global_position.y
	await hold("move_up", 60)
	check("...and can't climb it (%.0f px)" % (y0 - player.global_position.y), absf(y0 - player.global_position.y) < 6.0)
	Input.action_press("jump")
	var highest := 0.0
	for i in 25:
		await get_tree().physics_frame
		highest = maxf(highest, y0 - player.global_position.y)
	Input.action_release("jump")
	check("...or jump up it (%.0f px)" % highest, highest < 25.0 and player.state != Player.State.LEAN)
	await frames(60)

	# --- a second one: now you can climb, still hanging off it
	_teleport(shaft)
	Input.action_press("move_left")
	Input.action_press("arm_4")
	await tap("arm_3")
	Input.action_release("arm_4")
	await frames(20)
	Input.action_release("move_left")
	await frames(25)
	y0 = player.global_position.y
	await hold("move_up", 60)
	var climbed := y0 - player.global_position.y
	check("two arms climb it at normal climbing speed (%.0f px in a second), hanging off it" % climbed,
		player.state == Player.State.LEAN and absf(climbed - player.climb_up_speed) < 25.0 and player.global_position.x - 10.0 - wall_x > 12.0)
	await tap("arm_3")
	await tap("arm_4")
	await frames(5)
	check("pressing both again lets go", player.state == Player.State.NORMAL and player.grips.arms.is_empty())
	await frames(60)

	# --- pressing again while it's still on its way out pulls it back
	_teleport(Vector2(9 * TILE, 23 * TILE - 21))
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	await tap("arm_3")
	var going_out: bool = player._arms[2].state == Arm.State.EXTEND
	await frames(1)
	await tap("arm_3")
	check("pressing again mid-flight pulls the tentacle back", going_out and player._arms[2].state != Arm.State.EXTEND)
	await frames(60)

	# --- full route: up the right slick wall on two arms, over the top, onto the ledge
	_teleport(Vector2(85 * TILE + 8, 15 * TILE))
	await _let_go()
	_teleport(Vector2(85 * TILE + 8, 15 * TILE))
	Input.action_press("move_right")
	Input.action_press("arm_4")
	await tap("arm_3")
	Input.action_release("arm_4")
	await frames(20)
	Input.action_release("move_right")
	Input.action_press("move_up")
	for i in 240:
		await get_tree().physics_frame
		if player.state == Player.State.NORMAL and player.global_position.y < 4 * TILE:
			break
	Input.action_release("move_up")
	await hold("move_right", 20)  # (there's another wall further along)
	await frames(40)
	check("climbed the slick shaft onto the goal ledge (x %.0f, y %.0f, %s)" % [
		player.global_position.x, player.global_position.y, Player.State.keys()[player.state]],
		player.global_position.x > 87 * TILE and player.global_position.y < 4 * TILE and player.is_on_floor())
	await _let_go()

	# --- stopping at the very top and pressing toward the ledge goes over it too
	_teleport(Vector2(85 * TILE + 8, 6 * TILE))
	Input.action_press("move_right")
	Input.action_press("arm_4")
	await tap("arm_3")
	Input.action_release("arm_4")
	await frames(20)
	Input.action_release("move_right")
	Input.action_press("move_up")
	for i in 120:
		await get_tree().physics_frame
		if player.global_position.y < 4 * TILE - 6:
			break
	Input.action_release("move_up")
	await frames(20)
	var waiting := player.state == Player.State.LEAN
	await hold("move_right", 30)
	await frames(40)
	check("from the top of the wall, toward the ledge takes you onto it (x %.0f, y %.0f)" % [player.global_position.x, player.global_position.y],
		waiting and player.is_on_floor() and player.global_position.x > 87 * TILE and player.global_position.y < 4 * TILE)
	await _let_go()

	# --- one arm on each slick wall: climbs between them
	_teleport(shaft)
	player.facing = -1
	await tap("arm_3")
	await frames(35)
	Input.action_press("move_right")
	await tap("arm_4")
	Input.action_release("move_right")
	await frames(30)
	y0 = player.global_position.y
	await hold("move_up", 60)
	check("one arm on each slick wall climbs too (%.0f px)" % (y0 - player.global_position.y),
		player.state == Player.State.SPAN and y0 - player.global_position.y > 120.0)
	await _let_go()
	await frames(60)
	player._invuln_t = 0.0


func _run_planted_and_pebbles() -> void:
	print("  -- planted tentacles & pebbles --")
	var ground_y := 23 * TILE - 21

	# --- arms planted on the wall you're clinging to: each one climbs faster
	_teleport(Vector2(43 * TILE - 12, 16 * TILE))
	await hold("move_right", 10)
	await _let_go()
	Input.action_press("move_right")
	await frames(3)
	var speeds: Array[float] = [-player.velocity.y]
	for arm in ["arm_3", "arm_4"]:
		await tap(arm)
		await frames(16)
		speeds.append(-player.velocity.y)
	check("every arm planted on the wall climbs faster (%s px/s)" % str(speeds.map(roundf)),
		player.state == Player.State.CLING and player.grips.arms.size() == 2
		and is_equal_approx(speeds[1], speeds[0] * 1.4) and is_equal_approx(speeds[2], speeds[0] * 1.8))
	await tap("arm_3")
	await frames(16)
	check("taking one off slows you down again (%.0f)" % -player.velocity.y, player.grips.arms.size() == 1
		and is_equal_approx(-player.velocity.y, speeds[1]))
	Input.action_release("move_right")
	await _let_go()
	await frames(40)

	# --- and on the ceiling
	_teleport(Vector2(9 * TILE + 16, ground_y))
	await frames(10)
	Input.action_press("move_up")
	Input.action_press("jump")
	await frames(30)
	Input.action_release("jump")
	await frames(int(player.tentacle_cooldown * 60.0))
	Input.action_press("arm_4")
	await tap("arm_3")
	Input.action_release("arm_4")
	await hold("move_right", 14)
	var crawl_v := player.velocity.x
	Input.action_release("move_up")
	check("two arms planted on the ceiling crawl faster (%.0f px/s vs %.0f)" % [crawl_v, player.ceiling_speed],
		player.state == Player.State.CEILING and player.grips.arms.size() == 2 and is_equal_approx(crawl_v, player.ceiling_speed * 1.8))
	Input.action_press("jump")
	await frames(2)
	Input.action_release("jump")
	await frames(60)

	# --- pebbles: carry with a held tentacle, press again to throw
	var rock := PEBBLE_SCENE.instantiate() as Pebble
	level.add_child(rock)
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	rock.global_position = Vector2(8 * TILE, 23 * TILE - Pebble.RADIUS - 0.5)
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("arm_3")
	await frames(20)
	check("held tentacle picks up a pebble", player._arms[2].state == Arm.State.HOLD and player._arms[2].held == rock and rock.is_held())
	Input.action_press("move_right")
	await frames(25)
	Input.action_release("move_right")
	await frames(10)
	var gap := rock.global_position.x - player.global_position.x
	check("pebble is carried along in front (%.0f px ahead)" % gap, gap > 25.0 and gap < 70.0 and rock.is_held())
	Input.action_release("arm_3")
	await frames(10)
	check("releasing the key keeps hold of it", rock.is_held())
	await _let_go()
	await frames(30)
	# grabbing a thrown rock again doesn't snap it (and you) back to where you threw it
	level.remove_child(rock)
	level.add_child(rock)
	level.move_child(rock, 0)
	rock.teleport(Vector2(3 * TILE, 23 * TILE - Pebble.RADIUS - 0.5))
	_teleport(rock.global_position + Vector2(-50, -14))
	player.facing = 1
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	await tap("arm_3")
	await frames(20)
	var carried_first := rock.is_held()
	await tap("arm_3")
	await frames(30)
	rock.linear_velocity = Vector2.ZERO
	_teleport(Vector2(rock.global_position.x - 70.0, ground_y))
	player.facing = 1
	await frames(5)
	var rock_at := rock.global_position
	var me_at := player.global_position
	var rock_moved := 0.0
	var me_moved := 0.0
	await tap("arm_3")
	for i in 15:
		await get_tree().physics_frame
		rock_moved = maxf(rock_moved, rock.global_position.distance_to(rock_at))
		me_moved = maxf(me_moved, player.global_position.distance_to(me_at))
	check("throw a rock and grab it again: nobody teleports (rock %.0f px, you %.0f px)" % [rock_moved, me_moved],
		carried_first and rock.is_held() and rock_moved < 60.0 and me_moved < 10.0)
	await _let_go()
	# throw it at a crawler (staged on flat ground in the start area)
	rock.teleport(Vector2(3 * TILE, 23 * TILE - Pebble.RADIUS - 0.5))
	await frames(2)
	var target := await _spawn_test_crawler()
	target.global_position.x = rock.global_position.x + 150.0
	_teleport(rock.global_position + Vector2(-40, -14))
	player.facing = 1
	player._invuln_t = 10.0
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	await tap("arm_3")
	await frames(13)
	var hp := target.health
	await tap("arm_3")
	var thrown_speed := rock.linear_velocity.length()
	check("a pebble needs no winding up", player.carrying.charge_time(rock) == 0.0)
	check("pressing again flings the pebble (%.0f px/s)" % thrown_speed, thrown_speed > 400.0 and not rock.is_held())
	var hurt := false
	for i in 40:
		await get_tree().physics_frame
		if is_instance_valid(target) and target.health < hp:
			hurt = true
			break
	check("thrown pebble hurts an enemy", hurt)
	if is_instance_valid(target):
		target.queue_free()
	rock.queue_free()
	player._invuln_t = 0.0
	await frames(30)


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
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("arm_3")
	await frames(15)
	Input.action_press("move_up")
	await frames(25)
	var d := rock.global_position - player.global_position
	check("pebble held overhead while pressing up (%.0f, %.0f)" % [d.x, d.y], rock.is_held() and d.y < -30.0 and absf(d.x) < 12.0)
	Input.action_press("move_left")
	await frames(25)
	d = rock.global_position - player.global_position
	check("...and up-left diagonally (%.0f, %.0f)" % [d.x, d.y], rock.is_held() and d.y < -20.0 and d.x < -20.0)
	Input.action_release("move_left")
	Input.action_release("move_up")
	Input.action_release("arm_3")
	await _let_go()
	rock.queue_free()
	await frames(30)

	# --- hold an enemy overhead
	var c := await _spawn_test_crawler()
	_teleport(c.global_position + Vector2(-95, -9))
	player.facing = 1
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("arm_3")
	await frames(20)
	Input.action_press("move_up")
	await frames(25)
	d = c.global_position - player.global_position
	check("enemy held overhead too (%.0f, %.0f)" % [d.x, d.y], c.is_held() and d.y < -30.0)
	Input.action_release("move_up")
	Input.action_release("arm_3")
	await _let_go()
	c.queue_free()
	await frames(30)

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
	check("an enemy dropped onto spikes gets hurt", hurt)
	if is_instance_valid(c):
		c.queue_free()
	await frames(10)

	# --- patrolling enemies turn around before walking onto spikes (block top, spikes from col 50)
	c = await _spawn_test_crawler()
	c.global_position = Vector2(48 * TILE, 6 * TILE - 11.5)
	c._dir = 1
	await frames(150)
	check("crawler turns back at spikes instead of walking in (x %.0f, hp %d)" % [c.global_position.x, c.health],
		c.global_position.x < 50 * TILE and c.health == c.max_health)
	c.queue_free()
	await frames(10)

	# --- waddler chases you
	var w: Waddler = (load("res://enemies/waddler.tscn") as PackedScene).instantiate()
	level.add_child(w)
	w.global_position = Vector2(10 * TILE, 23 * TILE - 13.5)
	_teleport(Vector2(3 * TILE, ground_y))
	await frames(5)
	var wx0 := w.global_position.x
	await frames(60)
	check("waddler waddles toward you (moved %.0f px)" % (wx0 - w.global_position.x), wx0 - w.global_position.x > 70.0)
	check("...faster than a crawler patrols (%.0f px/s)" % absf(w.velocity.x), absf(w.velocity.x) > 100.0 or wx0 - w.global_position.x > 100.0)
	check("...with a waddle (rocking %.2f rad)" % w.visual.rotation, absf(w.visual.rotation) > 0.01 or w.global_position.x < 4 * TILE)
	w.queue_free()
	await frames(10)

	# --- ...but stops at a ledge rather than following you off it
	w = (load("res://enemies/waddler.tscn") as PackedScene).instantiate()
	level.add_child(w)
	w.global_position = Vector2(46 * TILE, 6 * TILE - 13.5)  # block top; the shaft drops away at col 43
	_teleport(Vector2(37 * TILE, 6 * TILE - 21))  # on the middle platform, across the shaft
	await frames(150)
	check("waddler waits at the ledge (x %.0f, y %.0f)" % [w.global_position.x, w.global_position.y],
		w.global_position.y < 6 * TILE and w.global_position.x > 43 * TILE and w.global_position.x < 45 * TILE)
	w.queue_free()
	player._invuln_t = 0.0
	await frames(10)


func _spawn_enemy_at(path: String, pos: Vector2) -> Creature:
	var e: Creature = (load(path) as PackedScene).instantiate()
	level.add_child(e)
	e.global_position = pos
	await frames(2)
	return e


func _run_weight_classes() -> void:
	print("  -- weight classes & float --")
	var ground_y := 23 * TILE - 21
	var floor_y := 23 * TILE
	player._invuln_t = 60.0

	# --- float: F7 off means a normal fall
	_teleport(Vector2(18 * TILE, 3 * TILE))
	Input.action_press("jump")
	await frames(60)
	var float_v := player.velocity.y
	Game.set_unlocked(Abilities.FLOAT, not Game.has(Abilities.FLOAT))
	await frames(30)
	var no_float_v := player.velocity.y
	Game.set_unlocked(Abilities.FLOAT, not Game.has(Abilities.FLOAT))
	Input.action_release("jump")
	check("float caps the sink at %.0f px/s (got %.0f); without it %.0f" % [player.float_fall_speed, float_v, no_float_v],
		float_v <= player.float_fall_speed + 1.0 and no_float_v > float_v * 3.0)
	await frames(150)  # falls into the spikes: let the respawn finish

	# --- slashing cancels the glide; pressing jump again resumes it
	_teleport(Vector2(18 * TILE, 3 * TILE))
	Input.action_press("jump")
	await frames(60)
	var gliding := player._floating
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	await frames(25)
	var after_slash_v := player.velocity.y
	check("a slash cancels the glide (sinking %.0f px/s)" % after_slash_v,
		gliding and not player._floating and after_slash_v > player.float_fall_speed * 2.0)
	Input.action_release("jump")
	await frames(2)
	Input.action_press("jump")
	await frames(40)
	check("press jump again to glide on (%.0f px/s)" % player.velocity.y,
		player._floating and player.velocity.y <= player.float_fall_speed + 1.0)
	Input.action_release("jump")
	await frames(90)

	# --- polish: jumping into a ceiling corner by a few px slides past it
	# (the small platform at row 19 starts at x = 7 * TILE; its underside is at 20 * TILE)
	_teleport(Vector2(7 * TILE - 11 + 5, ground_y))  # head overlaps the corner by 5 px
	await frames(10)
	var y_start := player.global_position.y
	var peak := y_start
	Input.action_press("jump")
	for i in 40:
		await get_tree().physics_frame
		peak = minf(peak, player.global_position.y)
	Input.action_release("jump")
	check("corner forgiveness: clipped jump slides past the corner (rose %.0f px)" % (y_start - peak), y_start - peak > 100.0)
	await frames(60)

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
	await frames(10)
	Input.action_press("dash")
	await frames(2)
	Input.action_release("dash")
	await frames(25)
	check("dash steps up onto a low lip instead of stopping (x %.0f)" % player.global_position.x,
		player.global_position.x > 9 * TILE)
	lip.queue_free()
	await frames(30)

	# --- TINY: grab, carry, throw into another enemy (both get hurt)
	var mite := await _spawn_enemy_at("res://tests/dummies/tiny.tscn", Vector2(6 * TILE, floor_y - 6.5))
	var victim := await _spawn_enemy_at("res://tests/dummies/small.tscn", Vector2(10 * TILE, floor_y - 11.5))
	_teleport(Vector2(3 * TILE, ground_y))
	player.facing = 1
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("arm_3")
	await frames(20)
	check("tiny enemy can be grabbed", mite.is_held())
	var victim_hp := victim.health
	var mite_hp := mite.health
	Input.action_release("arm_3")
	await frames(1)
	await tap("arm_3")
	var hit := false
	for i in 40:
		await get_tree().physics_frame
		if not is_instance_valid(victim) or victim.health < victim_hp:
			hit = true
			break
	check("thrown tiny enemy hurts the one it hits", hit)
	check("...and gets hurt itself", not is_instance_valid(mite) or mite.health < mite_hp)
	for e in [mite, victim]:
		if is_instance_valid(e):
			e.queue_free()
	await frames(20)

	# --- SMALL: one arm, and it can be thrown too
	var small := await _spawn_test_crawler()
	small.global_position = Vector2(5 * TILE, floor_y - 11.5)
	_teleport(Vector2(2 * TILE + 8, ground_y))  # room to land before the spikes
	player.facing = 1
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	await tap("arm_3")
	await frames(18)
	check("small enemy: one arm picks it up", small.is_held())
	Input.action_press("arm_3")
	await frames(3)
	var before_click := player.carrying.throw_velocity(small).x
	await frames(roundi(small.throw_charge_time() * 60.0) + 1)
	check("it's heavier than a pebble: holding the key winds up (%.0f, then %.0f px/s)" % [before_click, player.carrying.throw_velocity(small).x],
		small.is_held() and player._arms[2].clicks == ThrowCharge.CLICKS and player.carrying.throw_velocity(small).x > before_click * 2.0)
	Input.action_release("arm_3")
	await frames(2)
	check("...and throws it (%.0f px/s)" % small.velocity.length(), not small.is_held() and small.velocity.x > 300.0)
	# it skims, lands and stays put instead of sliding
	for i in 90:
		await get_tree().physics_frame
		if not is_instance_valid(small) or not small._thrown:
			break
	var landed_x := small.global_position.x
	await frames(20)
	check("...it doesn't slide after landing (%.0f px)" % absf(small.global_position.x - landed_x),
		absf(small.global_position.x - landed_x) < 12.0)
	small.queue_free()
	await frames(30)

	# --- NORMAL: one arm only slows it, two pick it up; heavy, and it breaks free
	var brute := await _spawn_enemy_at("res://tests/dummies/normal.tscn", Vector2(8 * TILE, floor_y - 15.5))
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	player.health = 99
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	brute.global_position.x = player.global_position.x + 85.0
	await tap("arm_3")
	await frames(8)
	check("normal enemy: one arm doesn't pick it up, but slows it (x%.2f)" % brute.grip_mult(),
		not brute.is_held() and brute.arms_on == 1 and absf(brute.velocity.x) < brute.speed * 0.6)
	await tap("arm_4")
	await frames(8)
	check("...a second arm does", brute.is_held() and player.carrying.arms_on(brute).size() == 2)
	player._invuln_t = 0.0
	Input.action_press("move_left")
	await frames(20)
	check("holding it slows you down (%.0f px/s)" % absf(player.velocity.x), absf(player.velocity.x) < player.run_speed * 0.7)
	Input.action_release("move_left")
	var hp_before := player.health
	await frames(int(brute.struggle_time * 60.0) + 10)
	check("it breaks free after %.1f s, from both arms" % brute.struggle_time, not brute.is_held()
		and brute.arms_on == 0 and player.carrying.arms_on(brute).is_empty())
	check("...and hits you as it does (%d -> %d)" % [hp_before, player.health], player.health < hp_before)
	# two arms on it: pressing either one throws it
	check("just broke loose: on its guard", brute.is_wary())
	await frames(int(brute.wary_time * 60.0) + 2)
	player._invuln_t = 60.0
	_teleport(Vector2(3 * TILE, ground_y))
	brute.global_position = player.global_position + Vector2(85, 4)
	player.facing = 1
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	brute.global_position = player.global_position + Vector2(85, 4)
	await tap("arm_3")
	await frames(4)
	await tap("arm_4")
	await frames(12)
	var both := brute.is_held()
	await hold("arm_4", roundi(brute.throw_charge_time() * 60.0) + 3)
	await frames(2)
	check("pressing either arm throws it (%.0f px/s)" % brute.velocity.x, both and not brute.is_held()
		and brute.velocity.x > 200.0 and player.carrying.arms_on(brute).is_empty())
	await frames(40)
	brute.queue_free()
	player._invuln_t = 60.0
	player.health = 99
	await frames(60)

	# --- LARGE: the first arm pulls you on and staggers it; three pick it up
	var shell := await _spawn_enemy_at("res://enemies/shellback.tscn", Vector2(10 * TILE, floor_y - 20.5))
	_teleport(Vector2(6 * TILE, ground_y))
	player.facing = 1
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	await tap("arm_3")
	await frames(18)
	var gap := shell.global_position.x - player.global_position.x
	check("large enemy: latch pulls you onto it (%.0f px from its centre)" % gap,
		player.state == Player.State.LATCH and not shell.is_held() and gap < shell.half_size().x + 20.0)
	check("...and staggers it", shell.is_staggered())
	var hp_s := shell.health
	await tap("arm_2")
	await frames(5)
	check("...giving a free slash (%d -> %d)" % [hp_s, shell.health], shell.health < hp_s)
	await tap("arm_4")
	await frames(4)
	check("a second arm slows it more (x%.2f) but can't lift it" % shell.grip_mult(),
		shell.arms_on == 2 and player.state == Player.State.LATCH and shell.grip_mult() < 0.4)
	await tap("arm_4")
	check("pressing it again takes that arm off", shell.arms_on == 1 and player.state == Player.State.LATCH)
	await tap("arm_3")
	check("taking the last one off pushes you away (v %.0f, %.0f)" % [player.velocity.x, player.velocity.y],
		player.state == Player.State.NORMAL and shell.arms_on == 0
		and player.velocity.y < -player.push_off_velocity.y * 0.7 and player.velocity.x < -player.push_off_velocity.x * 0.7)
	await frames(60)
	# with the shield put away there are three bare arms
	Game.equip(0, Tools.NONE)
	shell.global_position = Vector2(8 * TILE, floor_y - 20.5)
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await frames(5)
	await tap("arm_1")
	await frames(10)
	await tap("arm_3")
	await tap("arm_4")
	await frames(6)
	check("three arms lift a large enemy", shell.is_held() and player.state == Player.State.NORMAL
		and player.carrying.arms_on(shell).size() == 3)
	shell.health = 4
	var ate := false
	for i in 120:
		await get_tree().physics_frame
		if not is_instance_valid(shell):
			ate = true
			break
	check("...and a weak one gets eaten", ate)
	await frames(40)
	for heap in level.find_children("*", "Pearls", true, false):
		heap.free()

	# --- HUGE: each arm slows it more, four stun it
	Game.equip(1, Tools.NONE)
	var titan := await _spawn_enemy_at("res://tests/dummies/huge.tscn", Vector2(9 * TILE, floor_y - 28.5))
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await frames(5)
	var grips: Array[float] = []
	for action: String in ["arm_1", "arm_2", "arm_3", "arm_4"]:
		await tap(action)
		await frames(12)
		grips.append(titan.grip_mult())
	check("huge enemy: every arm slows it more (%s)" % str(grips), grips == ([0.75, 0.5, 0.25, 0.0] as Array[float]))
	var tx := titan.global_position.x
	await frames(30)
	check("...four stun it, but you can't carry it", absf(titan.global_position.x - tx) < 1.0
		and player.state == Player.State.LATCH and not titan.is_held())
	await _let_go()
	player.state = Player.State.NORMAL
	titan.queue_free()
	Game.equip(0, Tools.SHIELD)
	Game.equip(1, Tools.SLASH)
	await frames(40)

	# --- HUGE: latch gives i-frames, no stagger
	var huge := await _spawn_enemy_at("res://tests/dummies/huge.tscn", Vector2(11 * TILE, floor_y - 28.5))
	_teleport(Vector2(6 * TILE, ground_y))
	player.facing = 1
	player._invuln_t = 0.0
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	_teleport(Vector2(6 * TILE, ground_y))
	player._invuln_t = 0.0
	Input.action_press("arm_3")
	await frames(6)
	check("huge enemy: latching on gives i-frames (%.2f s)" % player._invuln_t, player._invuln_t > 0.3)
	await frames(14)
	check("...pulls you on but doesn't stagger it", player.state == Player.State.LATCH and not huge.is_staggered())
	Input.action_press("jump")
	await frames(2)
	Input.action_release("jump")
	Input.action_release("arm_3")
	check("jump also pushes off (v %.0f, %.0f)" % [player.velocity.x, player.velocity.y], player.velocity.y < -player.push_off_velocity.y * 0.8)
	huge.queue_free()
	player._invuln_t = 0.0
	await frames(60)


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
	check("snapper winds up when you're close", await _until_phase(snap, Attacker.Phase.WINDUP))
	var windup := 0
	while snap.phase == Attacker.Phase.WINDUP and player.health == hp and windup < 120:
		windup += 1
		await get_tree().physics_frame
	check("...long enough to react to (%d frames), harmless until it strikes" % windup, windup >= 25 and player.health == hp)
	await _until_phase(snap, Attacker.Phase.RECOVER)
	check("standing still gets you hit (%d -> %d)" % [hp, player.health], player.health == hp - 1)

	# --- stepping out of reach during the windup makes it miss
	_teleport(Vector2(4 * TILE, ground_y))
	await _until_phase(snap, Attacker.Phase.READY)
	await _until_phase(snap, Attacker.Phase.WINDUP)
	player._invuln_t = 0.0
	hp = player.health
	_teleport(snap.global_position + Vector2(150 * -snap._dir, -9))  # slipped behind it
	await _until_phase(snap, Attacker.Phase.RECOVER)
	check("it commits to a direction: slip behind it and it misses", player.health == hp)

	# --- touching it between attacks is harmless
	_teleport(snap.global_position + Vector2(0, -9))
	await frames(5)
	check("its body doesn't hurt while it recovers", snap.phase == Attacker.Phase.RECOVER and player.health == hp)

	# --- a slash doesn't stop the windup, a tentacle yank does
	await _until_phase(snap, Attacker.Phase.READY)
	_teleport(snap.global_position + Vector2(-75, -9))
	await _until_phase(snap, Attacker.Phase.WINDUP)
	var shp := snap.health
	snap.take_hit(4, Vector2.RIGHT)
	await frames(2)
	check("slashing it mid-windup hurts but doesn't stop it", snap.health == shp - 4 and snap.phase == Attacker.Phase.WINDUP)
	snap.set_arms(1)
	snap.grab()
	await frames(2)
	check("grabbing it mid-windup does", snap.phase == Attacker.Phase.RECOVER)
	snap.queue_free()
	await frames(10)

	# --- lancer: takes aim in any direction, locks it, charges along that line
	for spot: Vector2 in [Vector2(150, -40), Vector2(30, -120), Vector2(-100, -60)]:
		_teleport(Vector2(5 * TILE, ground_y))
		player._invuln_t = 60.0
		var lance := await _spawn_enemy_at("res://enemies/lancer.tscn", player.global_position + spot) as Lancer
		lance.chase_speed = 0.0
		check("lancer hovers and takes aim from %s" % spot, await _until_phase(lance, Attacker.Phase.WINDUP) and not lance.is_on_floor())
		while lance.phase == Attacker.Phase.WINDUP and not lance.is_locked():
			await get_tree().physics_frame
		await frames(1)
		var at := lance.global_position
		var aim := lance._aim
		check("...right at you", absf(aim.angle_to(player.global_position - at)) < 0.12)
		_teleport(Vector2(11 * TILE, ground_y))  # too late to follow you now
		await _until_phase(lance, Attacker.Phase.STRIKE)
		await frames(6)
		check("...and charges that way, not after you", absf(aim.angle_to(lance.global_position - at)) < 0.1 and lance.velocity.length() > 500.0)
		await _until_phase(lance, Attacker.Phase.RECOVER)
		if spot.x == 30.0:
			check("diving into the ground stuns it for longer (%.1f s)" % lance._phase_len, lance._phase_len > lance.recover_time and lance._crashed)
		lance.queue_free()
		await frames(10)

	# --- standing still gets you hit; moving off the line once it locks doesn't
	for dodge: bool in [false, true]:
		_teleport(Vector2(2 * TILE + 8, ground_y))
		var lance := await _spawn_enemy_at("res://enemies/lancer.tscn", player.global_position + Vector2(140, -95)) as Lancer
		await _until_phase(lance, Attacker.Phase.WINDUP)
		player._invuln_t = 0.0
		hp = player.health
		while lance.phase == Attacker.Phase.WINDUP and not lance.is_locked():
			await get_tree().physics_frame
		await frames(12)  # reacting
		if dodge:
			Input.action_press("move_right")  # under it
		await _until_phase(lance, Attacker.Phase.RECOVER)
		Input.action_release("move_right")
		check("moving under the locked line dodges it" if dodge else "standing on the line gets you hit", (player.health == hp) == dodge)
		lance.queue_free()
		await frames(60)
	player._invuln_t = 0.0


func _run_flyers() -> void:
	print("  -- pufferfish --")
	var ground_y := 23 * TILE - 21
	player.health = 99
	player._invuln_t = 60.0

	# --- floats: hangs around at its height
	_teleport(Vector2(2 * TILE, ground_y))
	var far := await _spawn_enemy_at("res://enemies/puffer.tscn", Vector2(20 * TILE, 17 * TILE)) as Puffer
	await frames(240)
	check("floats around where it was put (moved %.0f, %.0f)" % [far.global_position.x - 20 * TILE, far.global_position.y - 17 * TILE],
		absf(far.global_position.x - 20 * TILE) < far.roam_distance + 20.0 and absf(far.global_position.y - 17 * TILE) < 25.0)
	far.free()

	# --- comes over, stays above you, swells, bursts, sinks
	_teleport(Vector2(6 * TILE, ground_y))
	await _let_go()
	var puff := await _spawn_enemy_at("res://enemies/puffer.tscn", player.global_position + Vector2(180, -60)) as Puffer
	check("puffer comes over and swells up", await _until_phase(puff, Attacker.Phase.WINDUP, 400) and puff.global_position.y < player.global_position.y - 30.0)
	player._invuln_t = 0.0
	var hp := player.health
	await _until_phase(puff, Attacker.Phase.STRIKE)
	check("...harmless until it bursts", player.health == hp)
	await _until_phase(puff, Attacker.Phase.RECOVER)
	check("standing under it gets you hit", player.health == hp - 1)
	player._invuln_t = 60.0
	_teleport(Vector2(puff.global_position.x - 90, ground_y))
	await frames(60)
	check("out of air it sinks to where you can slash it (%.0f px above you)" % (player.global_position.y - puff.global_position.y),
		player.global_position.y - puff.global_position.y < 22.0)

	# --- spiky: tentacles slip off, a slash bats it into others
	_teleport(Vector2(6 * TILE, ground_y))
	player.facing = 1
	puff.global_position = player.global_position + Vector2(72, 0)
	puff._enter(Attacker.Phase.STRIKE, 2.0)
	await frames(int(player.tentacle_cooldown * 60.0))
	puff.global_position = player.global_position + Vector2(72, 0)
	await tap("arm_3")
	await frames(8)
	check("tentacles slip off its spikes", not puff.is_held() and player._arms[2].state != Arm.State.HOLD)
	var other := await _spawn_enemy_at("res://tests/dummies/normal.tscn", player.global_position + Vector2(200, 4))
	other.speed = 0.0
	puff.global_position = player.global_position + Vector2(72, 0)
	puff.velocity = Vector2.ZERO
	var before := other.health
	await tap("arm_2")
	await frames(30)
	check("a slash bats it into another enemy (%d -> %d)" % [before, other.health], other.health == before - puff.bat_damage)
	other.free()

	# --- down-slash bounces off it, spikes and all
	puff.health = puff.max_health
	_teleport(Vector2(8 * TILE, ground_y - 160))
	puff.global_position = player.global_position + Vector2(0, 62)
	puff.velocity = Vector2.ZERO
	puff._enter(Attacker.Phase.STRIKE, 2.0)
	player.slash.cooldown = 0.0
	Input.action_press("move_down")
	await tap("arm_2")
	Input.action_release("move_down")
	var rise := 0.0
	for i in 6:
		rise = minf(rise, player.velocity.y)
		await get_tree().physics_frame
	check("down-slash bounces off its spikes (%.0f px/s)" % rise, rise < -200.0)

	# --- grabbed: lets the air out, and you sink slower
	puff._enter(Attacker.Phase.WINDUP, 5.0)
	await frames(40)
	_teleport(Vector2(18 * TILE, 4 * TILE))
	await _let_go()
	_teleport(Vector2(18 * TILE, 4 * TILE))
	player.facing = 1
	puff.global_position = player.global_position + Vector2(60, 0)
	puff._enter(Attacker.Phase.WINDUP, 5.0)
	await tap("arm_3")
	await frames(45)
	check("grabbing it mid-swell stops it", puff.is_held() and not puff.is_attacking())
	check("carrying it you sink slowly (%.0f px/s)" % player.velocity.y, player.velocity.y > 0.0 and player.velocity.y <= player.lifted_fall_speed + 1.0)
	# --- thrown, it coasts on through the air
	await tap("arm_3")
	var from := puff.global_position
	await frames(40)
	check("thrown, it coasts to a stop in the air (%.0f px, %.0f down)" % [puff.global_position.x - from.x, puff.global_position.y - from.y],
		not puff._thrown and puff.global_position.x - from.x > 40.0 and absf(puff.global_position.y - from.y) < 60.0)
	puff.free()
	_teleport(Vector2(5 * TILE, ground_y))
	player._invuln_t = 0.0
	await frames(30)


## When what you've grabbed, or are about to, doesn't behave.
func _run_tangles() -> void:
	print("  -- tangles --")
	var ground_y := 23 * TILE - 21
	var floor_y := 23 * TILE
	player.health = 99
	player._invuln_t = 60.0

	# --- a small one that breaks free hops clear of you
	var small := await _spawn_enemy_at("res://tests/dummies/small.tscn", Vector2(7 * TILE, floor_y - 11.5))
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	await _let_go()
	await tap("arm_3")
	await until(small.is_held, 30)
	await until(func() -> bool: return not small.is_held(), 300)
	var from := small.global_position
	await frames(8)
	check("a small creature hops clear as it breaks free (%.0f, %.0f)" % [small.global_position.x - from.x, small.global_position.y - from.y],
		small.global_position.x > from.x + 3.0 and small.global_position.y < from.y - 10.0)

	# --- hanging on to one, a slash down at another doesn't tear you half off
	var big := await _spawn_enemy_at("res://enemies/shellback.tscn", Vector2(9 * TILE, floor_y - 20.5))
	big.speed = 0.0
	_teleport(Vector2(7 * TILE, ground_y - 30))
	player.facing = 1
	await tap("arm_3")
	await until(func() -> bool: return player.tentacles.latch_arrived, 40)
	player.tentacles.latch_pull_t = 0.0
	small.health = small.max_health
	small.global_position = player.global_position + Vector2(0, 40)
	small.velocity = Vector2.ZERO
	var hp := small.health
	player.slash.cooldown = 0.0
	Input.action_press("move_down")
	await tap("arm_2")
	Input.action_release("move_down")
	await frames(8)
	check("a slash down while you hang on to something hits (%d -> %d)" % [hp, small.health], small.health < hp)
	check("...and you keep hanging on", player.is_riding(big) and big.arms_on == 1)
	await tap("arm_3")
	await frames(20)
	check("...until you let go, with the arm back", player.state != Player.State.LATCH and big.arms_on == 0 and player._arms[2].state == Arm.State.IDLE)
	small.free()
	big.free()

	# --- what you reach for is eaten before you get there
	var snack := SNACK_SCENE.instantiate() as Snack
	snack.position = Vector2(8 * TILE, ground_y)
	level.add_child(snack)
	_teleport(Vector2(8 * TILE - 80, ground_y))
	player.facing = 1
	await frames(20)
	Input.action_press("arm_3")
	await until(func() -> bool: return player._arms[2].target == snack, 5)
	Input.action_release("arm_3")
	snack.get_eaten()
	await frames(20)
	check("you can't hold a snack that's gone", player._arms[2].state == Arm.State.IDLE and not snack.is_held())
	snack.free()

	# --- a bat from an earlier attack doesn't count for the next one
	var puff := await _spawn_enemy_at("res://enemies/puffer.tscn", Vector2(9 * TILE, ground_y - 60)) as Puffer
	puff._enter(Attacker.Phase.STRIKE, 1.0)
	puff.take_hit(1, Vector2.RIGHT)
	check("the overlay shows when a batted pufferfish hits others", puff.hitboxes().any(func(h: Hitbox) -> bool: return h.kind == Hitbox.Kind.YOURS))
	puff.interrupt()
	puff._knock_t = 0.0
	var other := await _spawn_enemy_at("res://tests/dummies/normal.tscn", puff.global_position)
	puff._enter(Attacker.Phase.STRIKE, 0.2)
	await frames(10)
	check("a pufferfish only hurts others right after you batted it", other.health == other.max_health)
	puff.free()

	# --- thrown, the overlay shows it where it is
	other.throw(Vector2(300, 0))
	var box := other.hitboxes()[0]
	check("the overlay shows a thrown creature where it is", box.kind == Hitbox.Kind.YOURS and box.place.origin.is_equal_approx(other.global_position))
	other.free()
	player._invuln_t = 0.0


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
	await frames(20)

	# --- blocks the front, not the back
	Input.action_press("arm_1")
	await frames(3)
	check("holding the shield's key raises it", player.shield.is_up and player.shield.visible)
	var hp := player.health
	var ink0 := player.ink
	player.take_damage(1, player.global_position + Vector2(40, 0))
	check("blocks a hit from the front, for ink (%.0f -> %.0f)" % [ink0, player.ink],
		player.health == hp and is_equal_approx(player.ink, ink0 - player.shield_ink_cost))
	await frames(40)
	var slash_cd := player.slash.cooldown
	await tap("arm_2")
	check("can't slash behind it", player.slash.cooldown <= slash_cd)
	Input.action_press("move_left")
	await frames(30)
	check("backs away slowly without turning (%.0f px/s)" % player.velocity.x, player.facing == 1
		and player.velocity.x < -20.0 and absf(player.velocity.x) < player.run_speed * 0.6)
	Input.action_release("move_left")
	await frames(10)
	player.take_damage(1, player.global_position + Vector2(-40, 0))
	check("doesn't block a hit from behind", player.health == hp - 1)
	Input.action_release("arm_1")
	await frames(60)
	player._invuln_t = 0.0

	# --- instant, whatever you were doing
	for doing: String in ["arm_2", "dash", "heal", "move_left"]:
		_teleport(Vector2(8 * TILE, ground_y))
		player.facing = 1
		player.health = 2
		await frames(60)
		Input.action_press(doing)
		await frames(1 if doing == "move_left" else 4)
		Input.action_press("arm_1")
		await get_tree().physics_frame
		await get_tree().physics_frame
		var first := player.shield.visible
		await frames(4)
		check("shield is up at once during %s, and stays up" % doing, first and player.shield.is_up
			and player.facing == (-1 if doing == "move_left" else 1))
		Input.action_release(doing)
		Input.action_release("arm_1")
	player.health = player.max_health
	await frames(40)

	# --- hold up to block from above
	player.facing = 1
	Input.action_press("move_up")
	Input.action_press("arm_1")
	await frames(3)
	hp = player.health
	player.take_damage(1, player.global_position + Vector2(0, -40))
	check("hold up: blocks from above", player.health == hp and player.shield.direction == Vector2.UP)
	Input.action_release("move_up")
	await frames(40)

	# --- out of ink: stops one more hit, then it's down for a while
	player.ink = 2.0
	player.take_damage(1, player.global_position + Vector2(40, 0))
	await frames(3)
	check("out of ink: stops the hit but the shield breaks", player.health == hp and not player.shield.is_up)
	await frames(int(player.shield_break_time * 60.0) + 5)
	check("...and comes back later", player.shield.is_up)
	Input.action_release("arm_1")
	await frames(10)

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
			if e.phase == Attacker.Phase.RECOVER and player.shield.rest_t > 0.0:
				stunned = true
				break
		check("shield stops a real %s attack and dazes it" % kind, stunned and player.health == player.max_health)
		Input.action_release("arm_1")
		e.queue_free()
		await frames(30)

	# --- killed enemies leave snacks; a tentacle picks them up
	player._invuln_t = 30.0
	for s in _dropped_snacks():
		s.queue_free()
	_teleport(Vector2(2 * TILE, ground_y))
	var c := await _spawn_enemy_at("res://tests/dummies/small.tscn", Vector2(9 * TILE, ground_y))
	c.take_hit(999, Vector2.ZERO)
	await frames(60)
	var drops := _dropped_snacks()
	check("a killed enemy drops snacks (%d)" % drops.size(), drops.size() == Creature.SNACKS_DROPPED[c.weight if is_instance_valid(c) else 1])
	check("...that settle on the floor", drops.all(func(s: Snack) -> bool: return s.global_position.y < 23 * TILE and s.global_position.y > 21 * TILE))
	if not drops.is_empty():
		_teleport(Vector2(drops[0].global_position.x, ground_y))
		player.ink = 10.0
		await frames(40)
		check("standing on them does nothing", player.ink == 10.0)
		await tap("arm_%d" % (Game.loadout.find(Tools.NONE) + 1))
		await frames(20)
		check("a tentacle takes them and refills ink (10 -> %.0f)" % player.ink, player.ink >= 10.0 + Creature.DROPPED_SNACK_INK)
	for s in _dropped_snacks():
		s.queue_free()
	c = await _spawn_enemy_at("res://tests/dummies/small.tscn", Vector2(9 * TILE, ground_y))
	c.get_eaten()
	await frames(5)
	check("an eaten enemy drops nothing", _dropped_snacks().is_empty())

	# --- aiming with two direction keys held: an enemy straight ahead still gets hit
	_teleport(Vector2(4 * TILE, ground_y))
	player.facing = 1
	var ahead := await _spawn_enemy_at("res://tests/dummies/small.tscn", player.global_position + Vector2(50, 9))
	ahead.speed = 0.0
	Input.action_press("move_right")
	Input.action_press("move_down")
	await tap("arm_2")
	await frames(3)
	check("down + forward slash hits an enemy in front (aimed %s)" % player.slash.direction, ahead.health < ahead.max_health)
	Input.action_release("move_right")
	Input.action_release("move_down")
	ahead.free()
	await frames(40)

	await _run_aim_and_lean(ground_y)

	# --- a rock caught from beyond arm's reach comes to you, not you to it
	_teleport(Vector2(4 * TILE, ground_y))
	await _let_go()
	var far_rock := PEBBLE_SCENE.instantiate() as Pebble
	far_rock.position = player.global_position + Vector2(170, 10)
	level.add_child(far_rock)
	await frames(5)
	var far_arm: Arm = player._arms[2]
	player.carrying.attach(far_arm, far_rock)
	far_rock.grab()
	var yank := 0.0
	for i in 40:
		var before := player.global_position
		await get_tree().physics_frame
		yank = maxf(yank, player.global_position.distance_to(before))
	check("a rock caught from too far away comes to you (you move %.0f px a frame at most)" % yank,
		yank < 7.0 and far_rock.is_held() and far_rock.global_position.distance_to(player.global_position) < 80.0)
	await _let_go()
	far_rock.queue_free()
	await frames(20)

	# --- walking away from something you've only got one arm on: it lets go quickly
	for path: String in ["tests/dummies/normal", "enemies/lancer", "enemies/shellback", "tests/dummies/huge"]:
		_teleport(Vector2(9 * TILE, ground_y))
		player.facing = 1
		await _let_go()
		var big := await _spawn_enemy_at("res://%s.tscn" % path, player.global_position + Vector2(90, -20))
		big.speed = 0.0
		big.global_position.y = 23 * TILE - big.half_size().y - 1.0
		await frames(3)
		await tap("arm_3")
		await frames(25)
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
		await frames(25)
		check("walking away from a %s: it drags on you (down to %.0f px/s), then lets go after %d frames" % [path, slowest, took],
			had == 1 and took >= 8 and took < 45 and slowest < player.run_speed * 0.75 and player.state == Player.State.NORMAL and player.velocity.x < -player.run_speed * 0.85)
		Input.action_release("move_left")
		big.free()
		await frames(30)

	# --- the hotbar shows what each arm has grabbed
	var bar: Array[ArmSlot] = []
	for n in level.find_children("*", "", true, false):
		if n is ArmSlot:
			bar.append(n)
	check("hotbar has a slot per arm", bar.size() == Tools.ARM_SLOTS)
	var rock := PEBBLE_SCENE.instantiate() as Pebble
	level.add_child(rock)
	_teleport(Vector2(4 * TILE, ground_y))
	player.facing = 1
	await frames(20)
	rock.teleport(player.global_position + Vector2(60, 14))
	await tap("arm_3")
	await frames(12)
	check("grabbing a pebble shows it in that arm's slot", bar[2]._thing.visible and not bar[2]._tool.visible
		and bar[2]._thing._shapes.size() == 1 and not bar[3]._thing.visible)
	await tap("arm_3")
	await frames(3)
	check("...and throwing it clears the slot", not bar[2]._thing.visible and bar[2]._tool.visible)
	rock.queue_free()
	await frames(40)
	var big := await _spawn_enemy_at("res://tests/dummies/normal.tscn", player.global_position + Vector2(85, 4))
	big.icon = Tools.icon(Tools.SLASH)
	player.facing = 1
	await tap("arm_3")
	await frames(6)
	check("an enemy that needs more arms shows faded, with its own icon if it has one",
		bar[2]._thing.texture == big.icon and bar[2]._thing.modulate.a < 0.9)
	await tap("arm_4")
	await frames(6)
	check("...and fully in both slots once it's lifted", bar[2]._thing.modulate.a == 1.0 and bar[3]._thing.visible)
	big.free()
	await frames(3)
	check("...and clears when it's gone", not bar[2]._thing.visible and not bar[3]._thing.visible)
	await frames(30)

	# --- the menu
	var menu := (Game.get_node("GameMenu") as GameMenu).tools
	await _menu_tap("menu")
	check("menu opens and pauses", menu.is_visible_in_tree() and get_tree().paused)
	check("lists every tool", menu._tools.size() == Tools.INFO.size())
	await _menu_tap("arm_4")  # the first tool, Slash, is highlighted
	check("arm key puts the highlighted tool there; the slots swap", Game.loadout[3] == Tools.SLASH and Game.loadout[1] == Tools.NONE)
	await _menu_tap("move_down")
	await _menu_tap("arm_2")
	check("move down highlights the next tool", Game.loadout[1] == Tools.SHIELD and Game.loadout[0] == Tools.NONE)
	menu._slots[2].pressed.emit()
	menu._tools[0].pressed.emit()
	check("clicking a slot, then a tool", Game.loadout[2] == Tools.SLASH and Game.loadout[3] == Tools.NONE)
	await _menu_tap("menu")
	check("closes and unpauses", not menu.is_visible_in_tree() and not get_tree().paused)
	await frames(30)
	await tap("arm_3")
	check("the arm uses its new tool", player.slash.cooldown > 0.0 and player._arms[2].state == Arm.State.IDLE)
	Game.equip(0, Tools.SHIELD)
	Game.equip(1, Tools.SLASH)
	check("back to the starting tools", Game.loadout.slice(0, 4) == ([Tools.SHIELD, Tools.SLASH, Tools.NONE, Tools.NONE] as Array[StringName]))
	player._invuln_t = 0.0
	await frames(30)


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
	await frames(40)
	Input.action_press("arm_3")
	await frames(20)
	check("tentacle 1 grabs the near pebble", player._arms[2].held == near and near.is_held()
		and player._arms[3].state == Arm.State.IDLE)
	Input.action_press("arm_4")
	await frames(20)
	check("tentacle 2 grabs the other one at the same time", player._arms[3].held == far and far.is_held()
		and near.is_held() and player.busy_arms() == 0b1100)
	Input.action_release("arm_3")
	Input.action_release("arm_4")
	await tap("arm_2")
	check("...and you can still slash", player.slash.cooldown > 0.0)
	await tap("arm_3")
	check("each arm throws its own pebble", not near.is_held() and near.linear_velocity.length() > 400.0 and far.is_held())
	await frames(20)
	await tap("arm_4")
	check("...always, first press", not far.is_held() and far.linear_velocity.length() > 400.0)
	near.queue_free()
	far.queue_free()
	await frames(40)

	# --- things carried side by side don't overlap, wherever you point
	var pair: Array[Creature] = []
	for i in 2:
		pair.append(await _spawn_test_crawler())
		_teleport(pair[i].global_position + Vector2(-95, -9))
		player.facing = 1
		await frames(int(player.tentacle_cooldown * 60.0) + 2)
		await tap("arm_%d" % (i + 3))
		await frames(12)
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
		check("two enemies held apart, pointing %s" % ("ahead" if keys.is_empty() else str(keys)),
			pair[0].is_held() and pair[1].is_held() and not boxes[0].intersects(boxes[1]))
		if boxes[0].intersects(boxes[1]):
			print("    me %s, %s -> %s, %s -> %s" % [player.global_position, pair[0].global_position, pair[0].hold_point, pair[1].global_position, pair[1].hold_point])
		for key: String in keys:
			Input.action_release(key)
	await _let_go()
	for one in pair:
		one.queue_free()
	await frames(30)

	# --- softer hit knockback
	_teleport(Vector2(5 * TILE, ground_y))
	await frames(20)
	player._invuln_t = 0.0
	player.take_damage(1, player.global_position + Vector2(-20, 0))
	check("hit knockback (%.0f, %.0f)" % [player.velocity.x, player.velocity.y],
		is_equal_approx(player.velocity.x, player.hurt_knockback.x) and player.hurt_knockback.x < 320.0)
	player.health = 99
	player._invuln_t = 10.0
	await frames(60)

	# --- side slashes pop airborne enemies up (juggle), grounded ones stay down
	var c := await _spawn_test_crawler()
	_teleport(Vector2(c.global_position.x - 45, ground_y))
	player.facing = 1
	await frames(int(player.attack_cooldown * 60.0) + 10)
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	check("grounded enemy: side slash doesn't lift it (vy %.0f)" % c.velocity.y, c.velocity.y > -1.0)
	await frames(40)
	_teleport(Vector2(c.global_position.x - 45, ground_y))
	player.facing = 1
	await frames(5)
	c.take_hit(1, Vector2.UP)  # pop it into the air
	await frames(4)
	var vy_before := c.velocity.y
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	# (two frames of sinking after the pop; without the knock-up it'd be ~-130)
	check("airborne enemy: side slash knocks it up (vy %.0f -> %.0f)" % [vy_before, c.velocity.y],
		c.velocity.y <= -c.air_knock_up + 50.0)
	# and a real thrown pebble does the same, knocking it away from the thrower
	await frames(60)
	_teleport(Vector2(c.global_position.x - 110, ground_y))
	await frames(5)
	var rock := PEBBLE_SCENE.instantiate() as Pebble
	level.add_child(rock)
	c.take_hit(0, Vector2.UP)
	await frames(3)
	rock.teleport(c.global_position + Vector2(-60, 0))
	rock.throw(Vector2(player.throw_speed, -60.0))
	var hp_c := c.health
	var knocked := Vector2.ZERO
	for i in 30:
		await get_tree().physics_frame
		if c.health < hp_c:
			knocked = c.velocity
			break
	check("airborne enemy: thrown pebble knocks it up and away (v %.0f, %.0f)" % [knocked.x, knocked.y],
		c.health < hp_c and knocked.x > 100.0 and knocked.y <= -c.air_knock_up + 50.0)
	c.queue_free()
	await frames(30)

	# --- slashing a held enemy doesn't push you back
	c = await _spawn_test_crawler()
	_teleport(c.global_position + Vector2(-95, -9))
	player.facing = 1
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("arm_3")
	await frames(30)
	var hp_h := c.health
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	check("slashing a held enemy: it doesn't push you (hp %d -> %d, vx %.0f)" % [hp_h, c.health, player.velocity.x],
		c.health < hp_h and c.is_held() and player.velocity.x > -60.0 and player._control_lock_t <= 0.0)
	Input.action_release("arm_3")
	await _let_go()
	c.queue_free()
	await frames(40)

	# --- hitting something never takes the controls away, or your speed
	for way: String in ["move_right", "move_left"]:
		c = await _spawn_test_crawler()
		c.speed = 0.0
		c.weight = Creature.Weight.LARGE  # stays where it is
		_teleport(c.global_position + Vector2(-75, -9))
		player.facing = 1
		await frames(int(player.attack_cooldown * 60.0) + 2)
		var hp_s := c.health
		Input.action_press(way)
		await frames(1)
		player.facing = 1
		await tap("arm_2")
		var turned := 0.0
		for i in 8:
			turned = maxf(turned, player.velocity.x * (-1.0 if way == "move_right" else 1.0))
			await get_tree().physics_frame
		Input.action_release(way)
		if way == "move_right":
			check("slashing while you run: you keep running (hp %d -> %d, %.0f px/s)" % [hp_s, c.health, player.velocity.x], c.health < hp_s and turned < 1.0 and player.velocity.x > 60.0)
		else:
			check("...and you can back off right away (%.0f px/s)" % player.velocity.x, player.velocity.x < -60.0)
		c.queue_free()
		player._invuln_t = 0.0
		await frames(40)

	# --- slash a pebble on the ground: it flies off and hurts an enemy
	rock = PEBBLE_SCENE.instantiate() as Pebble
	level.add_child(rock)
	_teleport(Vector2(4 * TILE, ground_y))
	player.facing = 1
	await frames(10)
	rock.teleport(player.global_position + Vector2(40, 21 - Pebble.RADIUS - 0.5))
	c = await _spawn_test_crawler()
	c.global_position.x = player.global_position.x + 220.0
	await frames(int(player.attack_cooldown * 60.0) + 2)
	hp_c = c.health
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	check("slash knocks a pebble flying (%.0f px/s)" % rock.linear_velocity.x, rock.linear_velocity.x > 400.0)
	var pebble_hurt := false
	for i in 40:
		await get_tree().physics_frame
		if c.health < hp_c:
			pebble_hurt = true
			break
	check("...and the slashed pebble hurts an enemy", pebble_hurt)
	c.queue_free()
	await frames(30)

	# --- what it hits also flies off a bit away from you: up if it's above you, down if it's below
	var flew: Array[Vector2] = []
	for side: float in [-18.0, 0.0, 18.0]:
		rock = PEBBLE_SCENE.instantiate() as Pebble
		level.add_child(rock)
		_teleport(Vector2(4 * TILE, ground_y - 60.0))
		player.velocity = Vector2.ZERO
		player.facing = 1
		await frames(int(player.attack_cooldown * 60.0) + 2)
		_teleport(Vector2(4 * TILE, ground_y - 60.0))
		player.facing = 1
		rock.teleport(player.global_position + Vector2(40, side))
		Input.action_press("arm_2")
		await frames(2)
		Input.action_release("arm_2")
		flew.append(rock.linear_velocity)
		rock.queue_free()
		await frames(2)
	check("a slashed pebble also flies a bit away from you (%s)" % str(flew.map(func(v: Vector2) -> Vector2: return v.round())),
		flew[0].y < flew[1].y - 40.0 and flew[1].y < flew[2].y - 40.0 and flew.all(func(v: Vector2) -> bool: return v.x > 600.0))
	_teleport(Vector2(4 * TILE, ground_y))
	await frames(40)

	# --- a pebble you're holding isn't knocked away by your own slash
	rock = PEBBLE_SCENE.instantiate() as Pebble
	level.add_child(rock)
	_teleport(Vector2(4 * TILE, ground_y))
	player.facing = 1
	rock.teleport(player.global_position + Vector2(60, 21 - Pebble.RADIUS - 0.5))
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("arm_3")
	await frames(20)
	var was_held := rock.is_held()
	await frames(int(player.attack_cooldown * 60.0))
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	await frames(5)
	check("slashing doesn't knock a held pebble away", was_held and rock.is_held()
		and player._arms[2].state == Arm.State.HOLD)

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
	await frames(6)
	check("stuck pebble: the arm stretches to %.0f px (reach %.0f), then lets go and you walk on" % [longest, player.tentacle_range],
		pulled >= 0 and longest <= player.tentacle_range + 4.0 and player.velocity.x < -player.run_speed * 0.5)
	Input.action_release("move_left")
	rock.set_physics_process(true)
	await frames(10)
	rock.queue_free()
	await frames(30)

	# --- slashes go where you aim, even into the surface you're on
	_teleport(Vector2(5 * TILE, ground_y))
	await frames(int(player.attack_cooldown * 60.0) + 5)
	Input.action_press("move_down")
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	Input.action_release("move_down")
	check("down + attack on the ground slashes into the floor", player.slash.direction == Vector2.DOWN and player.is_on_floor())
	await frames(int(player.attack_cooldown * 60.0) + 5)
	_teleport(Vector2(43 * TILE - 12, 15 * TILE))
	await hold("move_right", 10)
	Input.action_press("move_right")
	await frames(int(player.attack_cooldown * 60.0) + 2)
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	check("on a wall, press toward it: look and slash into the wall (facing %d)" % player.facing,
		player.state == Player.State.CLING and player.facing == 1 and player.slash.direction == Vector2.RIGHT)
	Input.action_release("move_right")
	await frames(int(player.attack_cooldown * 60.0) + 5)
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	check("...and let go of the direction to slash away from it",
		player.state == Player.State.CLING and player.slash.direction == Vector2.LEFT)
	await frames(int(player.attack_cooldown * 60.0) + 5)
	_teleport(Vector2(9 * TILE + 16, ground_y))
	await frames(15)
	Input.action_press("move_up")
	Input.action_press("jump")
	await frames(30)
	Input.action_release("jump")
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	Input.action_release("move_up")
	check("on a ceiling, up + attack slashes into it", player.state == Player.State.CEILING and player.slash.direction == Vector2.UP)
	Input.action_press("jump")
	await frames(2)
	Input.action_release("jump")
	player._invuln_t = 0.0
	await frames(40)


## Run at full speed from the start area and jump off the spike pit's edge.
## Leaves move_right and jump held.
func _run_up_and_jump() -> void:
	_teleport(Vector2(3 * TILE, 23 * TILE - 21))
	await frames(10)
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
	var a := await _spawn_enemy_at("res://tests/dummies/tiny.tscn", player.global_position + Vector2(85, 0))
	var b := await _spawn_enemy_at("res://tests/dummies/tiny.tscn", player.global_position + Vector2(18, -76))
	for e: Creature in [a, b]:
		e.gravity = 0.0
		e.speed = 0.0
	await frames(3)
	check("marker is on the enemy ahead", player.marker.grab_target == a)
	Input.action_press("move_up")
	await frames(3)
	var marked := player.marker.grab_target
	await tap("arm_3")
	await frames(10)
	Input.action_release("move_up")
	check("aiming up moves it to the one above, and that's the one grabbed", marked == b and b.is_held() and not a.is_held())
	await _let_go()
	a.free()
	b.free()
	await frames(5)

	# --- no aim help on slashes and throws: they go where you point
	_teleport(Vector2(5 * TILE, ground_y))
	player.facing = 1
	var corner := await _spawn_enemy_at("res://tests/dummies/tiny.tscn", player.global_position + Vector2(48, -36))
	corner.gravity = 0.0
	corner.speed = 0.0
	await frames(20)
	corner.global_position = player.global_position + Vector2(48, -36)
	await frames(1)
	await tap("arm_2")
	await frames(6)
	check("a sideways slash misses an enemy above it", corner.health == corner.max_health)
	corner.free()
	for spot: Vector2 in [Vector2(210, 6), Vector2(120, -75)]:
		_teleport(Vector2(5 * TILE, ground_y))
		player.facing = 1
		await _let_go()
		var rock := PEBBLE_SCENE.instantiate() as Pebble
		rock.position = player.global_position + Vector2(40, 10)
		level.add_child(rock)
		await frames(2)
		await tap("arm_3")
		await frames(25)
		var held := rock.is_held()
		var foe := await _spawn_enemy_at("res://tests/dummies/small.tscn", player.global_position + spot)
		foe.gravity = 0.0
		foe.speed = 0.0
		await tap("arm_3")
		await frames(45)
		var was_hit := foe.health < foe.max_health
		check("a rock thrown straight ahead %s the enemy at %s" % ["hits" if was_hit else "misses", spot], held and was_hit == (spot.y > 0.0))
		foe.free()
		if is_instance_valid(rock):
			rock.queue_free()
		await frames(10)

	# --- tentacles still help a little: a bit off is fine, way off isn't
	for deg: float in [15.0, 40.0]:
		_teleport(Vector2(5 * TILE, ground_y))
		player.facing = 1
		await _let_go()
		var off := Vector2.from_angle(deg_to_rad(-deg)) * 85.0
		var mark := await _spawn_enemy_at("res://tests/dummies/tiny.tscn", player.global_position + off)
		mark.gravity = 0.0
		mark.speed = 0.0
		mark.global_position = player.global_position + off
		await frames(2)
		await tap("arm_3")
		await frames(12)
		check("tentacle at an enemy %d degrees off: %s" % [deg, "grabs it" if mark.is_held() else "misses"], mark.is_held() == (deg < 20.0))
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
		await tap("arm_3")
		await frames(8)
		var skewed := 0.0
		for i in 14:
			await get_tree().physics_frame
			skewed = maxf(skewed, absf(foe.visual.skew))
		var got := foe.is_held()
		if hp > 5:
			check("a healthy enemy squirms in your grip (%.2f)" % skewed, got and skewed > 0.1)
			await tap("arm_3")
			flew.append(foe.velocity.x)
			await frames(6)
			check("...and is on its guard once it's loose", foe.is_wary() and not foe.is_held())
			_teleport(foe.global_position + Vector2(-70, -4))
			await frames(4)
			await tap("arm_3")
			await frames(10)
			check("a tentacle slips off it", not foe.is_held() and player._arms[2].state != Arm.State.HOLD)
			await frames(int(foe.wary_time * 60.0))
			check("...but only for a moment", not foe.is_wary())
		else:
			check("a weak one hangs still", got and skewed < 0.05)
			foe.throw(Vector2(foe.throw_speed_mult() * player.throw_speed, 0.0))
			flew.append(foe.velocity.x)
			await frames(2)
			check("...flies further (%.0f, healthy %.0f px/s) and can be grabbed again right away" % [flew[1], flew[0]],
				flew[1] > flew[0] * 1.6 and not foe.is_wary())
		await _let_go()
		foe.free()
		await frames(20)

	# --- a planted tentacle lets you lean out from the wall and swings you back
	_teleport(Vector2(41 * TILE, 15 * TILE))
	Input.action_press("move_right")
	await tap("arm_3")
	for i in 40:
		await get_tree().physics_frame
		if player.state == Player.State.CLING:
			break
	Input.action_release("move_right")
	await frames(int(player.wrap_grace * 60.0) + 4)
	var home := player.global_position
	check("the tentacle stays planted on a normal wall", player.state == Player.State.CLING and player.grips.arms == ([player._arms[2]] as Array[Arm]))
	await hold("move_left", 45)
	var out := home.x - player.global_position.x
	check("holding away leans out without letting go (%.0f px)" % out,
		player.state == Player.State.LEAN and out > 40.0 and out < player.lean_reach + 6.0)
	Input.action_press("move_left")
	await tap("arm_2")
	check("can slash while leaning out", player.slash.active_t > 0.0 and player.state == Player.State.LEAN)
	Input.action_release("move_left")
	await frames(45)
	check("letting go swings back onto the wall", player.state == Player.State.CLING and player.global_position.distance_to(home) < 6.0)
	await hold("move_left", 30)
	await tap("jump")
	check("jump leaves the wall and frees the arm", player.state == Player.State.NORMAL and player.velocity.y < 0.0
		and player.velocity.x < 0.0 and player.grips.arms.is_empty())
	await frames(60)

	# --- both arms thrown at a wall at once: pulled there once, both stay on it
	_teleport(Vector2(41 * TILE, 15 * TILE))
	Input.action_press("move_right")
	Input.action_press("arm_4")
	await tap("arm_3")
	Input.action_release("arm_4")
	await frames(30)
	check("two arms thrown at a wall both stay planted", player.state == Player.State.CLING and player.grips.arms.size() == 2)
	Input.action_release("move_right")
	await hold("move_left", 30)
	var out2 := player.state == Player.State.LEAN
	await tap("arm_4")
	await frames(2)
	check("leaning out: one arm letting go leaves you on the other", out2 and player.state == Player.State.LEAN and player.grips.arms.size() == 1)
	await _let_go()
	await frames(60)

	# --- up off the ground on planted arms, and down from a ceiling
	_teleport(Vector2(5 * TILE, ground_y))
	await _let_go()
	Input.action_press("move_down")
	await tap("arm_3")
	await tap("arm_4")
	Input.action_release("move_down")
	await frames(15)
	var ground := player.global_position
	await hold("move_up", 40)
	var risen := ground.y - player.global_position.y
	check("planted on the ground: hold up to rise off it (%.0f px)" % risen,
		player.state == Player.State.LEAN and player.grips.arms.size() == 2 and risen > 40.0 and risen < player.lean_reach + 6.0)
	Input.action_press("move_up")
	await hold("move_right", 40)
	var walked := player.global_position - ground
	Input.action_release("move_up")
	check("two arms: walks along up there, ducking under the ledge (%.0f px, %.0f px up)" % [walked.x, -walked.y],
		player.state == Player.State.LEAN and walked.x > 120.0 and walked.y < -25.0)
	await frames(50)
	check("letting go sets you back down where you are, still attached", player.state == Player.State.NORMAL and player.is_on_floor()
		and player.grips.arms.size() == 2 and player.global_position.x - ground.x > 110.0)
	_teleport(Vector2(5 * TILE, ground_y))  # clear of the ledge again
	await _let_go()
	Input.action_press("move_down")
	await tap("arm_3")
	Input.action_release("move_down")
	await frames(12)
	await hold("move_up", 20)
	await hold("jump", 12)  # (a quick tap is a small hop)
	check("jumping from up there frees them", player.velocity.y < -100.0 and player.grips.arms.is_empty())
	await frames(80)
	await hold("move_up", 15)
	check("without planted arms, up does nothing on the ground", player.state == Player.State.NORMAL and player.is_on_floor())
	_teleport(Vector2(9 * TILE + 16, ground_y))
	await frames(10)
	Input.action_press("move_up")
	Input.action_press("jump")
	await frames(30)
	Input.action_release("jump")
	await tap("arm_3")
	await frames(12)
	Input.action_release("move_up")
	var roof := player.global_position
	Input.action_press("move_right")
	await hold("move_down", 35)
	Input.action_release("move_right")
	var hung := player.global_position - roof
	check("planted on a ceiling: lean down, sideways too (%.0f, %.0f)" % [hung.x, hung.y],
		player.state == Player.State.LEAN and hung.y > 30.0 and hung.x > 20.0)
	await frames(50)
	check("...and back up to it", player.state == Player.State.CEILING and player.grips.arms.size() == 1)
	await _let_go()
	await tap("jump")
	await frames(60)

	# --- one arm can't walk: it only leans
	_teleport(Vector2(5 * TILE, ground_y))
	await _let_go()
	Input.action_press("move_down")
	await tap("arm_3")
	Input.action_release("move_down")
	await frames(12)
	Input.action_press("move_up")
	await hold("move_right", 60)
	Input.action_release("move_up")
	check("one arm only leans out (%.0f px)" % (player.global_position.x - 5 * TILE),
		player.state == Player.State.LEAN and player.global_position.x - 5 * TILE < player.lean_reach + 6.0)
	await _let_go()
	await frames(40)

	# --- walking on tentacles stops at the spike pit instead of going into it
	_teleport(Vector2(10 * TILE, ground_y))
	Input.action_press("move_down")
	await tap("arm_3")
	await tap("arm_4")
	Input.action_release("move_down")
	await frames(12)
	var health_before := player.health
	Input.action_press("move_up")
	await hold("move_right", 90)
	check("walking up there stops at the edge of the pit (x %.0f, edge at %d)" % [player.global_position.x, 13 * TILE],
		player.state == Player.State.LEAN and player.health == health_before
		and player.global_position.x > 13 * TILE - 10 and player.global_position.x < 13 * TILE + 45)
	Input.action_release("move_up")
	await _let_go()
	await frames(40)

	# --- along a wall, off it
	_teleport(Vector2(41 * TILE, 16 * TILE))
	Input.action_press("move_right")
	Input.action_press("arm_4")
	await tap("arm_3")
	Input.action_release("arm_4")
	await frames(12)
	Input.action_release("move_right")
	await frames(20)
	var off_wall := player.global_position
	Input.action_press("move_left")
	await hold("move_up", 50)
	Input.action_release("move_left")
	check("two arms on a wall: climbs %.0f px while %.0f px off it" % [off_wall.y - player.global_position.y, off_wall.x - player.global_position.x],
		player.state == Player.State.LEAN and off_wall.y - player.global_position.y > 120.0 and off_wall.x - player.global_position.x > 35.0)
	await _let_go()
	await frames(60)

	# --- between floor and ceiling (on the upper platform)
	_teleport(Vector2(5 * TILE, 6 * TILE - 21))
	await frames(10)
	Input.action_press("move_down")
	await tap("arm_3")
	Input.action_release("move_down")
	await frames(12)
	Input.action_press("move_up")
	await tap("arm_4")
	Input.action_release("move_up")
	await frames(40)
	var mid_y := (player.grips.span_lo + player.grips.span_hi) * 0.5
	check("an arm thrown up from the floor holds you between floor and ceiling (%.0f px high)" % (player.grips.span_hi - player.grips.span_lo),
		player.state == Player.State.SPAN and player.grips.span_axis == Vector2.DOWN and absf(player.global_position.y - mid_y) < 4.0)
	var from_x := player.global_position.x
	var highest := 0.0
	var lowest := 0.0
	Input.action_press("move_right")
	for i in 50:
		await get_tree().physics_frame
		highest = minf(highest, player.global_position.y - mid_y)
		lowest = maxf(lowest, player.global_position.y - mid_y)
	Input.action_release("move_right")
	check("moves along between them (%.0f px), swinging %.0f px up and %.0f down" % [player.global_position.x - from_x, -highest, lowest],
		player.state == Player.State.SPAN and absf(player.global_position.x - from_x - player.run_speed * 50.0 / 60.0) < 30.0 and highest < -6.0 and lowest > 6.0)
	await tap("arm_3")
	await frames(50)
	check("letting go of the floor pulls you up to the ceiling", player.state == Player.State.CEILING and player.grips.arms.size() == 1)
	await _let_go()
	await tap("jump")
	await frames(80)

	# --- one arm on each wall of the shaft: climb between them, swinging
	for n in level.get_children():
		if n is Snack and absf(n.global_position.x - 40 * TILE) < 100.0:
			n.queue_free()  # it would catch the critter in there instead
	_teleport(Vector2(41 * TILE, 16 * TILE))
	Input.action_press("move_right")
	await tap("arm_3")
	await frames(12)
	Input.action_release("move_right")
	await frames(20)
	await tap("arm_4")  # no direction: away from the wall you're on
	await frames(35)
	var middle := (player.grips.span_lo + player.grips.span_hi) * 0.5
	check("an arm thrown across from your wall holds you between both (%.0f px wide)" % (player.grips.span_hi - player.grips.span_lo),
		player.state == Player.State.SPAN and player.grips.arms.size() == 2 and absf(player.global_position.x - middle) < 4.0)
	await frames(30)
	var from_y := player.global_position.y
	Input.action_press("move_up")
	var left_most := 0.0
	var right_most := 0.0
	for i in 60:
		await get_tree().physics_frame
		left_most = minf(left_most, player.global_position.x - middle)
		right_most = maxf(right_most, player.global_position.x - middle)
	Input.action_release("move_up")
	check("climbs up between them (%.0f px in a second), swinging %.0f px left and %.0f right" % [
		from_y - player.global_position.y, -left_most, right_most],
		player.state == Player.State.SPAN and absf(from_y - player.global_position.y - player.climb_up_speed) < 25.0 and left_most < -6.0 and right_most > 6.0)
	await hold("move_down", 20)
	await hold("move_left", 25)
	check("left moves over toward the left wall", player.state == Player.State.SPAN and player.global_position.x < middle - 25.0)
	await tap("arm_3")
	await frames(45)
	check("letting go of the right wall swings you onto the left one", player.state == Player.State.CLING
		and player._wall_dir == -1 and player.grips.arms.size() == 1)
	await tap("arm_3")
	await frames(30)
	var again := player.state == Player.State.SPAN
	await tap("jump")
	check("jump lets go of both", again and player.state == Player.State.NORMAL and player.grips.arms.is_empty() and player.velocity.y < 0.0)
	await frames(70)

	# --- pressing the planted arm again lets go; without a tentacle nothing changed
	_teleport(Vector2(41 * TILE, 15 * TILE))
	Input.action_press("move_right")
	await tap("arm_3")
	await frames(40)
	Input.action_release("move_right")
	await hold("move_left", 30)
	var leaning := player.state == Player.State.LEAN
	await tap("arm_3")
	await frames(2)
	check("pressing its arm again lets go", leaning and player.state == Player.State.NORMAL and player.grips.arms.is_empty())
	await frames(60)
	_teleport(Vector2(43 * TILE - 12, 14 * TILE))
	await hold("move_right", 15)
	var clung := player.state == Player.State.CLING
	await hold("move_left", 4)
	check("clinging without a tentacle still lets go straight away", clung and player.state == Player.State.NORMAL)
	await frames(60)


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
	await frames(10)
	var ink0 := player.ink
	Input.action_press("dash")
	await frames(2)
	Input.action_release("dash")
	check("dash spends ink (%.0f -> %.0f)" % [ink0, player.ink], is_equal_approx(player.ink, ink0 - player.dash_ink_cost))
	await frames(40)

	# --- no ink, no dash
	_teleport(Vector2(5 * TILE, ground_y))
	await frames(10)
	player.ink = player.dash_ink_cost - 1.0
	Input.action_press("dash")
	await frames(2)
	Input.action_release("dash")
	check("can't dash without enough ink", player.state != Player.State.DASH)
	await frames(30)

	# --- eat threshold is 1-1.5x the nail damage and shows on the enemy
	var t := Game.eat_threshold
	check("eat threshold %.1f is 1-1.5x nail damage %d" % [t, player.attack_damage],
		t >= player.attack_damage * 1.0 and t <= player.attack_damage * 1.5)
	var c := await _spawn_test_crawler()
	check("full-health crawler isn't edible", not c.can_be_eaten())
	c.take_hit(player.attack_damage, Vector2.ZERO)
	check("one nail hit: still not edible (hp %d)" % c.health, not c.can_be_eaten())
	c.take_hit(player.attack_damage, Vector2.ZERO)
	await frames(2)
	check("two nail hits: edible (hp %d), bar turns pink" % c.health,
		c.can_be_eaten() and c._bar_fill.color.r > 0.6 and c._bar_fill.color.g < 0.5)
	c.queue_free()
	await frames(5)

	# --- holding the tentacle on a healthy enemy pins it in front of you
	c = await _spawn_test_crawler()
	player._invuln_t = 10.0
	_teleport(c.global_position + Vector2(-95, -9))
	player.facing = 1
	await frames(1)
	Input.action_press("arm_3")
	await frames(30)
	var gap := c.global_position.x - player.global_position.x
	check("holding the tentacle grabs the enemy", c.is_held() and player._arms[2].state == Arm.State.HOLD)
	check("held enemy pinned in slash range (%.0f px)" % gap, gap > 25.0 and gap < 70.0)
	# slash the enemy you're holding
	var hp := c.health
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	await frames(10)
	check("slash an enemy while holding it (%d -> %d)" % [hp, c.health], c.health < hp and c.is_held())
	Input.action_release("arm_3")
	await tap("arm_3")
	await frames(2)
	check("pressing again throws it", is_instance_valid(c) and not c.is_held())
	c.queue_free()
	await frames(30)

	# --- hold a weak enemy: it gets reeled in and eaten, healing a mask
	c = await _spawn_test_crawler()
	c.health = 4
	_teleport(c.global_position + Vector2(-95, -9))
	player.facing = 1
	player.health = 2
	player.ink = 0.0
	await frames(1)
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
	check("holding a weak enemy eats it", eaten)
	check("eating isn't instant: chewed for %.2f s" % (chew_frames / 60.0),
		chew_start >= 0 and chew_frames >= int(player.eat_time * 60.0) - 2)
	check("eating heals a mask (2 -> %d)" % player.health, player.health == 3)
	check("eating also refills plenty of ink (%.0f)" % player.ink, player.ink >= 40.0)
	player.health = 99

	# --- while chewing: slow, and no slashing or tentacles until it's down
	c = await _spawn_test_crawler()
	c.health = 4
	_teleport(c.global_position + Vector2(-90, -9))
	player.facing = 1
	await frames(int(player.tentacle_cooldown * 60.0) + 2)
	Input.action_press("arm_3")
	for i in 60:
		await get_tree().physics_frame
		if player.carrying.is_eating():
			break
	Input.action_press("move_left")
	await frames(20)
	var chew_v := absf(player.velocity.x)
	Input.action_press("arm_2")
	Input.action_press("arm_4")
	await frames(3)
	check("chewing: you crawl along (%.0f px/s vs %.0f)" % [chew_v, player.run_speed],
		player.carrying.is_eating() and chew_v > 20.0 and chew_v < player.run_speed * 0.4)
	check("chewing: can't slash", player.carrying.is_eating() and player.slash.cooldown <= 0.0)
	check("chewing: can't throw the other tentacle", player.carrying.is_eating() and player._arms[3].state == Arm.State.IDLE)
	Input.action_release("arm_2")
	Input.action_release("arm_4")
	var chew_y := player.global_position.y
	var chew_peak := chew_y
	Input.action_press("jump")
	for i in 20:
		await get_tree().physics_frame
		chew_peak = minf(chew_peak, player.global_position.y)
	Input.action_release("jump")
	check("chewing: only a tiny hop (%.0f px vs %.0f)" % [chew_y - chew_peak, player.jump_height],
		player.carrying.is_eating() and chew_y - chew_peak > 3.0 and chew_y - chew_peak < player.jump_height * 0.25)
	for i in 90:
		await get_tree().physics_frame
		if not player.carrying.is_eating():
			break
	Input.action_release("arm_3")
	await frames(30)
	check("...full speed again once it's eaten (%.0f px/s)" % absf(player.velocity.x),
		not is_instance_valid(c) and absf(player.velocity.x) > player.run_speed * 0.9)
	Input.action_release("move_left")
	await frames(20)
	Input.action_press("arm_2")
	await frames(2)
	check("...and you can slash again", player.slash.cooldown > 0.0)
	Input.action_release("arm_2")
	await frames(30)

	# --- slashing an enemy refills ink
	c = await _spawn_test_crawler()
	_teleport(c.global_position + Vector2(-50, -9))
	player.facing = 1
	player.ink = 20.0
	await frames(int(player.tentacle_cooldown * 60.0) + 2)  # shared delay from the tentacle
	Input.action_press("arm_2")
	await frames(2)
	Input.action_release("arm_2")
	await frames(5)
	check("slash hit refills ink (20 -> %.0f)" % player.ink, is_equal_approx(player.ink, 20.0 + player.ink_per_hit))
	c.queue_free()
	await frames(30)

	# --- healthy enemies wriggle free eventually
	c = await _spawn_test_crawler()
	_teleport(c.global_position + Vector2(-95, -9))
	player.facing = 1
	await frames(1)
	Input.action_press("arm_3")
	await frames(int(c.struggle_time * 60.0) - 10)
	var still_held := c.is_held()
	await frames(30)
	check("healthy enemy wriggles free after %.1f s" % c.struggle_time,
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
	await frames(2)
	Input.action_release("dash")
	await frames(20)
	var tap_dist := player.global_position.x - x0
	check("tapped dash costs %.0f ink (left %.0f)" % [player.dash_ink_cost, player.ink],
		is_equal_approx(player.ink, player.max_ink - player.dash_ink_cost))
	await frames(60)

	# --- held dash: drains faster the longer you hold, caps at 50, goes further
	_teleport(air)
	player.facing = 1
	x0 = player.global_position.x
	Input.action_press("dash")
	await frames(8)  # wind-up + a moment
	var i1 := player.ink
	await frames(10)
	var early := i1 - player.ink
	var i2 := player.ink
	await frames(10)
	var later := i2 - player.ink
	await frames(40)
	Input.action_release("dash")
	await frames(20)
	var hold_dist := player.global_position.x - x0
	var spent := player.max_ink - player.ink
	check("holding drains faster over time (%.1f then %.1f ink per 10 frames)" % [early, later], later > early and early > 0.0)
	check("one dash spends at most %.0f ink (spent %.1f)" % [player.dash_max_ink, spent], absf(spent - player.dash_max_ink) < 0.5)
	check("held dash goes further (%.0f px vs %.0f tapped)" % [hold_dist, tap_dist], hold_dist > tap_dist * 2.0)
	await frames(60)

	# --- partial hold lands in between
	_teleport(air)
	player.facing = 1
	Input.action_press("dash")
	await frames(14)
	Input.action_release("dash")
	await frames(30)
	spent = player.max_ink - player.ink
	check("short hold spends between %.0f and %.0f (%.1f)" % [player.dash_ink_cost, player.dash_max_ink, spent],
		spent > player.dash_ink_cost + 1.0 and spent < player.dash_max_ink - 1.0)
	await frames(60)

	# --- arms planted on the ground while you run: faster with each, up to four
	for i in 4:
		Game.equip(i, Tools.NONE)
	_teleport(Vector2(3 * TILE, 23 * TILE - 21))
	await _let_go()
	player.facing = 1
	Input.action_press("move_down")
	for i in 4:
		await tap("arm_%d" % (i + 1))
	Input.action_release("move_down")
	await frames(12)
	var planted := player.grips.arms.size()
	Input.action_press("move_right")
	await frames(30)
	var top := player.velocity.x
	var stretched := 0.0
	for i in 10:
		await get_tree().physics_frame
		for arm in player.grips.arms:
			stretched = maxf(stretched, (arm.anchor - player.global_position).length())
	check("four arms on the ground: %.0f px/s (running is %.0f)" % [top, player.run_speed],
		planted == 4 and absf(top - player.run_speed * 2.6) < 20.0)
	check("they step along with you (never further than %.0f px)" % stretched, stretched < 85.0 and player.grips.arms.size() == 4)
	await tap("jump")
	await frames(14)
	check("jumping frees them, but keeps the speed (%.0f)" % player.velocity.x,
		player.grips.arms.is_empty() and player.velocity.x > player.run_speed * 1.4)
	Input.action_release("move_right")
	await frames(70)

	# --- pressing down + forward while running plants one without stopping
	_teleport(Vector2(3 * TILE, 23 * TILE - 21))
	await _let_go()
	Input.action_press("move_right")
	await frames(20)
	Input.action_press("move_down")
	await tap("arm_3")
	Input.action_release("move_down")
	await frames(25)
	check("down + arm while running plants it on the move (%.0f)" % player.velocity.x,
		player.grips.arms.size() == 1 and absf(player.velocity.x - player.run_speed * 1.4) < 8.0)
	Input.action_release("move_right")
	await _let_go()
	Game.equip(0, Tools.SHIELD)
	Game.equip(1, Tools.SLASH)
	await frames(40)


func _run_steer_and_ledges() -> void:
	print("  -- dash steering & ledge grabs --")
	# --- held dash steers toward the pressed direction (open water above the pit)
	_teleport(Vector2(15 * TILE, 2 * TILE))
	player.facing = 1
	var p0 := player.global_position
	Input.action_press("dash")
	await frames(12)
	Input.action_press("move_down")
	await frames(20)
	var v := player.velocity
	Input.action_release("move_down")
	Input.action_release("dash")
	check("held dash turns toward the held direction (v = %.0f, %.0f)" % [v.x, v.y],
		player.state == Player.State.DASH or v.y > 400.0)
	check("...and actually curved down (moved %.0f right, %.0f down)" % [player.global_position.x - p0.x, player.global_position.y - p0.y],
		player.global_position.y - p0.y > 60.0 and player.global_position.x - p0.x > 60.0)
	await frames(90)

	# --- reversing a held dash sheds speed, swings round, then builds it back up
	# (open water in the gap above the spike pit, well clear of the ceiling)
	_teleport(Vector2(14 * TILE + 16, 12 * TILE))
	player.facing = 1
	Input.action_press("dash")
	await frames(10)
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
	check("U-turn slows into the turn without stalling (lowest %.0f px/s)" % min_speed,
		min_speed < player.dash_speed * 0.8 and min_speed >= 150.0)
	check("...and swings back round (heading back after %d frames)" % turned_frames, turned_frames > 5 and turned_frames < 40)
	await frames(90)

	# --- a tapped dash doesn't steer once it has launched
	_teleport(Vector2(15 * TILE, 2 * TILE))
	player.facing = 1
	p0 = player.global_position
	Input.action_press("dash")
	await frames(2)
	Input.action_release("dash")
	await frames(5)  # past the wind-up (aiming during the wind-up is allowed)
	Input.action_press("move_down")
	await frames(7)
	Input.action_release("move_down")
	check("tapped dash stays straight (dy %.0f)" % (player.global_position.y - p0.y), absf(player.global_position.y - p0.y) < 12.0)
	await frames(90)

	# --- walking off a ledge and steering back doesn't grab its side...
	# (block top, walk left off its edge at col 43 into the shaft; its side wall is tall)
	_teleport(Vector2(45 * TILE, 6 * TILE - 21))
	player._invuln_t = 10.0  # the block-top crawler mustn't knock us around mid-test
	await frames(10)
	Input.action_press("move_left")
	for i in 60:
		await get_tree().physics_frame
		if not player.is_on_floor():
			break
	Input.action_release("move_left")
	Input.action_press("move_right")
	await frames(12)
	check("steering back after walking off a ledge doesn't grab it", player.state != Player.State.CLING)
	# ...unless you also hold down
	Input.action_press("move_down")
	for i in 40:
		await get_tree().physics_frame
		if player.state == Player.State.CLING:
			break
	check("steering back + down does grab it", player.state == Player.State.CLING and player._wall_dir == 1)
	Input.action_release("move_down")
	Input.action_release("move_right")
	await frames(30)

	# --- walking to a ledge edge without down: walk right off, no hang
	_teleport(Vector2(9 * TILE, 19 * TILE - 21))
	await frames(10)
	var hung := false
	Input.action_press("move_right")
	for i in 30:
		await get_tree().physics_frame
		if player.state == Player.State.CLING:
			hung = true
	Input.action_release("move_right")
	check("walking off a ledge without down doesn't hang", not hung)
	await frames(60)


## Nothing here falls, flies or stops like it would in air (see Water).
func _run_water() -> void:
	print("  -- under water --")
	var open_water := Vector2(12 * TILE + 16, 14 * TILE)
	_teleport(Vector2(5 * TILE, 23 * TILE - 21))
	player._invuln_t = 60.0

	# --- the body doesn't sway or wobble about while we move (it makes people motion sick)
	var leaned := 0.0
	var beats := 0  # how often it turned from growing to shrinking or back
	var width := player.visual.scale.x
	var way := 0.0
	for step in 120:
		if step % 30 == 0:
			Input.action_release("move_left" if step % 60 == 0 else "move_right")
			Input.action_press("move_right" if step % 60 == 0 else "move_left")
		if step == 40:
			Input.action_press("jump")
		await get_tree().physics_frame
		await get_tree().process_frame
		leaned = maxf(leaned, maxf(absf(player.visual.skew), absf(player.visual.rotation)))
		var change := player.visual.scale.x - width
		if absf(change) > 0.002:
			beats += int(signf(change) == -way)
			way = signf(change)
		width = player.visual.scale.x
	for key: String in ["move_left", "move_right", "jump"]:
		Input.action_release(key)
	check("running to and fro and jumping, the body stays upright (%.2f) and doesn't wobble (%d)" % [leaned, beats], leaned < 0.01 and beats <= 3)
	await frames(30)
	_teleport(Vector2(5 * TILE, 23 * TILE - 21))

	# --- flung by something that caught us, we leave bubbles behind, but only on the way
	player.heal(player.max_health)
	player._invuln_t = 0.0
	var catcher := Node2D.new()
	level.add_child(catcher)
	catcher.global_position = player.global_position + Vector2(0, -40)
	var caught := player.catch_by(catcher, 1)
	player.fling_at(player.global_position + Vector2(200, -60), 0)
	await frames(3)
	var bubbles: CPUParticles2D = player.visual._wake
	var on_the_way := player.is_flung() and bubbles.emitting
	await until(func() -> bool: return player.state == Player.State.NORMAL and player.is_on_floor(), 200)
	await frames(60)
	check("flung through the water you leave bubbles behind, and not for ever after", caught and on_the_way and not bubbles.emitting)
	catcher.free()
	player.heal(player.max_health)
	player._invuln_t = 60.0
	_teleport(Vector2(5 * TILE, 23 * TILE - 21))

	# --- creatures sink at a steady speed, the heavy ones faster
	var sinking: Array[float] = []
	for path: String in ["tiny", "small", "normal"]:
		var foe := (load("res://tests/dummies/%s.tscn" % path) as PackedScene).instantiate() as Creature
		foe.position = open_water
		foe.speed = 0.0
		level.add_child(foe)
		await frames(55)
		sinking.append(foe.velocity.y)
		foe.free()
	check("small creatures sink slowly, heavy ones faster %s" % [sinking.map(roundi)],
		sinking[0] > 100.0 and sinking[0] < sinking[1] and sinking[1] < sinking[2] and sinking[2] < 220.0)

	# --- knocked away in mid-water one keeps drifting, and loses speed evenly
	var c := await _spawn_test_crawler()
	c.global_position = open_water
	c.speed = 0.0
	await frames(3)
	c.take_hit(1, Vector2.RIGHT)
	var hardest := 0.0
	var before := c.velocity.x
	for i in 25:
		await get_tree().physics_frame
		hardest = maxf(hardest, before - c.velocity.x)
		before = c.velocity.x
	check("knocked off its feet it drifts on (%.0f px/s) without a jolt (%.0f)" % [before, hardest], before > 20.0 and hardest < 40.0)
	c.free()

	# --- snacks: dropped ones sink slower than a pebble, others drift back to where they live
	var crumb := SNACK_SCENE.instantiate() as Snack
	crumb.position = open_water
	crumb.pop_out(Vector2(110, -120))
	level.add_child(crumb)
	await frames(70)
	check("dropped snacks sink slowly (%.0f px/s)" % crumb._drift.y, crumb._drift.y > 40.0 and crumb._drift.y < 70.0)
	crumb.free()
	var snack := SNACK_SCENE.instantiate() as Snack
	snack.position = open_water
	level.add_child(snack)
	await frames(2)
	snack.grab()
	snack.hold_point = open_water + Vector2(60, 0)
	await frames(30)
	snack.release_hold()
	await frames(2)
	var let_go := snack.position.distance_to(open_water)
	await frames(240)
	check("let go of one and it drifts home (from %.0f to %.0f px)" % [let_go, snack.position.distance_to(open_water)],
		let_go > 40.0 and snack.position == open_water)
	snack.free()

	var scrap := (load("res://world/scrap.tscn") as PackedScene).instantiate() as Scrap
	scrap.position = open_water
	level.add_child(scrap)
	await frames(2)
	scrap.grab()
	scrap.hold_point = open_water + Vector2(60, 0)
	await frames(30)
	scrap.release_hold()
	await frames(2)
	let_go = scrap.position.distance_to(open_water)
	await frames(240)
	check("...and so do things you can take with you (from %.0f px)" % let_go, let_go > 40.0 and scrap.position == open_water)
	scrap.free()

	# --- a dash runs out instead of stopping dead, and stirs up what's lying around
	var pebble := PEBBLE_SCENE.instantiate() as Pebble
	level.add_child(pebble)
	Game.unlock(Abilities.DASH)
	player.ink = player.max_ink
	player.facing = 1
	_teleport(Vector2(5 * TILE, 23 * TILE - 21))
	pebble.teleport(player.global_position + Vector2(75, 14))
	await frames(40)
	var lay := pebble.global_position.x
	var from := player.global_position.x
	Input.action_press("dash")
	await frames(2)
	Input.action_release("dash")
	var at := player.global_position.x
	var last := 0.0
	hardest = 0.0
	for i in 50:
		await get_tree().physics_frame
		var speed := (player.global_position.x - at) * 60.0
		at = player.global_position.x
		hardest = maxf(hardest, last - speed)
		last = speed
	check("a dash runs out softly (%.0f px/s at once at most) after %.0f px" % [hardest, at - from], hardest < 170.0 and at - from > 100.0 and at - from < 125.0)
	check("...and pushes a pebble aside (%.0f px)" % absf(pebble.global_position.x - lay), absf(pebble.global_position.x - lay) > 2.0)
	pebble.free()

	# --- something thrown to you doesn't jump about on its way
	var keepsake := (load("res://world/keepsake.tscn") as PackedScene).instantiate() as Keepsake
	keepsake.position = open_water
	level.add_child(keepsake)
	keepsake.give_up(open_water + Vector2(-150, -120))
	var furthest := 0.0
	var was := keepsake.position
	for i in 70:
		await get_tree().physics_frame
		furthest = maxf(furthest, keepsake.position.distance_to(was))
		was = keepsake.position
	check("a keepsake flies smoothly (%.0f px a frame at most) and arrives" % furthest, furthest < 14.0 and keepsake.reachable and keepsake.position == open_water)
	keepsake.free()


## The debug option (F7).
func _run_invulnerable() -> void:
	print("  -- invulnerable --")
	var key := InputEventAction.new()
	key.action = "debug_invulnerable"
	key.pressed = true
	_teleport(Vector2(5 * TILE, 23 * TILE - 21))
	player.heal(99)
	player._invuln_t = 0.0
	await frames(5)
	var full := player.health
	var hud := level.find_children("*", "Hud", true, false)[0] as Hud
	Debug._unhandled_input(key)
	check("its key turns it on, and the hearts gold", Debug.invulnerable and hud._masks[0].color == Hud.MASK_SAFE)
	player.take_damage(1, player.global_position + Vector2(40, 0))
	check("a hit does nothing", player.health == full and player.state == Player.State.NORMAL)
	check("you can't be caught either", not player.catch_by(player, 1) and player.state == Player.State.NORMAL)
	player.hit_hazard()
	check("spikes send you back, but cost nothing", player.health == full and player.state == Player.State.FROZEN)
	await frames(60)
	Debug._unhandled_input(key)
	player._invuln_t = 0.0
	player.take_damage(1, player.global_position + Vector2(40, 0))
	check("off again, hits hurt", not Debug.invulnerable and player.health == full - 1 and hud._masks[0].color != Hud.MASK_SAFE)
	player.heal(99)
	await frames(60)


## A slash or a tentacle bursts them, and they don't get in the way of anything.
func _run_mushrooms() -> void:
	print("  -- mushrooms --")
	var floor_y := 23 * TILE
	var clumps: Array[Glow] = []
	for x: float in [45.0, 110.0, 400.0]:
		var clump := (load("res://world/glow.tscn") as PackedScene).instantiate() as Glow
		clump.position = Vector2(5 * TILE + x, floor_y)
		level.add_child(clump)
		clumps.append(clump)
	_teleport(Vector2(5 * TILE, floor_y - 21))
	player.facing = 1
	player.ink = 10.0
	await frames(30)
	check("they aren't cut by walking up to them", not clumps.any(func(c: Glow) -> bool: return c.is_cut))
	check("and tentacles don't aim at them", player.marker.grab_target is not Glow)
	await tap("arm_2")
	await frames(10)
	check("a slash bursts the one in reach, not the next", clumps[0].is_cut and not clumps[1].is_cut)
	check("...which gives no ink", player.ink <= 10.0)
	for food: Node in level.find_children("*", "Snack", true, false):
		food.free()  # or it goes for that
	await tap("arm_3")
	await frames(25)
	check("a tentacle bursts what it lashes through", clumps[1].is_cut and not clumps[2].is_cut)
	await frames(30)
	check("the stems stay, and glow a little", clumps[0]._light.energy > 0.2 and clumps[0]._light.energy < 0.5
		and (clumps[0].get_node("Visual/Stems") as CanvasItem).visible and not (clumps[0].get_node("Visual/Cap2") as CanvasItem).visible)
	for clump in clumps:
		clump.free()


## A fresh crawler in the flat start area, 4 tiles right of the player's test spot.
func _spawn_test_crawler() -> Creature:
	var c: Creature = (load("res://tests/dummies/small.tscn") as PackedScene).instantiate()
	c.position = Vector2(11 * TILE, 23 * TILE - 11.5)
	level.add_child(c)
	await frames(2)
	return c


func _find_crawler() -> Creature:
	for c in level.get_children():
		if c is Creature and not c.is_queued_for_deletion():
			return c
	return null
