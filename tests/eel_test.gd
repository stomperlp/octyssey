extends TestCase
## Checks the eel boss and its arena. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/eel_test.tscn
## or only some parts of it (they don't depend on each other): ... -- hunting rocks

const FLOOR_Y := 512.0

var level: BossArena
var player: Player
var eel: Eel


func _ready() -> void:
	var parts: Array[Callable] = [_arena, _hunting, _attacks, _holes, _contact, _tentacles, _angry, _rocks, _fish, _inside, _ending]
	var only := OS.get_cmdline_user_args()
	for part in parts:
		if only.is_empty() or part.get_method().trim_prefix("_") in only:
			seed(1)
			await part.call()
	finish()


func _arena() -> void:
	await _fresh(false)
	# --- the arena
	var screen := get_viewport().get_visible_rect().size / player.camera.zoom
	check("the arena is exactly one screen (%s)" % level.terrain.get_bounds().size, level.terrain.get_bounds().size.is_equal_approx(screen))
	check("184 health, a head, three body pieces and a tail", eel.max_health == 184 and eel.parts().size() == 5)
	check("holes in both walls and in the background", [Vector2.RIGHT, Vector2.LEFT, Vector2.ZERO].all(func(way: Vector2) -> bool:
		return eel._holes.filter(func(h: Hole) -> bool: return h.out == way).size() >= 2))
	check("none of the background ones is blocked", eel._holes.all(func(h: Hole) -> bool: return not eel._grid.is_point_solid(Vector2i((h.mouth() / 32.0).floor()))))
	await frames(120)
	check("it sleeps while you stay at the door, which is open", eel.state == Eel.State.ASLEEP and not level.gate.shut)
	player.global_position.x -= 130.0
	await frames(3)
	check("step away: it wakes up and the door shuts", eel.state != Eel.State.ASLEEP and level.gate.shut)
	await until(func() -> bool: return eel.hole != null and eel.hole.warning)
	check("eyes light up in a hole first", eel.hole._eyes.visible and not eel.visible)
	await until(func() -> bool: return eel.state == Eel.State.STALK)
	check("then it comes out of that hole", eel.head.global_position.distance_to(eel.hole.global_position) < 120.0)

	# --- stalking: everything behind the head follows it
	player.max_health = 999
	player.health = 999
	eel._rest_t = 99.0
	var been: Array[Vector2] = []
	var worst := 0.0
	var fastest := 0.0
	var inside := 0
	var distances := 0.0
	for i in 500:
		var before := eel.head.global_position
		player._invuln_t = 1.0
		player.global_position = Vector2(512, FLOOR_Y - 21)
		await get_tree().physics_frame
		been.append(eel.head.global_position)
		fastest = maxf(fastest, before.distance_to(eel.head.global_position) * 60.0)
		if i > 120:
			distances += eel.head.global_position.distance_to(player.global_position) / 379.0
			for part in eel.parts():
				worst = maxf(worst, _closest(been, part.global_position))
			if eel._grid.is_point_solid(Vector2i((eel.head.global_position / 32.0).floor())):
				inside += 1
	check("the pieces follow the path the head took (at most %.1f px off it)" % worst, worst < 6.0)
	check("it moves at a steady pace (%.0f px/s)" % fastest, fastest < eel.stalk_speed * 1.05)
	check("...stays out of the walls and blocks (%d frames inside)" % inside, inside == 0)
	check("...and circles you at a distance (%.0f px)" % distances, distances > 170.0 and distances < 330.0)


func _hunting() -> void:
	# --- waiting for the moment
	for moment: String in ["nothing", "healing", "falling", "a swing"]:
		await _fresh(true)
		_put(Vector2(300, 300), Vector2.RIGHT)
		player.health = 2
		player.global_position = Vector2(560, FLOOR_Y - 21)
		eel._rest_t = 0.0
		await frames(2)
		if moment == "healing":
			Input.action_press("heal")
		elif moment == "falling":
			player.global_position.y = 330.0
		elif moment == "a swing":
			Input.action_press("arm_2")
		var struck := await until(func() -> bool: return eel.state == Eel.State.WINDUP, 40)
		Input.action_release("heal")
		Input.action_release("arm_2")
		check("%s: it %s" % ["while you just stand there" if moment == "nothing" else "you're exposed (%s)" % moment, "bides its time" if moment == "nothing" else "strikes at once"],
			struck == (moment != "nothing"))
		if moment == "nothing":
			check("...but not forever", await until(func() -> bool: return eel.state == Eel.State.WINDUP, 300))


func _attacks() -> void:
	# --- which attack
	for near: bool in [false, true]:
		await _fresh(true)
		_put(Vector2(300, 495), Vector2.RIGHT)
		player.global_position = Vector2(390 if near else 560, FLOOR_Y - 21)
		eel._rest_t = 0.0
		eel._patience_t = 0.0
		await until(func() -> bool: return eel.state == Eel.State.WINDUP)
		check("%s: it %s" % ["up close" if near else "from a distance", "snaps" if near else "dashes"],
			eel.attack == (Eel.Attack.SNAP if near else Eel.Attack.DASH))
		var hp := player.health
		await until(func() -> bool: return eel.state == Eel.State.STRIKE)
		check("...harmless while it winds up", player.health == hp)
		await until(func() -> bool: return eel.state != Eel.State.STRIKE)
		var cost := eel.attack_damage if near else eel.dash_damage
		check("...standing still costs %d (%d)" % [cost, hp - player.health], hp - player.health == cost)

	# --- the dash bends towards you, and a wall doesn't stun it
	await _fresh(true)
	player.max_health = 999
	player.health = 999
	_put(Vector2(200, 330), Vector2.RIGHT)
	player.global_position = Vector2(600, FLOOR_Y - 21)
	eel.attack = Eel.Attack.DASH
	eel._heading = 0.0
	eel._enter(Eel.State.STRIKE, 9.0)
	await frames(20)
	check("a dash bends towards you a little (%.0f degrees)" % rad_to_deg(eel._heading), eel._heading > 0.05 and eel._heading < 0.5)
	player._invuln_t = 9.0
	player.global_position = Vector2(300, FLOOR_Y - 21)
	_put(Vector2(860, 300), Vector2.RIGHT)
	eel.attack = Eel.Attack.DASH
	eel._enter(Eel.State.STRIKE, 9.0)
	await until(func() -> bool: return eel.state != Eel.State.STRIKE)
	check("running into a wall doesn't stun it", eel.head.global_position.x > 920.0 and eel.state == Eel.State.STALK)


func _holes() -> void:
	# --- three attacks, then it hides, and comes out of another hole near you
	await _fresh(true)
	player.max_health = 999
	player.health = 999
	_put(Vector2(300, 495), Vector2.RIGHT)
	for round_nr in 4:
		eel.attacks_started = 0
		await until(func() -> bool: return eel.state == Eel.State.HIDDEN, 3000)
		check("round %d: three attacks (%d), then it hides" % [round_nr + 1, eel.attacks_started], eel.attacks_started == 3 and not eel.visible)
		player.global_position = Vector2([250, 512, 800, 512][round_nr], FLOOR_Y - 21)
		await until(func() -> bool: return eel.state == Eel.State.POKE)
		check("...bites out of a hole", eel.state == Eel.State.POKE)
		var last := eel.hole
		await until(func() -> bool: return eel.state == Eel.State.LURK and eel.attack == Eel.Attack.NONE)
		var closer := eel._holes.filter(func(h: Hole) -> bool:
			return h.global_position.distance_to(player.global_position) < eel.hole.global_position.distance_to(player.global_position)).size()
		check("...and comes out of another one near you (number %d)" % (closer + 1), eel.hole != last and closer <= 3)
		await until(func() -> bool: return eel.state == Eel.State.EMERGING)

	# --- bites out of holes
	for near: bool in [true, false]:
		await _fresh(true)
		player.global_position = Vector2(400 if near else 250, FLOOR_Y - 21)
		await frames(2)
		eel._hide()
		await until(func() -> bool: return eel.state == Eel.State.LURK)
		var warned := 0
		while eel.state == Eel.State.LURK:
			warned += 1
			await frames(1)
		await frames(18)
		check("standing next to a hole: bitten, %.2f s after the eyes light up" % (warned / 60.0) if near else "well away from the holes: safe",
			player.health == player.max_health - (1 if near else 0))
		if near:
			check("...with just its head out", eel.head.out and not eel.tail.out)

	# --- out of the hole biting, but only if you're near
	for near: bool in [true, false]:
		await _fresh(true)
		await until(func() -> bool: return eel.state == Eel.State.LURK)
		player.global_position = eel.hole.mouth() + (Vector2(0, 90) if near else Vector2(600.0 if eel.hole.global_position.x < 512.0 else -600.0, 0))
		player.velocity = Vector2.ZERO
		eel._t = 99.0
		await frames(1)
		check("comes out %s if you're %s" % ["biting" if near else "calmly", "near" if near else "far"],
			eel.state == Eel.State.EMERGING and (eel.attack == Eel.Attack.AMBUSH) == near)


func _contact() -> void:
	# --- touching it
	await _fresh(true)
	_put(Vector2(300, 495), Vector2.RIGHT)
	eel._rest_t = 99.0
	player.global_position = Vector2(300, FLOOR_Y - 21)
	await frames(3)
	check("touching it hurts while it moves", player.health == player.max_health - 1)
	await _fresh(true)
	_put(Vector2(300, 495), Vector2.RIGHT)
	eel._rest(1.0)
	player.global_position = Vector2(300, FLOOR_Y - 21)
	await frames(20)
	check("...but not while it's worn out", player.health == player.max_health)

	# --- hitting it
	player.global_position = Vector2(236, FLOOR_Y - 21)
	player.facing = 1
	var before_hp := eel.health
	await tap("arm_2")
	await frames(12)
	check("a slash that touches several pieces counts once (-%d)" % (before_hp - eel.health), before_hp - eel.health == player.attack_damage)
	eel._rest(5.0)
	for i in eel.hits_per_opening:
		eel._hit_t = 0.0
		eel.take_damage(4)
	check("after %d hits it's about to thrash loose" % eel.hits_per_opening, eel._length < 1.0)
	await until(func() -> bool: return eel.state != Eel.State.RECOVER, 60)
	eel._hit_t = 0.0
	before_hp = eel.health
	eel.take_damage(4)
	check("hits count outside of openings too (-%d)" % (before_hp - eel.health), before_hp - eel.health == roundi(4 * eel.guard))


func _tentacles() -> void:
	# --- tentacles
	await _fresh(true)
	_put(Vector2(300, 200), Vector2.RIGHT)
	eel._rest(9.0)
	player.global_position = eel.head.global_position + Vector2(80, 0)
	player.facing = -1
	await frames(4)
	check("the head can be grabbed", player.marker.grab_target == eel.head)
	await tap("arm_3")
	await until(func() -> bool: return player.health < player.max_health, 60)
	check("...which pulls you into its mouth", player.health == player.max_health - 1 and player.global_position.distance_to(eel.head.global_position) < 75.0)
	await _fresh(true)
	_put(Vector2(600, 180), Vector2.RIGHT)
	eel._rest_t = 99.0
	await frames(2)
	player.global_position = eel.tail.global_position + Vector2(-75, 0)
	player.facing = 1
	await frames(3)
	check("so can the tail", player.marker.grab_target == eel.tail)
	await tap("arm_3")
	await until(func() -> bool: return player.is_riding(eel.tail) and player.tentacles.latch_arrived, 60)
	var start := player.global_position
	await frames(70)
	check("...and it drags you along (%.0f px)" % player.global_position.distance_to(start), player.is_riding(eel.tail) and player.global_position.distance_to(start) > 70.0)
	check("...unhurt", player.health == player.max_health)
	var before_hp := eel.health
	await tap("arm_2")
	await frames(12)
	check("...and you can slash away at it", eel.health < before_hp and player.is_riding(eel.tail))
	await until(func() -> bool: return player.state != Player.State.LATCH, 300)
	check("...until you come off", player.state != Player.State.LATCH)
	await _fresh(true)
	_put(Vector2(600, 180), Vector2.RIGHT)
	eel._rest(9.0)
	await frames(2)
	player.global_position = eel.parts()[2].global_position + Vector2(0, 70)
	Input.action_press("move_up")
	await tap("arm_3")
	await frames(15)
	Input.action_release("move_up")
	check("tentacles slide off its body", player.state != Player.State.LATCH and player.health == player.max_health)
	# What the overlay shows
	var overlay: HitboxDebug = level.find_children("*", "HitboxDebug", true, false)[0]
	var red := func() -> int: return overlay.live().filter(func(h: Hitbox) -> bool: return h.kind == Hitbox.Kind.HURTS_YOU).size()
	check("worn out, the overlay shows nothing red", red.call() == 0)
	_put(Vector2(600, 180), Vector2.RIGHT)
	player.global_position = Vector2(100, FLOOR_Y - 21)
	await frames(2)
	check("swimming, it shows every piece (%d)" % red.call(), red.call() == eel.parts().size())
	eel.attack = Eel.Attack.SNAP
	eel._enter(Eel.State.STRIKE, 0.2)
	await frames(2)
	check("...and its bite", red.call() == eel.parts().size() + 1)


func _angry() -> void:
	# --- the shield
	await _fresh(true)
	_put(Vector2(560, 495), Vector2.LEFT)
	player.global_position = Vector2(300, FLOOR_Y - 21)
	player.facing = 1
	eel._rest_t = 0.0
	eel._patience_t = 0.0
	await until(func() -> bool: return eel.state == Eel.State.WINDUP)
	Input.action_press("arm_1")
	await until(func() -> bool: return eel.state == Eel.State.RECOVER)
	Input.action_release("arm_1")
	check("the shield stops a dash and dazes it", player.health == player.max_health and eel._crashed)
	check("...for %.0f ink" % (player.max_ink - player.ink), is_equal_approx(player.max_ink - player.ink, player.shield_ink_cost * eel.dash_damage))

	# --- half health
	await _fresh(true)
	player.max_health = 999
	player.health = 999
	_put(Vector2(300, 495), Vector2.RIGHT)
	eel._rest(1.0)
	eel.health = 94
	eel.take_damage(4)
	check("at half health it gets angry and faster (x%.2f)" % eel.tempo(), eel.angry and eel.tempo() > 1.1)
	await until(func() -> bool: return eel.state == Eel.State.SLAP)
	var wall := minf(absf(eel.head.global_position.x - 64.0), absf(eel.head.global_position.x - 960.0))
	check("...goes to a wall (%.0f px from it)" % wall, eel.state == Eel.State.SLAP and wall < 40.0)
	await until(func() -> bool: return not _falling().is_empty())
	check("...and its slap brings down rocks (%d)" % _falling().size(), _falling().size() >= 4)
	check("one of them right above you", _falling().any(func(r: Node2D) -> bool: return absf(r.global_position.x - player.global_position.x) < 20.0))

	await until(func() -> bool: return eel.state == Eel.State.HIDDEN, 3000)
	check("...and it slaps again next round", eel.state == Eel.State.HIDDEN and await until(func() -> bool: return eel.state == Eel.State.SLAP, 1500))

	eel._follow_ups = 0
	player._invuln_t = 0.0
	player.global_position = Vector2(700, FLOOR_Y - 21)
	_put(Vector2(300, 400), Vector2.RIGHT)
	eel._slap_due = false
	eel._attack(Eel.Attack.DASH, 0.5)
	await frames(10)
	check("angry: it doesn't show where it's aiming", eel.state == Eel.State.WINDUP and not eel._line.visible)
	await until(func() -> bool: return eel.state == Eel.State.STRIKE)
	player.global_position = Vector2(250, FLOOR_Y - 21)  # dodged
	eel._heading = -0.5
	await until(func() -> bool: return eel.state != Eel.State.STRIKE)
	check("angry: a dash that missed is followed by another", eel.state == Eel.State.WINDUP and eel.attack == Eel.Attack.DASH)


func _rocks() -> void:
	# --- rocks
	await _fresh(true)
	eel.set_physics_process(false)
	for sheltered: bool in [false, true]:
		player.health = 5
		player._invuln_t = 0.0
		player.global_position = Vector2(256 if sheltered else 360, FLOOR_Y - 21)
		var rock := (load("res://world/falling_rock.tscn") as PackedScene).instantiate() as FallingRock
		rock.position = Vector2(player.global_position.x, 32)
		level.add_child(rock)
		await frames(30)
		check("a rock warns first", is_instance_valid(rock) and not rock.falling and player.health == 5)
		await until(func() -> bool: return _falling().is_empty(), 200)
		check("under a block you're safe from it" if sheltered else "standing under it hurts", player.health == (5 if sheltered else 4))
	await frames(60)
	var lying := get_tree().get_nodes_in_group("rocks")
	check("the one that didn't hit you stays lying there", lying.size() == 1 and (lying[0] as Rock).linear_velocity.length() < 5.0)
	var boulder := lying[0] as Rock
	boulder.teleport(Vector2(420, FLOOR_Y - 16))
	await frames(5)
	player.global_position = Vector2(350, FLOOR_Y - 21)
	player._invuln_t = 0.0
	player.health = 5
	player.facing = 1
	await frames(2)
	await tap("arm_3")
	await frames(30)
	check("you can pick it up", boulder.is_held())
	eel.health = 184
	_put(Vector2(700, FLOOR_Y - 18), Vector2.LEFT)
	eel._rest(9.0)
	await tap("arm_3")
	await until(_gone.bind(boulder.get_instance_id()), 120)
	check("thrown, it hits hard (-%d) and breaks" % (184 - eel.health), not is_instance_valid(boulder) and eel.health <= 172)
	eel._set_out(false)
	for flat: bool in [true, false]:
		boulder = _rock(Vector2(500, 420))
		await frames(2)
		boulder.throw(Vector2(700, -60) if flat else Vector2(240, -60))
		check("it breaks %s" % ("on a wall" if flat else "even if you just toss it"), await until(_gone.bind(boulder.get_instance_id()), 200))

	# --- kicking them around
	await _fresh(true)
	boulder = _rock(Vector2(420, FLOOR_Y - 15))
	player.global_position = Vector2(560, FLOOR_Y - 21)
	player.max_health = 5
	player.health = 5
	await frames(10)
	check("a rock lying around is harmless", player.health == 5)
	_put(Vector2(330, 495), Vector2.RIGHT)
	eel.set_physics_process(true)
	eel.attack = Eel.Attack.DASH
	eel._enter(Eel.State.STRIKE, 9.0)
	var kicked := await until(func() -> bool: return boulder.linear_velocity.length() > 200.0, 60)
	eel.set_physics_process(false)
	eel._set_out(false)
	check("the eel sends it flying", kicked)
	await until(func() -> bool: return player.health < 5, 90)
	check("...and then it hurts you, and breaks", player.health == 4 and (not is_instance_valid(boulder) or boulder.is_queued_for_deletion()))


	# Slash one back
	player.health = 5
	player._invuln_t = 0.0
	player.slash.cooldown = 0.0
	player.facing = 1
	boulder = _rock(player.global_position + Vector2(48, 0))
	await frames(2)
	boulder.kick(Vector2(-300, -20))
	check("a kicked one is dangerous", boulder.hitboxes().any(func(h: Hitbox) -> bool: return h.kind == Hitbox.Kind.HURTS_YOU))
	boulder.slash_hit(Vector2(500, -60))
	check("...until you slash it: then it's yours", boulder.hitboxes().all(func(h: Hitbox) -> bool: return h.kind == Hitbox.Kind.YOURS))
	boulder.teleport(player.global_position)
	boulder.linear_velocity = Vector2(400, 0)
	await frames(2)
	check("...and doesn't hurt you", player.health == 5)


## They get it some health back, unless you're quicker.
func _fish() -> void:
	await _fresh(true)
	var fish := get_tree().get_nodes_in_group("fish")
	check("there are fish about", fish.size() == 3 and fish.all(func(f: Fish) -> bool: return f.is_about()))
	player.global_position = Vector2(900, FLOOR_Y - 21)
	player._invuln_t = 999.0  # it won't attack
	_put(Vector2(300, 250), Vector2.DOWN)
	eel._hunger_t = 0.0
	await frames(120)
	check("unhurt, it leaves them alone", eel.health == 184 and eel.state != Eel.State.FEED and fish.all(func(f: Fish) -> bool: return f.is_about()))
	eel.health = 100
	eel._hunger_t = 0.0
	check("hurt, it goes after one", await until(func() -> bool: return eel.state == Eel.State.FEED, 30) and eel._prey.hunted)
	var prey := eel._prey
	await until(func() -> bool: return eel.state != Eel.State.FEED, 300)
	check("...and eating it heals it (100 -> %d)" % eel.health, eel.health == 100 + eel.feed_heal and not prey.visible)
	check("...but while it chews it's wide open", eel.is_open() and not eel.touch_hurts())
	eel._hunger_t = 0.0
	await until(func() -> bool: return eel.state == Eel.State.FEED, 200)
	prey = eel._prey
	prey.respawn_time = 1.0
	player.ink = 10.0
	player.swallow(prey)
	await frames(3)
	check("eat it first and the eel gets nothing", eel.state == Eel.State.STALK and eel.health == 100 + eel.feed_heal and player.ink > 20.0)
	eel._hunger_t = 99.0
	check("they come back after a while", await until(prey.is_about, 1200))
	# Something more important comes up
	eel._start_stalk()
	eel.health = 95
	eel._hunger_t = 0.0
	await until(func() -> bool: return eel.state == Eel.State.FEED, 200)
	prey = eel._prey
	eel._hit_t = 0.0
	eel.take_damage(4)
	check("angry, it forgets about the fish, and the fish calms down", eel.state == Eel.State.TO_WALL and not prey.hunted)


## The octopus in the eel's own holes.
func _inside() -> void:
	await _fresh(true)
	eel._hunger_t = 99.0
	_put(Vector2(800, 120), Vector2.LEFT)
	eel._start_stalk()
	player.global_position = Vector2(240, 300)
	await tap("move_up")
	check("you can slip into its holes", player.is_hidden())
	eel._rest_t = 0.0
	eel._patience_t = 0.0
	await frames(40)
	check("...where it can't get at you from outside", eel.state == Eel.State.STALK and player.is_hidden())
	eel._hide()
	eel._set_out(false)
	eel._pokes_left = 0
	player.health = 5
	player._invuln_t = 0.0
	player.squeezing.inside_t = 0.0
	var warned := await until(func() -> bool: return eel.hole != null and eel.hole.warning, 80)
	check("but if it's in there too, it comes for you", warned and eel.hole == player.hole())
	await until(func() -> bool: return not player.is_hidden(), 60)
	check("...and drags you out by its teeth", player.health == 4 and player.visual.visible and player.collision_layer == Player.LAYER_PLAYER)


func _ending() -> void:
	for from_hole: bool in [false, true]:
		await _fresh(true)
		Game.set_unlocked(Abilities.SQUEEZE, false)
		level.gate.shut = true
		var fled: Array[Hole] = []
		eel.defeated.connect(func(h: Hole) -> void: fled.append(h))
		if from_hole:
			eel._pokes_left = 1
			await until(func() -> bool: return eel.state == Eel.State.POKE, 200)
		else:
			_put(Vector2(300, 495), Vector2.RIGHT)
			eel._rest(1.0)
		eel.health = 4
		eel._hit_t = 0.0
		eel.take_damage(4)
		player.global_position = Vector2(300, FLOOR_Y - 21)
		await frames(20)
		check("beaten%s: it can't hurt you any more" % (" on its way out of a hole" if from_hole else ""), eel.is_beaten() and player.health == player.max_health)
		check("...it doesn't die but flees into a hole", await until(func() -> bool: return not fled.is_empty(), 400)
			and fled[0] in eel._holes and is_instance_valid(eel) and eel.parts().all(func(p: EelSegment) -> bool: return not p.out))
		check("...the door opens", not level.gate.shut)
		await frames(70)
		check("...and it leaves something behind", level.reward.visible and level.reward.global_position.distance_to(Vector2(512, 450)) < 2.0)
	player.global_position = Vector2(512, 450)
	await frames(1)
	check("touching it isn't enough", not Game.has(Abilities.SQUEEZE))
	await tap("arm_%d" % (Game.loadout.find(Tools.NONE) + 1))
	await frames(20)
	check("pull it in, and you can squeeze through holes", Game.has(Abilities.SQUEEZE) and not level.reward.visible)


## A new arena. `awake`: the eel is out, and the door doesn't matter.
func _fresh(awake: bool) -> void:
	if level != null:
		level.queue_free()
		await get_tree().process_frame
	Game.forget_fates()
	level = (load("res://levels/eel_den.tscn") as PackedScene).instantiate()
	add_child(level)
	player = level.player
	eel = level.eel
	await frames(10)
	if awake:
		level.set_physics_process(false)
		level.gate.shut = true  # (we press up)
		eel.wake()


## Puts the eel somewhere, stretched out and stalking.
func _put(at: Vector2, facing: Vector2) -> void:
	eel._heading = facing.angle()
	eel._trail = PackedVector2Array([at, at - facing * 300.0])
	eel._sunk = 0.0
	eel._set_out(true)
	eel._start_stalk()
	eel._grace_t = 0.0
	eel._place(0.0)


func _rock(at: Vector2) -> Rock:
	var rock := (load("res://world/rock.tscn") as PackedScene).instantiate() as Rock
	rock.position = at
	level.add_child(rock)
	return rock


func _falling() -> Array:
	return get_tree().get_nodes_in_group("falling_rocks").filter(func(r: Node) -> bool: return not r.is_queued_for_deletion())


func _closest(points: Array[Vector2], to: Vector2) -> float:
	var best := INF
	for p in points:
		best = minf(best, p.distance_to(to))
	return best


func _gone(id: int) -> bool:
	return not is_instance_id_valid(id)
