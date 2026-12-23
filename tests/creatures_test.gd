extends TestCase
## Checks the enemies with ways of their own (the rock thrower, the urchin, the sea slug and
## the jellyfish), pebbles breaking and growing back, and what enemies leave behind. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/creatures_test.tscn

const FLOOR := 480.0
const FOES := "res://enemies/"
const NO_PEARLS := ["guppy", "mite", "crawler", "waddler", "slug", "jelly"]
const WITH_PEARLS := ["brute", "shellback", "leviathan", "snapper", "lancer", "puffer", "thrower", "urchin"]

var level: Level
var player: Player


func _ready() -> void:
	get_tree().current_scene = null
	level = (load("res://levels/combat_room.tscn") as PackedScene).instantiate()
	add_child(level)
	await frames(5)
	player = level.player
	for thing in level.get_children():
		if thing is Crawler or thing is Snack:
			thing.free()
		elif thing is Spot:
			(thing as Spot).on = false
	Game.unlock_everything()
	Game.equip(1, Tools.SLASH)
	Game.equip(0, Tools.SHIELD)
	await _pebbles()
	await _thrower()
	await _urchin()
	await _slug()
	await _jelly()
	await _what_they_drop()
	finish()


# ---------------------------------------------------------------- pebbles

func _pebbles() -> void:
	print("  -- pebbles --")
	await _stand(600.0)
	var foe := _foe("crawler", 900.0)
	foe.speed = 0.0
	var pebble := _pebble(Vector2(800, 460))
	pebble._home = Vector2(700, 470)  # as if it had been placed there
	await frames(30)
	pebble.throw(Vector2(700, -20))
	await frames(20)
	check("a thrown pebble hurts what it hits (%d of %d)" % [foe.health, foe.max_health], foe.health == foe.max_health - 2)
	check("...and breaks", not is_instance_valid(pebble))
	await frames(int(Pebble.GROW_BACK_TIME * 60.0) - 40)
	check("not back yet", _all("Pebble").is_empty())
	await frames(60)
	check("after a while there's a new one where it was", _all("Pebble").size() == 1 and absf(_all("Pebble")[0].position.x - 700.0) < 5.0)
	_all("Pebble")[0].free()
	var other := _pebble(Vector2(800, 460))
	await frames(30)
	other.linear_velocity = Vector2(150, 0)
	await frames(60)
	check("one that only rolls into it doesn't", is_instance_valid(other) and foe.health == foe.max_health - 2)
	other.teleport(Vector2(1200, 460))
	other.throw(Vector2(900, 0))
	await frames(80)
	check("nor one that hits nothing", is_instance_valid(other))
	other.free()
	foe.free()


# ---------------------------------------------------------------- the rock thrower

func _thrower() -> void:
	print("  -- rock thrower --")
	for distance: float in [150.0, 200.0, 260.0]:
		await _stand(600.0)
		var crab := _foe("thrower", 600.0 + distance) as Thrower
		var hit := await until(func() -> bool: return player.health < player.max_health, 240)
		check("from %d px away it hits you if you just stand there" % distance, hit and crab.attacks_started == 1)
		check("...and that pebble breaks", _all("Pebble").is_empty())
		crab.free()
	await _stand(600.0)
	var crab := _foe("thrower", 820.0) as Thrower
	await until(func() -> bool: return crab.phase == Attacker.Phase.STRIKE, 240)
	var pebble: Pebble = await _first_pebble()
	check("the overlay shows its pebble in red", pebble.hitboxes().size() == 1 and pebble.hitboxes()[0].kind == Hitbox.Kind.HURTS_YOU)
	player.global_position.y -= 120.0  # jump
	player.velocity = Vector2(0, -100)
	await frames(50)
	check("jump, and it misses", player.health == player.max_health)
	check("the pebble stays for you to use", is_instance_valid(pebble) and not pebble.is_flying() and pebble.hitboxes().is_empty())
	for i in 5:
		await until(func() -> bool: return crab.phase == Attacker.Phase.STRIKE, 300)
		player.global_position.y = 300.0
		player.velocity = Vector2.ZERO
		player._invuln_t = 2.0
		await until(func() -> bool: return crab.phase == Attacker.Phase.READY, 300)
	check("they don't pile up (%d)" % _all("Pebble").size(), _all("Pebble").size() <= Thrower.MOST_PEBBLES)
	crab.free()
	await _clear()

	await _stand(600.0)
	crab = _foe("thrower", 800.0) as Thrower
	await until(func() -> bool: return crab.phase == Attacker.Phase.STRIKE, 240)
	pebble = await _first_pebble()
	await until(func() -> bool: return pebble.global_position.x - player.global_position.x < 75.0, 60)
	await tap("arm_2")
	await frames(30)
	check("slash it back: it's hurt and you aren't (%d of %d)" % [crab.health, crab.max_health], crab.health == crab.max_health - Thrower.RETURNED_DAMAGE and player.health == player.max_health)
	crab.free()
	await _clear()

	await _stand(600.0)
	crab = _foe("thrower", 800.0) as Thrower
	await until(func() -> bool: return crab.phase == Attacker.Phase.STRIKE, 240)
	pebble = await _first_pebble()
	await until(func() -> bool: return pebble.global_position.x - player.global_position.x < 140.0, 60)
	await tap("arm_3")
	await frames(20)
	check("or catch it with a tentacle", player.grabbed_by(2) is Pebble and player.health == player.max_health)
	crab.free()
	player.tentacles.cancel()
	await _clear()

	await _stand(600.0)
	crab = _foe("thrower", 760.0) as Thrower
	Input.action_press("arm_1")
	await until(func() -> bool: return crab.phase == Attacker.Phase.STRIKE, 240)
	await frames(40)
	Input.action_release("arm_1")
	check("the shield stops it, and it breaks", player.health == player.max_health and _all("Pebble").is_empty() and player.ink < player.max_ink)
	await _stand(600.0)
	crab.global_position.x = 660.0
	var before := crab.global_position.x
	await frames(60)
	check("get close and it backs away", crab.global_position.x > before + 10.0)
	crab.free()
	await _clear()


func _first_pebble() -> Pebble:
	await until(func() -> bool: return not _all("Pebble").is_empty(), 60)
	return _all("Pebble")[-1] as Pebble


# ---------------------------------------------------------------- the urchin

func _urchin() -> void:
	print("  -- urchin --")
	await _stand(600.0)
	var ball := _foe("urchin", 850.0) as Urchin
	await frames(15)
	check("it bristles before it comes", ball._hunting and absf(ball.velocity.x) < 20.0)
	var hit := await until(func() -> bool: return player.health < player.max_health, 240)
	check("then it rolls into you", hit)
	ball.free()

	await _stand(600.0)
	ball = _foe("urchin", 850.0) as Urchin
	await until(func() -> bool: return ball.global_position.x - player.global_position.x < 95.0, 240)
	Input.action_press("jump")
	await until(func() -> bool: return ball.global_position.x < player.global_position.x - 40.0, 90)
	Input.action_release("jump")
	check("you can jump over it", player.health == player.max_health and ball.global_position.x < player.global_position.x)
	ball.free()

	await _stand(600.0)
	ball = _foe("urchin", 690.0) as Urchin
	ball.notice = Vector2.ZERO
	ball.speed = 0.0
	await frames(10)
	await tap("arm_3")
	await frames(15)
	check("grab it, and it hurts you instead", player.health == player.max_health - 1 and player.grabbed_by(2) == null)
	ball.health = 1
	check("you can't eat it, however weak it is", not ball.can_be_eaten())
	await _stand(600.0)
	ball.global_position = Vector2(655, FLOOR - 17)
	await frames(3)
	await tap("arm_2")
	await frames(40)
	check("a slash finishes it", not is_instance_valid(ball))
	var meat := _all("Snack")
	check("it snaps open, with a meal inside", meat.size() == 1 and (meat[0] as Snack).heal_value == 1)
	player.health = 1
	player.global_position.x = meat[0].global_position.x - 60.0
	player.facing = 1
	await frames(5)
	for heap in _all("Pearls"):
		heap.free()
	await tap("arm_3")
	await frames(40)
	check("...worth a heart", player.health == 2 and _all("Snack").is_empty())
	await _clear()

	# Left to itself it stays in the room and off the edges
	var alone := _foe("urchin", 1500.0) as Urchin
	player.global_position.x = 200.0
	var turned := 0
	var way := alone._dir
	for i in 1800:
		await get_tree().physics_frame
		if alone._dir != way:
			way = alone._dir
			turned += 1
	check("alone it rolls about and doesn't get stuck", absf(alone.velocity.x) > 30.0 and alone.global_position.y > 440.0)
	alone.free()


# ---------------------------------------------------------------- the sea slug

func _slug() -> void:
	print("  -- sea slug --")
	player.global_position = Vector2(200, FLOOR - 21)
	var block := StaticBody2D.new()
	block.collision_layer = Player.LAYER_WORLD
	block.position = Vector2(1000, 250)
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(128, 96)
	block.add_child(shape)
	level.add_child(block)
	var slug := _foe("slug", 1000.0) as Slug
	slug.global_position = Vector2(1000, 185)
	slug.speed = 90.0
	await frames(10)
	var ups := {}
	var off := 0.0
	for i in 420:
		await get_tree().physics_frame
		ups[slug._up.round()] = true
		var from := (slug.global_position - block.position).abs() - Vector2(64, 48)
		off = maxf(off, absf(maxf(from.x, from.y) - 9.0))
	check("it goes all the way around a block (%d sides)" % ups.size(), ups.size() == 4 and slug._stuck)
	check("...and stays on it (%.1f px off)" % off, off < 1.5)
	slug.global_position = Vector2(1000, 307)
	slug._sit(Vector2(1000, 298), Vector2.DOWN)
	slug.take_hit(1, Vector2(1, 0))
	await frames(90)
	check("hit, it falls off, and goes on from the ground", slug._stuck and slug.global_position.y > 460.0)
	var x := slug.global_position.x
	await frames(60)
	check("...at its own pace", absf(slug.global_position.x - x) > 40.0)
	slug.global_position = Vector2(50, FLOOR - 9)
	slug._dir = -1
	await frames(120)
	check("up the wall at the end of the room", slug._up == Vector2.RIGHT and slug.global_position.y < 440.0)
	slug.free()
	block.free()


# ---------------------------------------------------------------- the jellyfish

func _jelly() -> void:
	print("  -- jellyfish --")
	await _stand(600.0)
	var jelly := _foe("jelly", 900.0) as Jelly
	jelly.global_position = Vector2(900, 330)
	var top := INF
	var bottom := -INF
	for i in 400:
		await get_tree().physics_frame
		top = minf(top, jelly.global_position.y)
		bottom = maxf(bottom, jelly.global_position.y)
	check("it goes up and down on the spot (%d px)" % (bottom - top), bottom - top > 50.0 and bottom - top < 130.0 and absf(jelly.global_position.x - 900.0) < 5.0)
	player.global_position = jelly.global_position + Vector2(0, -90)
	player.velocity = Vector2.ZERO
	var from := player.global_position.y
	var highest := INF
	for i in 120:
		await get_tree().physics_frame
		highest = minf(highest, player.global_position.y)
	check("land on it and it throws you up (%d px higher)" % (from - highest), from - highest > 100.0)
	check("...without hurting you", player.health == player.max_health)
	await _stand(600.0)
	jelly.global_position = Vector2(600, 330)
	jelly._home = Vector2(600, 330)
	Input.action_press("jump")
	await until(func() -> bool: return player.health < player.max_health, 60)
	Input.action_release("jump")
	check("jump into it from below and it stings", player.health < player.max_health)
	jelly.free()


# ---------------------------------------------------------------- what they leave

func _what_they_drop() -> void:
	print("  -- what they drop --")
	var wrong: Array[String] = []
	for kind: String in NO_PEARLS + WITH_PEARLS:
		for eaten: bool in [false, true]:
			await _stand(300.0)
			var foe := _foe(kind, 1300.0)
			await frames(2)
			if eaten:
				foe.get_eaten()
			else:
				foe.take_hit(999, Vector2.RIGHT)
			await frames(3)
			var pearls := _all("Pearls")
			var count: int = 0 if pearls.is_empty() else (pearls[0] as Pearls).amount
			if (kind in WITH_PEARLS and count not in [1, 2]) or (kind in NO_PEARLS and count != 0) or pearls.size() > 1:
				wrong.append("%s: %d" % [kind, count])
			if not eaten and _all("Snack").is_empty():
				wrong.append("%s: no snacks" % kind)
			await _clear()
	check("those with an attack drop 1 or 2 pearls, the simple ones only snacks %s" % [wrong], wrong.is_empty())
	await _stand(600.0)
	Pearls.drop(level, Vector2(670, 400), 2)
	await frames(120)
	var heap := _all("Pearls")[0] as Pearls
	check("pearls sink to the ground", absf(heap.global_position.y - (FLOOR - 6.0)) < 3.0)
	var had := Game.pearls
	player.global_position.x = heap.global_position.x
	await frames(20)
	check("walking over them does nothing", Game.pearls == had)
	player.global_position.x = heap.global_position.x - 60.0
	player.facing = 1
	await tap("arm_3")
	await frames(40)
	check("a tentacle takes them", Game.pearls == had + 2 and _all("Pearls").is_empty())


# ---------------------------------------------------------------- helpers

func _foe(kind: String, x: float) -> Crawler:
	var foe := (load(FOES + kind + ".tscn") as PackedScene).instantiate() as Crawler
	foe.position = Vector2(x, FLOOR - 20.0)
	level.add_child(foe)
	return foe


func _pebble(at: Vector2) -> Pebble:
	var pebble := (load("res://world/pebble.tscn") as PackedScene).instantiate() as Pebble
	pebble.position = at
	level.add_child(pebble)
	return pebble


func _all(kind: String) -> Array[Node]:
	return level.find_children("*", kind, true, false).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())


func _stand(x: float) -> void:
	player.tentacles.cancel()
	player.state = Player.State.NORMAL
	player.velocity = Vector2.ZERO
	player.global_position = Vector2(x, FLOOR - 21.0)
	player.facing = 1
	player.health = player.max_health
	player.ink = player.max_ink
	await frames(12)
	player._invuln_t = 0.0
	player.health = player.max_health


func _clear() -> void:
	for kind: String in ["Pebble", "Pearls", "Snack", "Crawler", "Timer"]:
		for thing in _all(kind):
			thing.queue_free()
	await frames(2)
