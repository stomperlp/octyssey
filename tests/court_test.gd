extends TestCase
## Checks pebble ball against Pia: the way there, talking, scoring, who may take the ball
## from whom, winning and losing. Whole games are played by court_sim.gd. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/court_test.tscn

const HOOPS := "res://levels/hoop_room.tscn"
const COURT := "res://levels/court.tscn"


func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	await get_tree().process_frame
	await _way_there()
	await _baskets()
	await _again()
	await _taking_it()
	await _pia_plays()
	await _endings()
	finish()


func _way_there() -> void:
	get_tree().change_scene_to_file(HOOPS)
	await get_tree().scene_changed
	for what in Unlocks.all():
		Game.set_unlocked(what, what in [Abilities.TENTACLE, Tools.SLASH])
	Game.equip(0, Tools.SLASH)
	await frames(20)
	await _use("GateToCourt")
	check("Shelby's room leads to the court", get_tree().current_scene.scene_file_path == COURT)
	await _use("GateToHoops")
	check("...and back", get_tree().current_scene.scene_file_path == HOOPS)
	await _use("GateToCourt")
	await _talk(1)
	check("saying no is fine", not _court().playing and Game.recall(Court.MET, false))
	var pearls := Game.pearls
	await _warm_up()
	check("saying yes starts a game, for free", _court().playing and Game.pearls == pearls and _court()._ball != null)
	_player().global_position = _court().get_node("GateToHoops").global_position + Vector2(0, -20.5)
	await frames(10)
	await tap("move_up")
	await frames(40)
	check("no leaving in the middle of it", _court() != null and _court().playing)


# ---------------------------------------------------------------- scoring

func _baskets() -> void:
	_court().pia.doing = Pia.Doing.WAITING  # she stands aside for now
	var ball := _court()._ball
	var ring := _court().your_basket.position
	await _drop(Vector2(ring.x - 100.0, 600), ring + Vector2(6, -60))
	check("from near: two points (%d)" % _court().yours, _court().yours == 2 and _court().hers == 0)
	check("then it's Pia's ball", _court()._for_whom == _court().pia)
	_player().global_position = ball.global_position + Vector2(-70, 0)
	_court().pia._bark_t = 0.0
	Input.action_press("arm_2")
	var told := await until(func() -> bool: return _court().pia._bark_t > 0.0, 12)
	Input.action_release("arm_2")
	check("reach for it, and she says so (\"%s\")" % _court().pia._bark.text, told and _court().pia._bark.text in Court.PLACEHOLDER_BARKS["my_ball"])
	check("...and you don't get it", ball.holder == null)
	await until(func() -> bool: return _court()._next_t <= 0.0, 120)
	await frames(2)
	check("...which you can't have yet", ball.kept_for == _court().pia and ball.is_held() and not ball.is_free_for(_player()))
	await frames(int(Court.KEPT_TIME * 60.0) + 4)
	check("...but not forever", ball.kept_for == null and not ball.is_held())
	await _drop(Vector2(ring.x - Court.FAR - 5.0, 600), ring + Vector2(-6, -60))
	check("from behind the line: three (%d)" % _court().yours, _court().yours == 5)
	await _next_ball()

	ball.teleport(ring + Vector2(0, 60))
	ball.throw(Vector2(0, -520))
	await frames(100)
	check("up through the net and down again doesn't count (%d)" % _court().yours, _court().yours == 5)
	ball.teleport(ring + Vector2(-60, -30))
	ball.throw(Vector2(0, 100))
	await frames(40)
	check("past it doesn't either", _court().yours == 5)

	# --- dunking: carried down through the ring
	await _hand_over(_player())
	ball.kept_for = null
	_player().set_physics_process(false)
	for spot: Vector2 in [Vector2(-60, -60), Vector2(0, -50), Vector2(0, 40)]:
		ball.hold_point = ring + spot
		for i in 40:
			_court()._held_t = 0.0  # (this takes the test longer than it may)
			await get_tree().physics_frame
	check("jump up and carry it down through the ring: two (%d)" % _court().yours, _court().yours == 7)
	_player().set_physics_process(true)
	await _next_ball()

	ring = _court().her_basket.position
	await _drop(Vector2(600, 600), ring + Vector2(0, -60))
	check("in the left one it's hers, whoever threw it (%d)" % _court().hers, _court().hers == 3 and _court().yours == 7 and _court()._for_whom == _player())
	check("the board shows both", _board() == "You 7, Pia 3")
	await _next_ball()
	_court().yours = 0
	ball.teleport(_court().your_basket.position + Vector2(150, 110))
	ball.throw(Ball.launch(ball.global_position, _court().your_basket.position, 1.1))
	await until(func() -> bool: return _court().yours > 0, 120)
	check("the hoops float: you can throw from behind them too (%d)" % _court().yours, _court().yours == 2)
	await _next_ball()

	# --- nothing helps the ball in
	ring = _court().your_basket.position
	var had := _court().yours
	ball.teleport(ring + Vector2(-45, -80))
	ball.throw(Vector2(0, 60))
	await frames(12)
	check("nothing pulls the ball into the hoop (%.0f px beside it)" % (ring.x - ball.position.x), absf(ring.x - 45.0 - ball.position.x) < 4.0)
	await frames(50)
	check("...so beside it is beside it", _court().yours == had)

	# --- with real key presses
	await _next_ball()
	_court().yours = 0
	_court().hers = 0
	_player().global_position = Vector2(_court().your_basket.position.x - 350.0, 619.5)
	Input.action_press("move_up")
	Input.action_press("move_right")
	Input.action_press("arm_2")
	await _hand_over(_player())
	check("while you hold it you see where it would go", _court()._arc.size() == Court.ARC_STEPS)
	var short := _court()._arc[-1].distance_to(ball.global_position)
	await until(func() -> bool: return _player()._arms[1].clicks == ThrowCharge.CLICKS, 60)
	await frames(2)
	check("the key held down as you catch it winds up at once: further (%.0f, then %.0f px)" % [short, _court()._arc[-1].distance_to(ball.global_position)],
		ball.holder == _player() and _court()._held_t < Court.HOLD_TIME and _court()._arc[-1].distance_to(ball.global_position) > short * 1.4)
	var seen := _court()._arc.duplicate()
	Input.action_release("arm_2")
	await frames(1)
	Input.action_release("move_up")
	Input.action_release("move_right")
	await frames(1)
	check("throwing it lets go of it", ball.holder == null and _court()._arc.is_empty())
	await frames(17)
	var off := INF
	for point in seen:
		off = minf(off, point.distance_to(ball.global_position))
	check("...and that's where it goes (%.0f px off)" % off, off < 16.0)
	check("both of you may have it by then", ball.is_free_for(_player()) and ball.is_free_for(_court().pia))
	_player()._arms[2].clicks = 3
	_player().carrying.attach(_player()._arms[2], ball)
	check("a fresh catch isn't wound up yet, whatever the last throw was", _player()._arms[2].clicks == 0)
	_player().tentacles.cancel()
	await frames(100)

	# --- half a second, whatever you do
	for winding: bool in [false, true]:
		await _next_ball()
		_player().global_position = Vector2(640, 619.5)
		if winding:
			Input.action_press("arm_2")
		await _hand_over(_player())
		var got_it := ball.holder == _player()
		await frames(60)
		check("standing still you keep it", got_it and ball.holder == _player() and _court()._held_t < 0.1)
		Input.action_press("move_right")
		var time := 0
		while ball.holder == _player() and time < 100:
			await get_tree().physics_frame
			time += 1
		Input.action_release("move_right")
		check("walking you don't: it's gone after %.2f s, and %s" % [time / 60.0, "flies as far as you've wound up" if winding else "slips away"],
			time > 30 and time <= int(Court.HOLD_TIME * 60.0) + 6 and (ball.linear_velocity.length() > 400.0) == winding)
		Input.action_release("arm_2")
		await frames(60)
	await _next_ball()
	_player().global_position = Vector2(900, 619.5)
	Input.action_press("arm_2")
	await _hand_over(_player())
	Input.action_release("arm_2")
	await frames(3)
	check("only a tap to catch it doesn't throw it", ball.holder == _player())
	await frames(60)


# ---------------------------------------------------------------- having it back, and dribbling

func _again() -> void:
	var ball := _court()._ball
	_court().pia.doing = Pia.Doing.WAITING

	# --- a press is enough, wherever it is around you
	var slowest := 0
	for off: Vector2 in [Vector2(70, 0), Vector2(100, 0), Vector2(70, -70), Vector2(-60, 0), Vector2(0, -90)]:
		await _on_your_own(640.0)
		ball.teleport(_player().global_position + off)
		Input.action_press("arm_2")
		var time := 0
		while ball.holder != _player() and time < 60:
			await get_tree().physics_frame
			time += 1
		Input.action_release("arm_2")
		slowest = maxi(slowest, time)
	check("your arm has the ball after %d ms at most, on any side of you" % (slowest * 1000 / 60), slowest <= 5)

	# --- up and down again: the clock goes on
	await _on_your_own(640.0)
	await _hand_over(_player())
	Input.action_press("move_right")
	await until(func() -> bool: return _court()._held_t > 0.25, 60)
	Input.action_release("move_right")
	Input.action_press("move_up")
	await tap("arm_2")
	await until(func() -> bool: return ball.holder == null, 10)
	check("you can have your own throw back at once", ball.is_free_for(_player()) and not ball.is_free_for(_court().pia))
	var clock := _court()._held_t
	await tap("arm_2")
	check("...and get it", await until(func() -> bool: return ball.holder == _player(), 6))
	check("...but the clock goes on where it was (%.2f s, %.2f s)" % [clock, _court()._held_t], clock > 0.2 and _court()._held_t >= clock)
	Input.action_release("move_up")
	await frames(4)

	# --- it has been on the floor: a new clock
	await tap("arm_2")
	await until(func() -> bool: return ball.holder == null, 10)
	await until(func() -> bool: return ball.bounced, 120)
	check("on the floor it counts as bounced", ball.bounced)
	_player().global_position = Vector2(ball.position.x - 40.0, 619.5)
	await _hand_over(_player())
	check("...and then the clock starts anew (%.2f s)" % _court()._held_t, _court()._held_t < 0.1)

	# --- the other one gets it: a new clock too
	_court()._held_t = 0.4
	ball.give_to(_court().pia)
	check("when Pia gets it she has all her time", _court()._held_t == 0.0)

	# --- down and the button: dribbling, standing, walking, and at full speed on two planted arms
	for planted: int in [-1, 0, 2]:
		await _on_your_own(200.0)
		for arm: StringName in [Abilities.THIRD_ARM, Abilities.FOURTH_ARM]:
			Game.set_unlocked(arm, planted == 2)
		if planted == 2:
			Input.action_press("move_down")
			await tap("arm_4")
			await frames(30)
			await tap("arm_3")
			await frames(12)
			check("two arms are planted", _player().grips.arms.size() == 2)
		ball.teleport(_player().global_position + Vector2(40, 0))
		Input.action_press("move_down")
		if planted >= 0:
			Input.action_press("move_right")
		Input.action_press("arm_2")
		var pats := 0
		var had := false
		var most := 0.0
		var from := _player().global_position.x
		for f in 150:
			await get_tree().physics_frame
			pats += int(had and ball.holder == null)
			had = ball.holder == _player()
			most = maxf(most, _court()._held_t)
		var name_it: String = {-1: "standing", 0: "walking", 2: "running on two planted arms"}[planted]
		var at_least: float = {-1: -1.0, 0: 350.0, 2: 600.0}[planted]
		check("you can dribble %s (%d times, %.0f px along, %.2f s on the clock at most)" % [name_it, pats, _player().global_position.x - from, most],
			pats >= 5 and most < Court.HOLD_TIME * 0.6 and ball.global_position.distance_to(_player().global_position) < _player().tentacle_range
			and _player().global_position.x - from > at_least)
		for key: String in ["move_down", "move_right", "arm_2"]:
			Input.action_release(key)

	for arm: StringName in [Abilities.THIRD_ARM, Abilities.FOURTH_ARM]:
		Game.set_unlocked(arm, false)

	# --- no time left: not even juggling it helps
	await _on_your_own(640.0)
	await _hand_over(_player())
	_court()._held_t = Court.HOLD_TIME
	await until(func() -> bool: return ball.holder == null, 10)
	ball._slips_t = 0.0
	check("your time was up: you can't have it back in the air", not ball.is_free_for(_player()) and ball.is_free_for(_court().pia))
	check("...but once it has been on the floor", await until(func() -> bool: return ball.is_free_for(_player()), 200) and ball.bounced)

	# --- she takes it while you dribble: your arm doesn't go after it later
	await _on_your_own(640.0)
	ball.teleport(_player().global_position + Vector2(40, 0))
	Input.action_press("move_down")
	Input.action_press("arm_2")
	await until(func() -> bool: return ball.holder == _player(), 30)
	await until(func() -> bool: return ball.holder == null, 30)
	check("a dribbled ball is anybody's at once", ball.patted and ball.is_free_for(_court().pia))
	ball.give_to(_court().pia)
	await frames(3)
	check("if Pia takes it in between, that was it with dribbling", not _player()._arms[1].dribbles)
	Input.action_release("move_down")
	Input.action_release("arm_2")
	await frames(60)


## The ball is loose and yours to take, and you're standing here.
func _on_your_own(x: float) -> void:
	await _next_ball()
	_player().tentacles.cancel()
	_player().global_position = Vector2(x, 619.5)
	_player().velocity = Vector2.ZERO
	_player().facing = 1
	await frames(20)
	_court()._held_t = 0.0
	_court().pia.position = Vector2(1180, _court().pia.floor_y)
	_court()._ball.knock_loose(Vector2.ZERO)
	_court()._ball._slips_t = 0.0
	_court()._ball.since_throw = 10.0
	_court()._ball.kept_for = null
	_court()._ball.dead = false


# ---------------------------------------------------------------- who has the ball

func _taking_it() -> void:
	await _next_ball()
	var ball := _court()._ball
	var pia := _court().pia
	_court().pia.doing = Pia.Doing.WAITING
	ball.teleport(pia.global_position + Vector2(0, -60))
	ball.give_to(pia)
	await frames(15)
	check("Pia carries it (%.0f px away)" % ball.global_position.distance_to(pia.global_position), ball.holder == pia and ball.global_position.distance_to(pia.global_position) < 90.0)
	pia._speed.x = 100.0
	pia.set_physics_process(false)
	check("...but not for long either, when she moves", await until(func() -> bool: return ball.holder == null, int(Court.HOLD_TIME * 60.0) + 2))
	pia.set_physics_process(true)
	await frames(40)
	ball.give_to(pia)
	_player().global_position = pia.global_position + Vector2(70, -20.5)
	_player().facing = -1
	await tap("arm_2")
	await frames(12)
	check("while she has a grip on it your tentacle can't get it", ball.holder != _player())
	await frames(60)
	ball.give_to(pia)
	_player().global_position = pia.global_position + Vector2(70, -20.5)
	_player().facing = -1
	pia._looks = 1.0
	ball.is_open = true
	await tap("arm_2")
	check("when she lifts it, you can take it", await until(func() -> bool: return ball.holder == _player(), 20))
	await frames(60)
	await _next_ball()
	check("it never breaks, and never hurts", ball.hitboxes().is_empty() and is_instance_valid(ball))
	ball.shatter()
	await frames(2)
	check("...not even if it should", is_instance_valid(_court()._ball))


# ---------------------------------------------------------------- her game

func _pia_plays() -> void:
	seed(4)
	var pia := _court().pia
	pia.skill = Pia.SKILLS[2]
	_player().global_position = Vector2(1150, 619.5)
	_court().hers = 0
	pia.doing = Pia.Doing.PLAYING
	pia.ready_up()
	check("left alone, she scores", await until(func() -> bool: return _court().hers > 0, 2400))
	check("...and stays on the court", pia.position.x > 64.0 and pia.position.x < 1216.0 and pia.position.y <= pia.floor_y)

	# --- into the ball's way
	var ball := _court()._ball
	var caught := 0
	var jumped := 0
	for i in 12:
		await _next_ball()
		pia.position = Vector2(700, pia.floor_y)
		pia.ready_up()
		pia._hands_t = 0.0
		ball.teleport(Vector2(480, 560))
		ball.throw(Vector2(430, -330))
		ball.thrown_by = _player()
		pia._had_it = _player()
		var top := pia.floor_y
		for f in 90:
			await get_tree().physics_frame
			top = minf(top, pia.position.y)
			if ball.holder == pia:
				caught += 1
				jumped += int(pia.position.y < pia.floor_y - 15.0)
				break
	check("a ball that flies over: she gets in front of it (%d of 12) and catches it in a jump (%d)" % [caught, jumped], caught >= 9 and jumped >= 5)

	# --- also right up to the hoop
	_court().hers = 0
	var kept := 0
	for i in 10:
		await _next_ball()
		pia.position = Vector2(900, pia.floor_y)
		pia.ready_up()
		pia._hands_t = 0.0
		_player().global_position = Vector2(200, 619.5)
		_court().yours = 0
		ball.teleport(Vector2(740, 575))
		pia._had_it = _player()
		ball.holder = _player()
		ball.throw(Ball.launch(ball.global_position, _court().your_basket.position, 1.2))
		await until(func() -> bool: return ball.holder == pia or _court().yours > 0, 100)
		kept += int(ball.holder == pia)
	check("she gets most throws before the hoop does, if she's near enough (%d of 10)" % kept, kept >= 7)

	# --- she takes it from you
	await _next_ball()
	pia.position = Vector2(560, pia.floor_y)
	pia.ready_up()
	_player().global_position = Vector2(700, 619.5)
	_player().velocity = Vector2.ZERO
	await _hand_over(_player())
	check("stand around with the ball, and she takes it", await until(func() -> bool: return ball.holder == pia, 120))

	# --- ready to jump in front of her: she waits
	_court().hers = 0
	var waits := [0, 0]
	for far: int in 2:
		for i in 6:
			await _next_ball()
			_court().hers = 0
			_player().global_position = Vector2(270.0 + 150.0 - 215.0 if far == 0 else 1100.0, 619.5)
			_player().velocity = Vector2.ZERO
			pia.position = Vector2(420, pia.floor_y)
			pia._speed = Vector2.ZERO
			pia._hands_t = 0.0
			await frames(15)
			ball.dead = false
			ball.kept_for = null
			ball._slips_t = 0.0
			pia._take()
			pia._shows = false
			pia._slams = false
			pia._fancy = false
			var since := 0
			while ball.holder == pia and since < 200:
				await get_tree().physics_frame
				since += 1
			waits[far] += since
	check("with you ready to jump she holds on longer than with you far away (%.2f s, %.2f s)" % [waits[0] / 360.0, waits[1] / 360.0], waits[0] > waits[1] * 1.3)

	# --- standing in front of the hoop doesn't stop her for good
	await _next_ball()
	pia.position = Vector2(420, pia.floor_y)
	pia._take()
	pia._mine_t = 3.0
	pia._let_go(Vector2(0, -300), 0.0)
	pia._take()
	check("the longer she has the ball, the more she dares, also across her own passes", pia._boldness() > 0.5)
	_court().hers = 0
	_player().global_position = Vector2(300, 619.5)
	_player().velocity = Vector2.ZERO
	var tried := [false]
	var see := func(by: Node2D) -> void: tried[0] = tried[0] or (by == pia and ball.linear_velocity.y < 0.0 and pia._hands_t > 0.55)
	ball.thrown.connect(see)
	for i in 900:
		await get_tree().physics_frame
		if tried[0] or _court().hers > 0:
			break
	ball.thrown.disconnect(see)
	check("...so she throws in the end, with you right under her hoop", tried[0] or _court().hers > 0)

	# --- nothing you don't have
	var you := _player()
	check("she's as fast as you with two arms planted (%.0f)" % Pia.SPEED, is_equal_approx(Pia.SPEED, you.run_speed * (1.0 + 2.0 * you.grip_speed_bonus)))
	check("...jumps no higher, and needs longer for it", Pia.HOP * Pia.HOP / (2.0 * Pia.GRAVITY) <= you.jump_height and Pia.HOP / Pia.GRAVITY >= you.jump_time_to_apex)
	check("...and reaches less far", Pia.REACH < you.tentacle_range)
	var speeds := {}
	var fastest := 0.0
	var hardest := 0.0
	var highest := 0.0
	_player().global_position = Vector2(700, 619.5)
	for i in 1800:
		var holds := ball.holder == pia
		var most := pia._strength() + 60.0
		await get_tree().physics_frame
		_court().hers = 0  # (or she wins in the middle of this)
		_court().yours = 0
		if _court()._next_t > 0.0:
			continue
		if holds and ball.holder == null and ball.thrown_by == pia:
			hardest = maxf(hardest, ball.linear_velocity.length() / most)
		speeds[roundi(absf(pia.going()) / 20.0)] = true
		fastest = maxf(fastest, absf(pia.going()))
		highest = maxf(highest, pia.floor_y - pia.position.y)
	check("in a game she keeps to that: %.0f px/s, %.0f px high, throws with %.0f %% of what she may" % [fastest, highest, hardest * 100.0],
		fastest <= Pia.SPEED + 1.0 and highest <= you.jump_height + 1.0 and hardest <= 1.02)
	check("she strolls and she sprints (%d different speeds)" % speeds.size(), speeds.size() >= 8)
	check("she's harder to beat each time", range(1, Pia.SKILLS.size()).all(func(i: int) -> bool:
		return ["react", "misjudge", "spread", "snatch"].all(func(what: String) -> bool: return Pia.SKILLS[i][what] < Pia.SKILLS[i - 1][what])))


func _endings() -> void:
	var pearls := Game.pearls
	_court().hers = Court.POINTS - 2
	_court()._next_t = 0.0
	_court()._on_scored(false, false)
	await frames(5)
	check("lost: nothing paid, nothing taken", not _court().playing and Game.pearls == pearls and Game.recall(Court.WINS, 0) == 0)
	check("the ball's gone and the way out is open", _court()._ball == null and (_court().get_node("GateToHoops") as Spot).on and _court().pia.on)
	await frames(30)
	for wins: int in [1, 2]:
		await _talk(0)
		check("another game starts at 0 : 0", _court().playing and _court().yours == 0 and _court().hers == 0 and _court().pia.skill == Pia.SKILLS[wins - 1])
		_court().yours = Court.POINTS - 2
		_court()._on_scored(false, true)
		await frames(5)
		check("won %d: %s" % [wins, "33 pearls" if wins == 1 else "no more pearls"], Game.pearls == pearls + Court.PRIZE and Game.recall(Court.WINS, 0) == wins)
		await frames(30)
	await _use("GateToHoops")
	check("and off you go", get_tree().current_scene.scene_file_path == HOOPS)


# ---------------------------------------------------------------- helpers

func _court() -> Court:
	return get_tree().current_scene as Court


func _player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


func _use(gate: String) -> void:
	_player().global_position = get_tree().current_scene.get_node(gate).global_position + Vector2(0, -20.5)
	_player().velocity = Vector2.ZERO
	await frames(10)
	await tap("move_up")
	await frames(70)


## Her three throws before the first game.
func _warm_up() -> void:
	await _talk(0)
	var court := _court()
	check("before the first game you throw a few on your own", court.warming_up and not court.playing and court._ball != null and court.pia.doing == Pia.Doing.WAITING)
	var ring := court.your_basket.position
	for step: Array in [["anywhere", 200.0, 200.0], ["behind the hoop", 200.0, -120.0], ["behind the line", 200.0, 340.0]]:
		var before := court._step
		if before > 0:
			await until(func() -> bool: return court._next_t <= 0.0, 200)
			await _drop(ring - Vector2(step[1], 0), ring + Vector2(0, -60))
			check("...%s: from elsewhere doesn't count" % step[0], court._step == before)
		await until(func() -> bool: return court._next_t <= 0.0, 200)
		await _drop(ring - Vector2(step[2], 0), ring + Vector2(0, -60))
		check("...one from %s" % step[0], court._step == before + 1)
	await until(func() -> bool: return _dialog() != null, 200)
	check("then she explains the rest", _dialog() != null and Game.recall(Court.WARMED_UP, false))
	for i in 60:
		var dialog := _dialog()
		if dialog == null or dialog._answers.visible:
			break
		await _menu_tap("jump")
	await _menu_tap("jump")
	await frames(10)


func _arm() -> void:
	await frames(20)
	await tap("arm_2")
	await frames(25)


## Drops it from here, as if it had been thrown from there.
func _drop(from: Vector2, at: Vector2) -> void:
	var ball := _court()._ball
	ball.teleport(at)
	ball.throw(Vector2(0, 60))
	ball.thrown_from = from
	await frames(50)


## Skips the break after a basket.
func _next_ball() -> void:
	await until(func() -> bool: return _court()._next_t <= 0.0, 200)
	_court()._ball.kept_for = null
	_court()._clock_of = null
	await frames(3)


## Straight into your arm.
func _hand_over(to: Player) -> void:
	var ball := _court()._ball
	ball.kept_for = null
	ball._slips_t = 0.0
	ball.teleport(to.global_position + Vector2(30, 0))
	await frames(2)
	to.carrying.attach(to._arms[1], ball)
	ball.grab()
	await frames(2)


func _board() -> String:
	var texts := _court().board._lines.get_children().filter(func(l: Node) -> bool: return not l.is_queued_for_deletion()).map(func(l: Node) -> String: return (l as Label).text)
	var out: Array[String] = []
	for i in range(0, texts.size(), 2):
		out.append("%s %s" % [texts[i], texts[i + 1]])
	return ", ".join(out)


func _dialog() -> Dialog:
	var found := _court().find_children("*", "Dialog", false, false)
	return found[0] as Dialog if not found.is_empty() else null


func _menu_tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame
	await get_tree().process_frame


func _talk(answer: int) -> void:
	await until(func() -> bool: return _court().pia.position.y >= _court().pia.floor_y, 120)  # (she may be in the middle of a jump)
	_player().global_position = _court().pia.global_position + Vector2(20, -20.5)
	await frames(10)
	await tap("move_up")
	for i in 60:
		var dialog := _dialog()
		if dialog == null or dialog._answers.visible:
			break
		await _menu_tap("jump")
	for i in answer:
		await _menu_tap("move_down")
	await _menu_tap("jump")
	await frames(10)
