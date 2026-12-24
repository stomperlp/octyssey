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
	await _talk(0)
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
	await frames(int(Court.BREAK_TIME * 60.0) + 4)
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
	ball.hold_point = ring + Vector2(-60, -60)
	await frames(40)
	ball.hold_point = ring + Vector2(0, -50)
	await frames(40)
	ball.hold_point = ring + Vector2(0, 40)
	await frames(30)
	check("jump up and carry it down through the ring: two (%d)" % _court().yours, _court().yours == 7)
	_player().set_physics_process(true)
	await _next_ball()

	ring = _court().her_basket.position
	await _drop(Vector2(600, 600), ring + Vector2(0, -60))
	check("in the left one it's hers, whoever threw it (%d)" % _court().hers, _court().hers == 3 and _court().yours == 7 and _court()._for_whom == _player())
	check("the board shows both", _board() == "You 7, Pia 3")
	await _next_ball()
	ball.teleport(Vector2(1210, 334))  # on top of the board
	await frames(30)
	check("it never stays lying out of reach", await until(func() -> bool: return ball.position.y > 600.0, 300))

	# --- with real key presses
	await _next_ball()
	_court().yours = 0
	_court().hers = 0
	_player().global_position = Vector2(_court().your_basket.position.x - 350.0, 619.5)
	await _hand_over(_player())
	await frames(20)
	Input.action_press("move_up")
	Input.action_press("move_right")
	await frames(9)
	check("while you hold it you see where it would go", _court()._arc.size() == Court.ARC_STEPS)
	var seen := _court()._arc.duplicate()
	await tap("arm_2")
	Input.action_release("move_up")
	Input.action_release("move_right")
	await frames(1)
	check("throwing it lets go of it", ball.holder == null and _court()._arc.is_empty())
	await frames(17)
	var off := INF
	for point in seen:
		off = minf(off, point.distance_to(ball.global_position))
	check("...and that's where it goes (%.0f px off)" % off, off < 16.0)
	await frames(100)


# ---------------------------------------------------------------- who has the ball

func _taking_it() -> void:
	await _next_ball()
	var ball := _court()._ball
	var pia := _court().pia
	_court().pia.doing = Pia.Doing.WAITING
	ball.give_to(pia)
	await frames(40)
	check("Pia carries it (%.0f px away)" % ball.global_position.distance_to(pia.global_position), ball.holder == pia and ball.global_position.distance_to(pia.global_position) < 60.0)
	_player().global_position = pia.global_position + Vector2(70, -20.5)
	_player().facing = -1
	await _arm()
	check("your tentacle can't get it", ball.holder == pia)
	_player().global_position = pia.global_position + Vector2(70, -20.5)
	await tap("arm_1")
	await frames(10)
	check("neither can the slash", ball.holder == pia)
	ball.is_open = true
	await _arm()
	check("when she lifts it, you can take it", ball.holder == _player())
	_player().global_position = pia.global_position + Vector2(56, -20.5)
	pia.doing = Pia.Doing.PLAYING
	pia._snap_cd = 0.0
	check("she raises her claw at you", await until(func() -> bool: return pia._snap_t > 0.0, 60) and ball.holder == _player())
	check("...and knocks it out of your arms", await until(func() -> bool: return ball.holder == null, 60))
	check("nobody has it right away", not ball.is_free_for(pia) and not ball.is_free_for(_player()))
	check("your arm is free again", _player().carrying.arms_on(ball).is_empty())
	pia.doing = Pia.Doing.WAITING
	await _next_ball()

	await _hand_over(_player())
	_player().global_position = pia.global_position + Vector2(56, -20.5)
	pia.doing = Pia.Doing.PLAYING
	pia._snap_cd = 0.0
	await until(func() -> bool: return pia._snap_t > 0.0, 60)
	_player().global_position = pia.global_position + Vector2(260, -20.5)
	ball.global_position = _player().global_position
	await frames(40)
	check("step away in time and you keep it", ball.holder == _player())
	pia.doing = Pia.Doing.WAITING

	_court()._held_t = Court.HOLD_TIME - 1.0
	await frames(5)
	check("you're told to throw", _court()._counter.visible and "Throw" in _court()._counter.text)
	await frames(70)
	check("hold it too long and it's hers", _court()._for_whom == pia and _court()._next_t > 0.0)
	await _next_ball()
	check("...you don't hold it any more", ball.holder != _player())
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
	check("...and stays on the floor and the court", pia.position.x > 64.0 and pia.position.x < 1216.0 and pia.position.y <= pia.floor_y)
	check("she's harder to beat each time", range(1, Pia.SKILLS.size()).all(func(i: int) -> bool:
		return Pia.SKILLS[i]["speed"] > Pia.SKILLS[i - 1]["speed"] and Pia.SKILLS[i]["spread"] < Pia.SKILLS[i - 1]["spread"]))
	check("...but never faster than you", Pia.SKILLS[-1]["speed"] < _player().run_speed)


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
