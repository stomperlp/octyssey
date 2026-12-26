extends TestCase
## Radula at the mouth of the cave: the talk, both fights and every way they can end, what
## she does with her arms, the bag, and what changes if you were out early. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/radula_test.tscn

const MOUTH := "res://levels/cave_mouth.tscn"
const REEF := "res://levels/reef.tscn"
const EXIT := "res://levels/cave_exit.tscn"


func _ready() -> void:
	get_tree().current_scene = null
	Game.new_game()
	await frames(60)
	Game.unlock(Tools.SLASH)
	Game.unlock(Abilities.WALL_CLING)
	await _stopped()
	await _caught()
	await _rocks()
	await _losing()
	await _winning()
	await _calm()
	await _thrown_out()
	await _winning_again()
	await _the_bag()
	await _leaving_her()
	await _killing_her()
	await _from_outside()
	await _quitting()
	await _early()
	finish()


func _stopped() -> void:
	print("  -- she stops you --")
	await _go("GateToTunnel")
	check("you come out next to a save hole", _player().global_position.distance_to(_room().save.global_position) < 130.0)
	check("the way out is shut, the way back isn't", not _room().door_out.open and _room().door_in.open and not _room().gates[0].shut)
	await frames(60)
	check("she waits until you come closer", not get_tree().paused)
	_stand(Vector2(1120, 491))
	check("then she speaks up", await until(func() -> bool: return get_tree().paused, 60))
	await _answer(false)
	check("agree, and nothing happens", _fate() == Radula.Fate.STAYED and not _room().radula.is_fighting() and _room().door_in.open)
	await frames(120)
	check("...and she leaves you alone", not get_tree().paused)
	_room().radula.take_hit(4, Vector2.RIGHT)
	check("she can't be hit like that", _room().radula.mood == Radula.Mood.WAITING)
	_stand(_room().talk.global_position + Vector2(-20, -21))
	await frames(10)
	await tap("move_up")
	check("you can talk to her again", await until(func() -> bool: return get_tree().paused, 30))
	await _answer(true)
	check("disagree, and she fights you", await until(func() -> bool: return _room().radula.mood == Radula.Mood.TEST, 60))
	check("...without hurting you right away, close as you are", _player().health == 1)
	check("the doors shut", not _room().door_in.open and not _room().door_out.open and _room().gates.all(func(g: Gate) -> bool: return g.shut))


func _caught() -> void:
	print("  -- her arms --")
	var her := _room().radula
	var me := _player()
	check("she's bigger and faster than you", her.walk_speed > me.run_speed and Radula.HALF.y * 2.0 > me.body_size.y)
	_stand(Vector2(700, 491))
	_ready_at(900.0)
	her._begin(Radula.Attack.GRAB)
	check("throws two arms", her._arms.filter(func(a: OctoArm) -> bool: return a.busy).size() == 2)
	check("caught: that hurts, and you're stuck", await until(func() -> bool: return me.is_caught(), 120) and me.health == me.max_health - 1)
	Input.action_press("move_left")
	await frames(25)
	Input.action_release("move_left")
	check("...you can't run", me.is_caught() and absf(me.global_position.x - 700.0) < 2.0)
	var before := her.health
	await tap("arm_%d" % (Game.loadout.find(Tools.SLASH) + 1))
	check("a slash cuts you loose", not me.is_caught() and me.health == me.max_health - 1)
	check("...and hurts her", her.health < before and her.state == Radula.State.RECOVER)
	_stand(Vector2(700, 491))
	_ready_at(900.0)
	me._invuln_t = 0.0
	her._begin(Radula.Attack.GRAB)
	await until(func() -> bool: return me.is_caught(), 120)
	check("too slow, and she slams you into the wall", await until(func() -> bool: return not me.is_caught(), 200) and me.health == me.max_health - 2)
	_ready_at(900.0)
	Game.set_unlocked(Tools.SLASH, false)
	_stand(Vector2(700, 491))
	me._invuln_t = 0.0
	her._begin(Radula.Attack.GRAB)
	await until(func() -> bool: return me.is_caught(), 120)
	for i in Player.STRUGGLES:
		await tap("jump")
		await frames(3)
	check("without a slash you can struggle", not me.is_caught())
	Game.unlock(Tools.SLASH)
	me.heal(9)
	_ready_at(900.0)
	_stand(Vector2(700, 491))
	me._invuln_t = 1000.0
	her._begin(Radula.Attack.GRAB)
	check("miss, and both come one after the other", await until(func() -> bool:
		return her._throws.size() == 2 and her._throws.all(func(arm: Dictionary) -> bool: return arm["length"] > 0.0 or arm["back"]), 200))
	her._land()
	await _shows_hits(her)
	check("...then she's open", await until(func() -> bool: return her.state == Radula.State.RECOVER, 120))
	_ready_at(900.0)
	_stand(Vector2(900.0 + 120.0, 491))
	me._invuln_t = 0.0
	her._begin(Radula.Attack.SLAP)
	check("the slap reaches far", await until(func() -> bool: return me.health < me.max_health, 90))


## The overlay has to show exactly what hits (you can't be hurt meanwhile).
func _shows_hits(her: Radula) -> void:
	var overlay: HitboxDebug = _room().find_children("*", "HitboxDebug", true, false)[0]
	var red := func() -> Array[Hitbox]: return overlay.live().filter(func(h: Hitbox) -> bool: return h.kind == Hitbox.Kind.HURTS_YOU)
	for what: Radula.Attack in [Radula.Attack.GRAB, Radula.Attack.SLAP, Radula.Attack.WEB]:
		_ready_at(900.0)
		her._begin(what)
		await frames(5)
		var before: int = red.call().size()
		await until(func() -> bool: return her.state == Radula.State.STRIKE, 200)
		await frames(3)
		var more: int = red.call().size() - before
		check("the overlay shows her %s when it hits, not before (%d)" % [Radula.Attack.keys()[what], more], more == (8 if what == Radula.Attack.WEB else 1))
	_ready_at(900.0)
	var player := _player()
	_stand(Vector2(900.0 + 60.0, 491))
	her._begin(Radula.Attack.SLAP)
	her._t = 0.0
	check("the slap only hits once her arms get to you", not her._slap_box().touches(player.hurtbox))
	her._t = her.slap_time
	check("...but then it does", her._slap_box().touches(player.hurtbox))
	_stand(Vector2(700, 491))
	var me := _player().global_position
	_ready_at(900.0)
	her.global_position = me + Vector2(150, -21)
	check("an arm through your head hits", her._arm_box(Vector2.LEFT, 200.0).touches(_player().hurtbox))
	her.global_position = me + Vector2(150, -27)
	check("...one just above it doesn't", not her._arm_box(Vector2.LEFT, 200.0).touches(_player().hurtbox))
	_ready_at(900.0)
	her._begin(Radula.Attack.GRAB)
	await until(func() -> bool: return her.state == Radula.State.STRIKE, 200)


func _rocks() -> void:
	print("  -- rocks --")
	var her := _room().radula
	_player()._invuln_t = 1000.0
	_stand(Vector2(450, 491))
	for busy: bool in [false, true]:
		_ready_at(1000.0)
		her._rest_t = 100.0
		her._flee_t = 100.0
		var pebble := (load("res://world/pebble.tscn") as PackedScene).instantiate() as Pebble
		pebble.position = Vector2(800, 460)
		_room().add_child(pebble)
		await frames(2)
		if busy:
			her._recover(3.0)
		var before := her.health
		pebble.throw(Vector2(800, -20))
		var caught := false
		for i in 40:
			await get_tree().physics_frame
			caught = is_instance_valid(pebble) and pebble.is_held()
			if caught or not is_instance_valid(pebble):  # (it breaks when it hits her)
				break
		if busy:
			check("while she's catching her breath, it hits", not caught and her.health < before)
		else:
			check("she catches a rock thrown at her", caught and her.health == before)
			check("...and throws it at you, careful or not", not her.angry and await until(func() -> bool: return her.attack == Radula.Attack.TOSS, 60)
				and await until(func() -> bool: return pebble.is_flying() and pebble.linear_velocity.x < 0.0, 80))
		if is_instance_valid(pebble):
			pebble.queue_free()
		await frames(2)
	await _slash_her_rock()
	her._enter(Radula.State.ROAM)
	var surfaces := {}
	for i in 5400:  # (where she goes is up to chance)
		if i >= 1800 and surfaces.size() >= 2:
			break
		her._rest_t = 100.0
		if i % 300 == 0:
			her._get_away()
		surfaces[her._normal.round()] = true
		check_quietly(_room().arena.grow(-20.0).has_point(her.global_position), "she stays in the room")
		await get_tree().physics_frame
	check("she climbs the walls too", surfaces.size() >= 2)
	_player()._invuln_t = 0.0


## Your slash takes her rock out of the game, whether she holds it or has thrown it.
func _slash_her_rock() -> void:
	var her := _room().radula
	_ready_at(1000.0)
	var pebble := (load("res://world/pebble.tscn") as PackedScene).instantiate() as Pebble
	pebble.position = Vector2(800, 460)
	_room().add_child(pebble)
	await frames(2)
	pebble.throw(Vector2(800, -20))
	await until(func() -> bool: return pebble != null and pebble.is_held(), 40)
	pebble.slash_hit(Vector2(-800, 0))
	await frames(3)
	check("slash the rock out of her grip, and she knows it's gone", her._rock == null and not her._arms[Radula.CATCHER].busy and pebble.linear_velocity.x < -200.0)
	_player()._invuln_t = 0.0
	_ready_at(1000.0)
	pebble.throw(Vector2(-600, 0), her)
	check("the overlay shows the rock she threw", pebble.hitboxes().any(func(h: Hitbox) -> bool: return h.place.origin.is_equal_approx(pebble.global_position)))
	pebble.slash_hit(Vector2(100, 0))
	pebble.teleport(_player().global_position)
	pebble.linear_velocity = Vector2(400, 0)
	await frames(2)
	check("slashed back, it's yours and doesn't hurt you", _player().health == _player().max_health)
	pebble.free()


func _losing() -> void:
	print("  -- losing the first one --")
	_player().heal(9)
	_player().take_damage(99, Vector2.ZERO)
	await _arrived()
	check("you wake up inside the save hole here, though you never rested", _path() == MOUTH and _player().hole() != null
		and _player().global_position.distance_to(_room().save.global_position) < 60.0)
	check("healed", _player().health == _player().max_health)
	await frames(60)
	check("...and stay in there until you move", _player().hole() != null)
	await hold("move_right", 20)
	check("...then you're out", _player().hole() == null)
	check("she's still in the way", _room().radula.mood == Radula.Mood.WAITING and not _room().door_out.open)


func _winning() -> void:
	print("  -- winning --")
	await _start_fight()
	var angry := [false]
	_room().radula.enraged.connect(func() -> void: angry[0] = true)
	await _beat_her()
	check("below half health she got angry", angry[0])
	check("she has something to say", await until(func() -> bool: return get_tree().paused, 240))
	await _read_on()
	check("she lets you out", _fate() == Radula.Fate.LET_GO and _room().door_out.open and not _room().gates[1].shut)


## She stops for you when you come close, and you can talk to her as often as you like.
func _told_to_go() -> void:
	var room := _room()
	var her := room.radula
	var entrance := _player().global_position
	her._goal = her._at
	_stand(Vector2(her.global_position.x - 70.0, 491))
	await until(func() -> bool: return her.is_listening() and room.talk._prompt.visible, 300)
	for i in 2:
		_stand(Vector2(her.global_position.x - 40.0, 491))
		await frames(10)
		await tap("move_up")
		check("won once, you can talk to her: go already (%d)" % (i + 1), await until(func() -> bool: return get_tree().paused, 30) and room._told == i)
		await _read_on()
	check("...and that's all that happens", _fate() == Radula.Fate.LET_GO and her.mood == Radula.Mood.CALM and room.door_out.open)
	_stand(entrance)


func _calm() -> void:
	print("  -- afterwards --")
	var her := _room().radula
	var from := her.global_position
	_player()._invuln_t = 0.0
	_player().heal(9)
	var moved := false
	for i in 600:
		_stand(her.global_position)
		moved = moved or her.global_position.distance_to(from) > 60.0
		check_quietly(her.attack == Radula.Attack.NONE, "she doesn't attack")
		await get_tree().physics_frame
	check("she walks around, and touching her doesn't hurt", moved and _player().health == _player().max_health)
	await _go("GateToTunnel")
	check("still so when you come back", _room().radula.mood == Radula.Mood.CALM and _room().door_out.open)
	await _told_to_go()
	await frames(110)
	_room().radula.take_hit(4, Vector2.RIGHT)
	check("hit her, and she's furious", await until(func() -> bool: return get_tree().paused, 30))
	await _read_on()
	await frames(60)
	check("hit from the entrance, she waits until you come in", _room().radula.mood == Radula.Mood.WAITING and _room().door_in.open)
	_stand(Vector2(600, 491))
	check("...the doors shut again", await until(func() -> bool: return _room().radula.mood == Radula.Mood.FURY, 30) and not _room().door_out.open)


func _thrown_out() -> void:
	print("  -- the second fight --")
	var her := _room().radula
	var seen: Array[Radula.Attack] = []
	var slow := true
	var arms := 0
	_player()._invuln_t = 1000.0
	for i in 60 * 60:
		if her.attack != Radula.Attack.NONE and (seen.is_empty() or her.attack != seen[-1]):
			seen.append(her.attack)
			slow = slow and (her._tempo() < 1.0) == (seen.size() <= Radula.SHOW.size())
		check_quietly(_room().arena.grow(-10.0).has_point(her.global_position), "she stays in the room")
		arms = maxi(arms, her._throws.size())
		if seen.size() > Radula.SHOW.size() + 2:
			break
		await get_tree().physics_frame
	check("she shows each attack once, the ones you know first (%s)" % [seen], seen.slice(0, Radula.SHOW.size()) == Radula.SHOW)
	check("now she grabs with three arms", arms == 3)
	check("...slower than after that, when she mixes them", slow and seen.size() > Radula.SHOW.size() + 2)
	_player()._invuln_t = 0.0
	_player().take_damage(99, Vector2.ZERO)
	await frames(5)
	check("lose, and you're knocked out, not dead", _player().state == Player.State.DOWN and not Game.is_travelling())
	check("she has something to say", await until(func() -> bool: return get_tree().paused, 200))
	await _read_on()
	await _arrived()
	check("she throws you out into the reef, nearly dead", _path() == REEF and _player().health == 1 and _fate() == Radula.Fate.THROWN_OUT)
	await _go("GateToReef")
	check("she's gone after that, and the way is free", _room().radula.mood == Radula.Mood.AWAY and _room().door_in.open and _room().door_out.open and not _room().tentacle.visible)


func _winning_again() -> void:
	print("  -- winning that --")
	await _start_fury()
	await _beat_her()
	check("she lies there, badly hurt", _room().radula.mood == Radula.Mood.BEATEN and _fate() == Radula.Fate.HURT)
	check("one of her arms is off", _room().radula._arms.filter(func(a: OctoArm) -> bool: return a.gone).size() == 1 and _room().tentacle.visible)
	await until(func() -> bool: return get_tree().paused, 200)
	await _read_on()
	check("the doors open", _room().door_out.open and _room().door_in.open)
	check("you don't have it by walking over it", not Keepsakes.has(Keepsakes.RADULAS_TENTACLE))
	_stand(_room().tentacle.global_position + Vector2(-60, -6))
	await frames(20)
	Input.action_press("move_right")
	await tap("arm_%d" % (Game.loadout.find(Tools.NONE) + 1))
	Input.action_release("move_right")
	check("pull it in with a tentacle", await until(func() -> bool: return Keepsakes.has(Keepsakes.RADULAS_TENTACLE), 90))


func _the_bag() -> void:
	print("  -- the bag --")
	Game.earn_pearls(12)
	Game.gain_material(Materials.SCRAP, 2)
	var menu := Game.get_node("GameMenu") as GameMenu
	var bag := menu.bag
	await _menu_tap("bag")
	check("the bag opens and pauses", menu.page_open() == bag and get_tree().paused)
	var names := Belongings.all().map(func(thing: Dictionary) -> String: return thing["name"])
	check("it holds what you own (%s)" % [names], names == ["Pearls", "Scrap metal", "Radula's tentacle"])
	check("...each with a picture", Belongings.all().all(func(thing: Dictionary) -> bool: return ResourceLoader.exists(thing["picture"])))
	bag.slots[2].grab_focus()
	await get_tree().process_frame
	check("...and a few words", bag._title.text == "Radula's tentacle" and bag._text.text != "")
	await _menu_tap("menu")
	await get_tree().process_frame
	var tools := menu.tools
	check("on to the tools", tools.visible and not bag.visible and get_tree().paused)
	await _menu_tap("bag")
	await get_tree().process_frame
	check("and back", bag.visible and not tools.visible)
	await _menu_tap("bag")
	check("closed, the game goes on", menu.page_open() == null and not get_tree().paused)


func _leaving_her() -> void:
	print("  -- leaving her there --")
	check("saving works in here", Game.save_at(_room().save) == OK)
	Game.to_title()
	await frames(60)
	Game.continue_game()
	await _arrived()
	check("it's all still so after loading", _fate() == Radula.Fate.HURT and _room().radula.mood == Radula.Mood.BEATEN and Keepsakes.has(Keepsakes.RADULAS_TENTACLE) and _room().get_node_or_null("Tentacle") == null)
	check("you continue inside the hole", _player().hole() != null)
	await hold("move_right", 20)
	_room().gates[1]._use(_player())
	await _arrived()
	check("leave, and she's against you from now on", _path() == REEF and _fate() == Radula.Fate.GRUDGE)
	await _go("GateToReef")
	check("...and not here any more", _room().radula.mood == Radula.Mood.AWAY)


func _killing_her() -> void:
	print("  -- one hit more --")
	await _start_fury()
	await _beat_her()
	_room().radula.take_hit(4, Vector2.RIGHT)
	check("not by accident, right after the last hit", _fate() == Radula.Fate.HURT)
	await until(func() -> bool: return get_tree().paused, 200)
	await _read_on()
	await frames(100)
	_room().radula.take_hit(4, Vector2.RIGHT)
	check("one more hit kills her", _fate() == Radula.Fate.DEAD and not _room().radula.visible)
	_room().gates[1]._use(_player())
	await _arrived()
	check("...and dead she stays", _fate() == Radula.Fate.DEAD)


func _from_outside() -> void:
	print("  -- from the reef --")
	Game.forget_fates()
	await _go("GateToReef")
	check("coming from the reef you can't get stuck", _room().door_out.open and _room().door_in.open)
	_room().gates[0]._use(_player())
	await _arrived()
	check("the way back leads to the tunnel", _path() == EXIT)


## Quit at the worst moments, and it's all as you'd expect when you go on.
func _quitting() -> void:
	print("  -- quitting --")
	Game.new_game()
	await _arrived()
	var slot := SaveFile.slot
	await _go("GateToTunnel")
	Game.earn_pearls(7)
	await _start_fight()
	check("the fight starts, and it's saved though you never rested", SaveFile.is_taken(slot) and _note() == "Saved")
	Game.earn_pearls(1)
	await _quit_and_go_on()
	check("quit in the middle: you're in the hole right there", _path() == MOUTH and _player().hole() != null
		and _player().hole().global_position.distance_to(_room().save.global_position) < 60.0)
	check("...with what you had when it started", Game.pearls == 7 and _player().health == _player().max_health)
	check("...and she's still in the way", _fate() == Radula.Fate.UNMET and _room().radula.mood == Radula.Mood.WAITING and not _room().door_out.open and not _room().gates[0].shut)

	await hold("move_right", 20)
	await _start_fight()
	_player()._invuln_t = 0.0
	_player().take_damage(99, Vector2.ZERO)
	await _arrived()
	await _quit_and_go_on()
	check("lose, quit without resting: she remembers", _room()._lost_before() and _player().hole() != null)

	await hold("move_right", 20)
	await _start_fight()
	await _beat_her()
	await frames(20)
	check("beaten, but she hasn't said anything yet", not get_tree().paused and not _room().radula.is_fighting())
	await _quit_and_go_on()
	check("...quit now, and you've still won", _fate() == Radula.Fate.LET_GO and _room().radula.mood == Radula.Mood.CALM and _room().door_out.open)

	await _start_fury()
	_player()._invuln_t = 0.0
	_player().take_damage(99, Vector2.ZERO)
	await frames(5)
	check("lose the second one: you're lying there", _player().state == Player.State.DOWN and not get_tree().paused)
	await _quit_and_go_on()
	check("...quit now, and it still happened", _fate() == Radula.Fate.THROWN_OUT and _room().radula.mood == Radula.Mood.AWAY)
	check("...and you're on your feet, with the way free", _player().hole() != null and _player().health == _player().max_health and not _player().spared
		and _room().door_out.open and not _room().gates[1].shut)

	await _start_fury()
	await _beat_her()
	await frames(5)
	await _quit_and_go_on()
	check("win it and quit: her tentacle still lies there", _fate() == Radula.Fate.HURT and _room().radula.mood == Radula.Mood.BEATEN
		and not Keepsakes.has(Keepsakes.RADULAS_TENTACLE) and _room().tentacle.visible and _room().tentacle.reachable)
	Debug.revive_bosses()
	await _arrived()
	check("bosses back (for testing): she doesn't know you any more", _fate() == Radula.Fate.UNMET and not _room()._lost_before())


## Out of the den before most of your siblings: she's a bit faster, and says other things.
func _early() -> void:
	print("  -- out early --")
	Game.new_game()
	await _arrived()
	await _go("GateToTunnel")
	var her := _room().radula
	var usual := her._tempo()
	check("late or not out yet: she's as fast as usual, and says the usual", usual == her.test_quickness and await _first_words() == CaveMouth.LINES_STOP[0])
	await _answer(false)
	Game.new_game()
	await _arrived()
	Game.remember(CaveExit.OUT_EARLY, true)
	await _go("GateToTunnel")
	her = _room().radula
	check("early: she says something else", await _first_words() == CaveMouth.EARLY_STOP[0])
	await _answer(true)
	await until(func() -> bool: return her.is_fighting(), 60)
	check("...and is slightly faster (%.2f times)" % her._tempo(), her._tempo() > usual and her._tempo() <= usual * 1.2)
	her._begin(Radula.Attack.GRAB)
	check("...her attacks too, but they still take a moment", her._windup_time() < her.grab_windup / usual and her._windup_time() > 0.6)
	her._recover(1.0)
	check("...her breaks are as long as ever", her._recover_time() == her.recover_careful)
	her.mood = Radula.Mood.FURY
	check("...but furious she's the same as always", her._tempo() == her.fury_tempo)
	her.mood = Radula.Mood.TEST
	await _beat_her()
	await until(func() -> bool: return get_tree().paused, 240)
	check("beaten, that's different too", _dialog() != null and _dialog()._lines == CaveMouth.EARLY_WON)
	await _read_on()
	check("...and she lets you out just the same", _fate() == Radula.Fate.LET_GO and _room().door_out.open)
	for words: Array in [[CaveMouth.LINES_STAY, CaveMouth.EARLY_STAY], [CaveMouth.LINES_GO, CaveMouth.EARLY_GO], [CaveMouth.LINES_HURT, CaveMouth.EARLY_HURT]]:
		check_quietly(_room()._words(words[0], words[1]) == words[1], "the early words are used")


## Go up to her, and see what she says first.
func _first_words() -> String:
	_stand(Vector2(1120, 491))
	await until(func() -> bool: return get_tree().paused, 60)
	return _dialog()._lines[0] if _dialog() != null else ""


# ---------------------------------------------------------------- helpers

func _quit_and_go_on() -> void:
	Game.to_title()
	await _arrived()
	check("back on the title screen, not paused", _path() == Game.TITLE and not get_tree().paused and Engine.time_scale == 1.0)
	Game.continue_game()
	await _arrived()


func _note() -> String:
	return _room().hud._note.text


func _room() -> CaveMouth:
	return get_tree().current_scene as CaveMouth


func _player() -> Player:
	return (get_tree().current_scene as Level).player


func _path() -> String:
	return get_tree().current_scene.scene_file_path


func _fate() -> int:
	return Game.fate(Radula.RADULA)


## In the middle of the fight, but only doing what she's told. And you're healed.
func _ready_at(x: float) -> void:
	_room().radula.wait_at(x)
	_room().radula.mood = Radula.Mood.TEST
	_room().radula._enter(Radula.State.ROAM)
	_room().radula._rest_t = 100.0
	_room().radula._flee_t = 100.0
	_player().heal(9)
	_player()._invuln_t = 0.0


func _stand(at: Vector2) -> void:
	_player().global_position = at
	_player().velocity = Vector2.ZERO


func _arrived() -> void:
	await until(func() -> bool: return Game.is_travelling(), 60)
	await until(func() -> bool: return not Game.is_travelling())
	await frames(30)


func _go(gate: String) -> void:
	Game.travel(MOUTH, gate, _player())
	await _arrived()


## Reads everything there is to read; whether she then has more to say or not.
func _read_on() -> void:
	for i in 40:
		if not get_tree().paused:
			await frames(4)
			if not get_tree().paused:
				return
		await _menu_tap("jump")
		await frames(4)


## Goes on to the question, picks an answer (fighting is the first one) and reads the rest.
func _answer(fight: bool) -> void:
	await until_menu(func() -> bool: return _dialog() != null and _dialog()._answers.visible)
	if not fight:
		await _menu_tap("move_down")
	await _menu_tap("jump")
	for i in 6:
		await get_tree().process_frame
	await _read_on()


func until_menu(done: Callable) -> void:
	for i in 60:
		if done.call():
			return
		await _menu_tap("jump")


func _dialog() -> Dialog:
	for thing in _room().get_children():
		if thing is Dialog and not thing.is_queued_for_deletion():
			return thing
	return null


func _menu_tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame


func _start_fight() -> void:
	_stand(Vector2(1120, 491))
	check("she stops you again, without a long talk", await until(func() -> bool: return get_tree().paused, 60))
	await _answer(true)
	await until(func() -> bool: return _room().radula.is_fighting(), 60)


func _start_fury() -> void:
	Game.set_fate(Radula.RADULA, Radula.Fate.LET_GO)
	await _go("GateToTunnel")
	await frames(110)
	_room().radula.take_hit(4, Vector2.RIGHT)
	await until(func() -> bool: return get_tree().paused, 30)
	await _read_on()
	_stand(Vector2(600, 491))
	await until(func() -> bool: return _room().radula.is_fighting(), 60)


func _beat_her() -> void:
	_player()._invuln_t = 1000.0
	for i in 200:
		if not _room().radula.is_fighting():
			break
		_room().radula.take_hit(20, Vector2.RIGHT)
		await frames(10)


var _said := {}


## Only says something if it's wrong.
func check_quietly(ok: bool, what: String) -> void:
	if not ok and not _said.has(what):
		_said[what] = true
		check(what, false)
