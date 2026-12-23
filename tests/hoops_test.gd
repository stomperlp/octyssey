extends TestCase
## Checks the hoops and barriers, and the hoop game: talking to Shelby, the challenge,
## playing for points, pearls, the score board and the secret. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/hoops_test.tscn

const ROOM := "res://levels/hoop_room.tscn"
const REEF := "res://levels/reef.tscn"
const FLOOR := 619.5  # where the octopus stands


func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	await get_tree().process_frame
	await _parts()
	await _always_possible()
	await _challenge()
	await _points()
	await _secret()
	finish()


# ---------------------------------------------------------------- hoops and barriers

func _parts() -> void:
	await _go(ROOM)
	var left := _hoop(Vector2(700, 300))
	var right := _hoop(Vector2(900, 300))
	left.lit_time = 1.0
	var barrier := (load("res://world/barrier.tscn") as PackedScene).instantiate() as Barrier
	barrier.id = &"test"
	barrier.position = Vector2(1000, 640)
	_level().add_child(barrier)
	await frames(3)
	check("a barrier knows its hoops", barrier._all == 2)

	var pebble := _pebble(left.position + Vector2(-60, 0))
	pebble.grab()
	for i in 40:
		pebble.hold_point = left.position + Vector2(-60 + i * 3, 0)
		await get_tree().physics_frame
	check("carrying a pebble through doesn't count", pebble.position.x > left.position.x + 30.0 and not left.lit)
	pebble.queue_free()
	_pebble(left.position + Vector2(-80, -50)).throw(Vector2(700, 0))
	await frames(30)
	check("past it doesn't count", not left.lit)
	_pebble(left.position + Vector2(80, 0)).throw(Vector2(-700, -60))
	await frames(20)
	check("through it does, from behind too", left.lit)
	check("one of two isn't enough", barrier._lit == 1 and not barrier.open)
	await frames(70)
	check("...and it goes out again", not left.lit and barrier._lit == 0)
	left._light_up(null)
	await frames(20)
	var rock := (load("res://world/rock.tscn") as PackedScene).instantiate() as Rock
	rock.position = right.position + Vector2(-90, 0)
	_level().add_child(rock)
	await frames(2)
	rock.throw(Vector2(700, -20))
	await frames(100)
	check("both in time: open for good (one with a big rock)", barrier.open and left.lit and right.lit)

	var nest := _level().get_node("Nest1") as PebbleNest
	await frames(60)
	check("the nest has its pebbles ready (%d)" % _near(nest).size(), _near(nest).size() == nest.ready_pebbles)
	for i in 6:
		for lying in _near(nest):
			lying.teleport(Vector2(860 + i * 10, 630))
		await frames(130)
	check("...and makes more, but not without end (%d)" % nest._grown.size(),
		_near(nest).size() == nest.ready_pebbles and nest._grown.size() <= nest.most_pebbles)


## Every hoop there is, and every one it makes up, can be hit before it closes.
func _always_possible() -> void:
	await _go(ROOM)
	var room := _level()
	var maker := room.maker
	check("pebbles fly the way it thinks they do (%.1f px off)" % await _path_error(maker), await _path_error(maker) < 6.0)
	var sinking := _pebble(Vector2(640, 200))
	await frames(70)
	check("in the water they sink slowly (%.0f px/s)" % sinking.linear_velocity.y, sinking.linear_velocity.y > 60.0 and sinking.linear_velocity.y < 160.0)
	sinking.queue_free()
	var bad: Array[String] = []
	for hoop: Hoop in room._challenge:
		var best := 0.0
		for from in maker.stands:
			for aim in HoopMaker.AIMS:
				best = maxf(best, _hit_share(hoop, maker.path(from, aim)))
		if best < 0.15:
			bad.append("%s (%.2f)" % [hoop.name, best])
	check("the challenge can be done without jumping %s" % [bad], bad.is_empty())
	var last := Vector2.INF
	var shares: Array[float] = []
	for n in 150:
		var hoop := maker.make(n, last)
		room.add_child(hoop)
		var share := _hit_share(hoop, maker.path(hoop.way["from"] - Vector2(0, hoop.way["lift"]), hoop.way["aim"]))
		shares.append(share)
		if share <= 0.0 or hoop.time_limit < 6.9 or not HoopRoom.HOOP_AREA.has_point(hoop.position):
			bad.append("%d (%.2f)" % [n, share])
		last = hoop.position
		hoop.free()
	check("150 made-up ones can all be hit %s" % [bad], bad.is_empty())
	var early: float = shares.slice(0, 15).reduce(func(a: float, b: float) -> float: return a + b) / 15.0
	var late: float = shares.slice(100).reduce(func(a: float, b: float) -> float: return a + b) / 50.0
	check("...and they get harder: a well aimed throw hits %d %% of the time at first, %d %% later" % [early * 100, late * 100], late < early - 0.1)


## How many of the moments it's there are good ones for this throw, from 0 to 1.
func _hit_share(hoop: Hoop, flight: PackedVector2Array) -> float:
	var good := 0
	var all := 0
	for start in range(0, int(hoop.time_limit * 60.0) - flight.size(), 6):
		all += 1
		var before := Vector2.INF
		for i in flight.size():
			var phase := PI * (start + i) / 60.0 / hoop.move_time
			var at := hoop._home + hoop.move_by * (0.5 - 0.5 * cos(phase)) + Vector2(cos(phase) - 1.0, sin(phase)) * hoop.circle
			var turned := hoop._start_rotation + deg_to_rad(hoop.turn_speed) * (start + i) / 60.0
			var now := (flight[i] - at).rotated(-turned) / hoop.size
			if before != Vector2.INF and (before.x < 0.0) != (now.x < 0.0) and absf(before.lerp(now, before.x / (before.x - now.x)).y) < Hoop.OPENING:
				good += 1
				break
			before = now
	return good / maxf(all, 1.0)


func _path_error(maker: HoopMaker) -> float:
	var flight := maker.path(Vector2(400, 300), Vector2(1, -1))
	var pebble := _pebble(flight[0])
	pebble.throw(Vector2(1, -1).normalized() * 720.0 * Pebble.THROW_BOOST + Vector2(0, -60))
	await frames(30)
	var off := INF
	for at in flight:
		off = minf(off, at.distance_to(pebble.position))
	pebble.queue_free()
	return off


# ---------------------------------------------------------------- the game

func _challenge() -> void:
	Game.pearls = 0
	await _go(REEF)
	for what in Unlocks.all():
		Game.set_unlocked(what, what in [Abilities.TENTACLE, Abilities.WALL_CLING, Tools.SLASH])
	Game.equip(1, Tools.SLASH)
	_player().global_position = _level_node().get_node("GateToHoops").global_position + Vector2(0, -20.5)
	await frames(10)
	await tap("move_up")
	await frames(60)
	check("the reef's hole leads here", _level_node().scene_file_path == ROOM)
	check("without a score yet", _board() == "Pia 86, Shelby 40, Old Tusk 27, Bo 8, You –")

	await _talk(1)
	check("saying no is fine", _level().mode == HoopRoom.Mode.NONE)
	await _talk(0)
	check("saying yes starts the challenge", _level().mode == HoopRoom.Mode.CHALLENGE and _level()._counter.visible)
	await frames(50)
	var first := _level().hoop
	check("one hoop appears", first != null and first.visible and _awake() == 1)

	# --- the first one with real key presses, from where you'd stand
	await _fetch(_level().get_node("Nest1"))
	Input.action_press("move_right")
	await frames(8)
	await tap("arm_1")
	Input.action_release("move_right")
	await frames(40)
	check("a real throw gets the first one", _level().hits == 1 and _level().row == 1)
	await frames(30)
	check("...and the next one appears somewhere else", _awake() == 1 and _level().hoop != first and _level().hoop.position.distance_to(first.position) > 100.0)

	var time := _level().hoop.time_left
	await _miss()
	var lost := time - _level().hoop.time_left
	check("a miss ends the row and costs time (%.1f s)" % lost, _level().row == 0 and _level().chances == 3 and _level().hits == 1 and lost > HoopRoom.MISS_COSTS)
	for i in 3:
		await _hit()
	check("three in a row pays (%d)" % Game.pearls, _level().row == 3 and Game.pearls == _level().pay_for_row)
	await _let_close()
	await frames(60)
	check("one that closes costs a chance, and comes again", _level().chances == 2 and _level().hits == 4 and _level().hoop == _level()._challenge[4])
	for spot: String in ["Npc", "SaveHoops", "GateToReef"]:
		_player().global_position = _level().get_node(spot).global_position + Vector2(0, -20.5)
		await frames(10)
		await tap("move_up")
		await frames(40)
		check("%s: does nothing while you play" % spot, _level() != null and _dialog() == null and not get_tree().paused
			and not (_level().get_node(spot) as Spot)._prompt.visible and Game.rest_level == "")
	var before := Game.pearls
	for i in _level().chances:
		await _let_close()
	check("losing still pays for trying", _level().mode == HoopRoom.Mode.NONE and Game.pearls == before + _level().pay_for_trying and _awake() == 0)
	check("...and everything works again", _level().npc.on and _level().get_node("SaveHoops").on and not (_level().get_node("GateToReef") as Gate).shut)

	_level().start(HoopRoom.Mode.CHALLENGE)
	before = Game.pearls
	for i in 3:
		await _let_close()
	check("three closed: over, and no pay without a throw", _level().mode == HoopRoom.Mode.NONE and Game.pearls == before)

	_level().start(HoopRoom.Mode.CHALLENGE)
	_level()._threw = true
	for i in 20:
		await _hit()
	var rows := _level().pay_for_row * (1 + 2 + 3 + 4 + 5 + 5)
	check("all twenty: the prize (%d pearls)" % (Game.pearls - before), _level().mode == HoopRoom.Mode.NONE and Game.recall(&"hoops_won", false)
		and Game.pearls - before == rows + _level().pay_for_trying + _level().first_prize)
	check("...and the pearls show", _level().hud._pearls.visible and _level().hud._pearls.text == str(Game.pearls))


func _points() -> void:
	await _talk(0)
	check("after winning you can play for points", _level().mode == HoopRoom.Mode.POINTS)
	check("...with Shelby to beat", "Shelby: 40" in _level()._counter.text)
	var places := {}
	for i in 17:
		await until(func() -> bool: return _level().hoop != null)
		places[_level().hoop.position] = true
		await _hit()
	check("...as long as you like, each somewhere else", _level().hits == 17 and places.size() == 17)
	for i in 3:
		await _let_close()
	check("your score goes on the board (%s)" % _board(), _board() == "Pia 86, Shelby 40, Old Tusk 27, You 17, Bo 8")
	await frames(70)
	check("the used ones are gone", get_tree().get_nodes_in_group("hoops").size() == 20)
	_level().start(HoopRoom.Mode.POINTS)
	await _hit()
	_level()._finish(false)
	check("a worse one doesn't change it", Game.recall(&"hoop_record", 0) == 17)

	# --- saved like everything else
	Game._real_game = true
	var pearls := Game.pearls
	_player().global_position = _level_node().get_node("SaveHoops").global_position + Vector2(0, -20.5)
	await frames(10)
	await tap("move_up")
	await frames(5)
	Game.to_title()
	await frames(60)
	Game.new_game()
	await frames(60)
	check("a new game starts without pearls or scores", Game.pearls == 0 and Game.recall(&"hoop_record", 0) == 0 and not _hud().visible)
	Game.continue_game()
	await frames(60)
	check("continuing brings them back", Game.pearls == pearls and _board().contains("You 17") and Game.recall(&"hoops_won", false))
	Game._real_game = false


func _secret() -> void:
	check("the wall is shut", not _level().secret_door.open and _level().secret_cover.visible and not _level().treasure.on)
	_level().start(HoopRoom.Mode.POINTS)
	await _skip_to(40)
	var pearls := Game.pearls
	check("as many as Shelby isn't enough", "Shelby" in _level()._counter.text)
	await _hit()
	check("one more pays, and Pia's next (+%d)" % (Game.pearls - pearls), Game.pearls - pearls == _level().first_prize and "Pia: 86" in _level()._counter.text)
	_level()._finish(false)
	await _talk(2)
	check("beating Shelby isn't about Pia yet", not Game.recall(&"heard_about_pia", false))

	_level().start(HoopRoom.Mode.POINTS)
	await _skip_to(86)
	pearls = Game.pearls
	await _hit()
	check("beating Pia pays too, and there's nobody left", Game.pearls - pearls == _level().first_prize and not "Pia" in _level()._counter.text)
	await _skip_to(99)
	check("99 isn't a hundred", not _level().secret_door.open and not Achievements.has(Achievements.HUNDRED_HOOPS))
	Game._real_game = true
	await _hit()
	Game._real_game = false
	check("the achievement shows", _level().hud.find_children("Achievement", "PanelContainer", true, false).size() == 1)
	await frames(60)
	check("a hundred in one go opens the wall", _level().secret_door.open and _level().secret_cover.modulate.a < 0.01)
	Achievements.forget()
	check("...and the achievement is kept for good", Achievements.has(Achievements.HUNDRED_HOOPS))
	_level()._finish(false)
	check("you're on top of the board", _board().begins_with("You 100, Pia 86"))
	_player().global_position = _level().npc.global_position + Vector2(20, -20.5)
	await frames(10)
	await tap("move_up")
	check("Shelby has something to say about Pia", _dialog() != null and "Pia" in _dialog()._text.text and Game.recall(&"heard_about_pia", false))
	for i in 80:
		if _dialog() != null and _dialog()._answers.visible:
			break
		await _menu_tap("jump")
	check("...and then you can play again", _dialog() != null and _dialog()._answers.get_child_count() == 3)
	await _menu_tap("move_up")
	await _menu_tap("jump")
	await frames(10)
	await _go(ROOM)
	check("...and it stays open", _level().secret_door.open and not _level().secret_cover.visible)
	_player().global_position = Vector2(1000, FLOOR)
	await frames(10)
	await hold("move_right", 45)
	await frames(10)
	var before := Game.pearls
	await tap("move_up")
	await frames(5)
	check("you can walk in and take what's there (+%d)" % (Game.pearls - before), Game.pearls - before == _level().secret_prize)
	await _go(ROOM)
	check("...once", not _level().treasure.visible and not _level().treasure.on)


# ---------------------------------------------------------------- helpers

## Something goes right through the hoop that's there now.
func _hit() -> void:
	await until(func() -> bool: return _level().hoop != null)
	await frames(3)
	var hoop := _level().hoop
	var before := _level().hits
	var along := hoop.global_transform.x.normalized()
	for attempt in 6:
		var pebble := _pebble(hoop.global_position - along * 40.0)
		pebble.throw(along * 720.0)
		await frames(12)
		pebble.queue_free()
		if _level().hits > before:
			return
	print("  (couldn't hit %s)" % hoop.name)


## As if you'd hit this many already.
func _skip_to(count: int) -> void:
	await until(func() -> bool: return _level().hoop != null)
	_level().hits = count
	_level().row = 0
	_level()._update_counter()


func _let_close() -> void:
	await until(func() -> bool: return _level().hoop != null)
	_level().hoop.time_left = 0.01
	await frames(5)


func _miss() -> void:
	await until(func() -> bool: return _level().hoop != null)
	var pebble := _pebble(Vector2(960, 600))
	pebble.throw(Vector2(400, 300))
	await until(func() -> bool: return not pebble.is_flying(), 200)
	await frames(3)
	pebble.queue_free()


## Walk up to Shelby, press up, click through and pick this answer.
func _talk(answer: int) -> void:
	_player().global_position = _level().npc.global_position + Vector2(20, -20.5)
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


func _dialog() -> Dialog:
	for thing in _level_node().get_children():
		if thing is Dialog and not thing.is_queued_for_deletion():
			return thing
	return null


func _menu_tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame
	await get_tree().process_frame


func _fetch(nest: PebbleNest) -> void:
	for attempt in 5:
		await until(func() -> bool: return _near(nest).size() >= 1, 200)
		_player().global_position = nest.global_position + Vector2(-45, -20.5)
		await hold("move_right", 1)
		await frames(8)
		await tap("arm_1")
		if await until(func() -> bool: return _player().grabbed_by(0) is Pebble, 40):
			await frames(20)
			return


func _near(nest: PebbleNest) -> Array:
	return nest._grown.filter(func(p: Variant) -> bool:
		return is_instance_valid(p) and not p.is_held() and p.global_position.distance_to(nest.global_position) < PebbleNest.NEAR)


func _awake() -> int:
	return get_tree().get_nodes_in_group("hoops").filter(func(h: Hoop) -> bool: return h.awake).size()


func _board() -> String:
	var texts: Array[String] = []
	var labels := _level().board._lines.get_children().filter(func(l: Node) -> bool: return not l.is_queued_for_deletion())
	for i in range(0, labels.size(), 2):
		texts.append("%s %s" % [labels[i].text, labels[i + 1].text])
	return ", ".join(texts)


func _hud() -> Label:
	return (_level_node() as Level).hud._pearls


func _hoop(at: Vector2) -> Hoop:
	var hoop := (load("res://world/hoop.tscn") as PackedScene).instantiate() as Hoop
	hoop.position = at
	hoop.opens = &"test"
	_level().add_child(hoop)
	return hoop


func _pebble(at: Vector2) -> Pebble:
	var pebble := (load("res://world/pebble.tscn") as PackedScene).instantiate() as Pebble
	pebble.position = at
	_level().add_child(pebble)
	return pebble


func _go(scene: String) -> void:
	get_tree().change_scene_to_file(scene)
	await get_tree().scene_changed
	await frames(20)


func _level_node() -> Node:
	return get_tree().current_scene


func _level() -> HoopRoom:
	return _level_node() as HoopRoom


func _player() -> Player:
	return _level_node().get_node("Player")
