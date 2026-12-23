extends TestCase
## Checks the enemies with ways of their own (the rock thrower, the urchin, the sea slug and
## the jellyfish), pebbles breaking and growing back, and what enemies leave behind. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/creatures_test.tscn

const FLOOR := 480.0
const FOES := "res://enemies/"
const NO_PEARLS := ["guppy", "shrimp", "waddler", "slug", "jelly"]
const WITH_PEARLS := ["horseshoe", "shellback", "manta", "snapper", "lancer", "puffer", "thrower", "urchin",
	"mantis", "torpedo", "cuttlefish", "angler"]

var level: Level
var player: Player


func _ready() -> void:
	get_tree().current_scene = null
	level = (load("res://levels/combat_room.tscn") as PackedScene).instantiate()
	add_child(level)
	await frames(5)
	player = level.player
	for thing in level.get_children():
		if thing is Creature or thing is Snack:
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
	await _walls_between()
	await _pebbles_lying_around()
	await _roaming_slug()
	await _shrimp()
	await _horseshoe()
	await _manta()
	await _ideas()
	await _what_they_drop()
	await _creature_room()
	finish()


# ---------------------------------------------------------------- pebbles

func _pebbles() -> void:
	print("  -- pebbles --")
	await _stand(600.0)
	var foe := _foe("waddler", 900.0)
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


## Pebbles: picked up at your feet while you press down, and not lost for good in spikes.
func _pebbles_lying_around() -> void:
	print("  -- pebbles lying around --")
	await _stand(600.0)
	var pebble := (load("res://world/pebble.tscn") as PackedScene).instantiate() as Pebble
	pebble.position = Vector2(618, FLOOR - 8)
	level.add_child(pebble)
	await frames(30)
	Input.action_press("move_down")
	await tap("arm_3")
	await frames(20)
	Input.action_release("move_down")
	check("down and an arm picks up a pebble at your feet", pebble.is_held())
	await tap("arm_3")
	await frames(30)
	var spikes := Spikes.new()
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(64, 30)
	spikes.add_child(shape)
	spikes.position = Vector2(800, FLOOR - 15)
	level.add_child(spikes)
	pebble._home = Vector2(700, FLOOR - 8)
	pebble.teleport(Vector2(800, FLOOR - 20))
	await frames(100)
	check("in spikes it lies there for a moment", is_instance_valid(pebble))
	await frames(120)
	check("...then it's gone", not is_instance_valid(pebble))
	await frames(720)
	var back := get_tree().get_nodes_in_group("pebbles").filter(func(p: Pebble) -> bool: return p.global_position.distance_to(Vector2(700, FLOOR - 8)) < 20.0)
	check("...and there's a new one in its old place", back.size() == 1)
	spikes.free()
	for p: Pebble in back:
		p.free()


## Nothing hits through a wall: neither you nor them.
func _walls_between() -> void:
	print("  -- walls in between --")
	var wall := StaticBody2D.new()
	wall.collision_layer = Player.LAYER_WORLD
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	wall.add_child(shape)
	level.add_child(wall)
	var foe := _foe("waddler", 660.0)
	foe.speed = 0.0
	foe.contact_damage = 0
	for try: Array in [["a wall", Vector2(631, FLOOR - 60), Vector2(16, 120), 0], ["no wall", Vector2(631, 100), Vector2(16, 20), 4],
			["a wall you can hit over", Vector2(631, FLOOR - 10), Vector2(16, 20), 4]]:
		wall.position = try[1]
		(shape.shape as RectangleShape2D).size = try[2]
		await _stand(605.0)
		foe.global_position = Vector2(662, FLOOR - 13)
		foe.velocity = Vector2.ZERO
		foe.health = foe.max_health
		await frames(3)
		await tap("arm_2")
		await frames(2)
		var most := 0.0
		for box in player.slash.hitboxes():
			most = maxf(most, box.place.origin.x + (box.shape as RectangleShape2D).size.x * 0.5)
		await frames(12)
		check("slash with %s in between: %d damage" % [try[0], foe.max_health - foe.health], foe.max_health - foe.health == try[3])
		if try[0] == "a wall":
			check("...and the overlay shows it ends there (%.0f)" % most, most <= 626.0)
	foe.free()
	wall.position = Vector2(-4000, 0)
	var cut_short := 0
	for i in 240:  # rounding must not make a wall out of nothing
		player.global_position = Vector2(420.0 + i * 1.37, FLOOR - 90.0 - i * 0.31)
		await get_tree().physics_frame
		player.slash.direction = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT][i % 4]
		if i % 4 != 1 and (player.slash._reachable().size() != 1 or player.slash._reachable()[0].size != player.slash._size()):
			cut_short += 1
	check("in open water the slash is always whole (%d weren't)" % cut_short, cut_short == 0)
	wall.position = Vector2(645, FLOOR - 60)
	(shape.shape as RectangleShape2D).size = Vector2(16, 120)
	await _stand(605.0)
	var ray := _foe("torpedo", 680.0) as Attacker
	await frames(20)
	ray._enter(Attacker.Phase.WINDUP, 0.1)
	await frames(60)
	check("their attacks stop at walls too", ray.phase == Attacker.Phase.RECOVER and player.health == player.max_health)
	ray.free()
	wall.free()
	await _clear()


func _roaming_slug() -> void:
	await _stand(200.0)
	var slug := _foe("slug", 900.0) as Slug
	slug.roam = 100.0
	var least := INF
	var most := -INF
	for i in 900:
		await get_tree().physics_frame
		least = minf(least, slug.global_position.x)
		most = maxf(most, slug.global_position.x)
	check("one that's told to stays around its place (%d to %d)" % [least, most], least > 780.0 and most < 1020.0 and most - least > 150.0)
	slug.free()


# ---------------------------------------------------------------- instead of the first ones

func _shrimp() -> void:
	print("  -- shrimp --")
	await _stand(600.0)
	var shrimp := _foe("shrimp", 800.0) as Shrimp
	await until(func() -> bool: return shrimp.is_on_floor(), 60)
	await until(func() -> bool: return shrimp._rest_t < shrimp.tell_time, 200)
	check("it ducks first", shrimp.is_on_floor() and absf(shrimp.velocity.x) < 5.0)
	await until(func() -> bool: return not shrimp.is_on_floor(), 60)
	check("then hops toward you", shrimp.velocity.x < -80.0)
	check("hop by hop it gets to you", await until(func() -> bool: return player.health < player.max_health, 600))
	await _stand(600.0)
	player._invuln_t = 5.0
	shrimp.global_position = Vector2(660, FLOOR - 7)
	shrimp._rest_t = 2.0
	await frames(3)
	await tap("arm_3")
	await frames(12)
	check("one tentacle holds it", shrimp.is_held())
	player.tentacles.cancel()
	shrimp.free()
	await _clear()


func _horseshoe() -> void:
	print("  -- horseshoe crab --")
	await _stand(600.0)
	var crab := _foe("horseshoe", 800.0) as Horseshoe
	await until(func() -> bool: return crab._tell_t > 0.0, 60)
	await frames(10)
	check("tail up first", crab._tell_t > 0.0 and absf(crab.velocity.x) < 5.0)
	check("then it plows into you", await until(func() -> bool: return player.health < player.max_health, 120))
	crab.free()
	await _stand(600.0)
	crab = _foe("horseshoe", 800.0) as Horseshoe
	await until(func() -> bool: return crab._plow_t > 0.0 and crab.global_position.x - player.global_position.x < 105.0, 180)
	Input.action_press("jump")
	await until(func() -> bool: return crab.global_position.x < player.global_position.x - 50.0, 90)
	Input.action_release("jump")
	check("you can jump over it", player.health == player.max_health)
	crab.free()
	await _stand(600.0)
	crab = _foe("horseshoe", 655.0) as Horseshoe
	crab.notice = Vector2.ZERO
	crab.speed = 0.0
	player._invuln_t = 60.0
	await frames(20)
	await tap("arm_2")
	await frames(25)
	check("a slash on the shell hardly does anything (%d of %d)" % [crab.health, crab.max_health], crab.health == crab.max_health - crab.shell_damage)
	await tap("arm_3")
	await until(func() -> bool: return crab.is_flipped(), 30)
	check("a tentacle turns it over", crab.is_flipped() and not crab._touch_hurts())
	player.tentacles.cancel()
	var before := crab.health
	crab.take_hit(4, Vector2.RIGHT)
	check("...and on its back it's soft", crab.health == before - 4)
	await frames(int(crab.flip_time * 60.0) + 40)
	check("after a while it's back on its feet", not crab.is_flipped())
	var wall := StaticBody2D.new()
	wall.collision_layer = Player.LAYER_WORLD
	wall.position = Vector2(500, FLOOR - 40)
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(20, 80)
	wall.add_child(shape)
	level.add_child(wall)
	player.global_position.x = 300.0
	crab._dir = -1
	crab._plow_t = 2.0
	check("so does running into a wall", await until(func() -> bool: return crab.is_flipped(), 120))
	wall.free()
	crab.free()
	await _clear()


func _manta() -> void:
	print("  -- manta ray --")
	await _stand(1000.0)
	var manta := _foe("manta", 1000.0) as Manta
	manta.global_position = Vector2(1000, 400)
	manta.roam_distance = 150.0
	await frames(400)
	check("it leaves you alone, even if you touch it", player.health == player.max_health and manta.mode == Manta.Mode.GLIDE)
	player.global_position = manta.global_position + Vector2(-110, 0)
	player.facing = 1
	await tap("arm_3")
	await until(func() -> bool: return player.state == Player.State.LATCH, 30)
	await frames(30)
	var from := player.global_position.x
	var least := from
	var most := from
	for i in 60:
		await get_tree().physics_frame
		least = minf(least, player.global_position.x)
		most = maxf(most, player.global_position.x)
	check("grab it and it takes you along (%d px)" % (most - least), player.state == Player.State.LATCH and most - least > 20.0)
	await frames(1500)
	check("...for as long as you like", player.state == Player.State.LATCH)
	player.tentacles.cancel()
	await _stand(1000.0)
	manta.take_hit(4, Vector2.RIGHT)
	check("hurt it, and it takes aim", await until(func() -> bool: return manta.mode == Manta.Mode.AIM, 120))
	check("...and comes for you", await until(func() -> bool: return player.health < player.max_health, 400))
	player._invuln_t = 60.0
	await until(func() -> bool: return not manta.is_angry(), 900)
	await frames(240)
	check("after a while it calms down and goes back", manta.mode == Manta.Mode.GLIDE and absf(manta.global_position.y - 400.0) < 80.0)
	manta.free()
	await _clear()


# ---------------------------------------------------------------- only in the creature room so far

func _ideas() -> void:
	print("  -- mantis shrimp, clam, anemone, torpedo ray, cuttlefish, anglerfish --")
	for kind: String in ["mantis", "torpedo", "cuttlefish", "angler"]:
		await _stand(600.0)
		var foe := _foe(kind, 670.0) as Attacker
		if foe.floats:
			foe.global_position.y = FLOOR - 50.0
		var warned := await until(func() -> bool: return foe.phase == Attacker.Phase.WINDUP, 300)
		check("%s: it winds up, and hits you if you just stand there" % kind, warned and player.health == player.max_health
			and await until(func() -> bool: return player.health < player.max_health, 200) and foe.attacks_started <= 2)
		foe.free()
		await _clear()
	await _stand(600.0)
	var mantis := _foe("mantis", 672.0) as Mantis
	var wall := (load("res://world/breakable.tscn") as PackedScene).instantiate() as Breakable
	wall.kind = Breakable.Kind.NORMAL
	wall.position = Vector2(620, FLOOR)
	level.add_child(wall)
	player._invuln_t = 60.0
	player.global_position.x = 200.0
	await frames(5)
	mantis.global_position.x = 672.0
	mantis._dir = -1
	mantis._enter(Attacker.Phase.STRIKE, mantis.strike_time)
	mantis._on_strike()
	check("mantis: its punch cracks walls (%d)" % wall.hits, wall.hits == 1)
	wall.hits = 0
	mantis.free()
	await _stand(647.0)
	mantis = _foe("mantis", 860.0) as Mantis
	await until(func() -> bool: return mantis.phase == Attacker.Phase.WINDUP, 400)
	player.global_position.y -= 140.0  # we hop away when it winds up
	await frames(75)
	check("...also when you just wait at the wall for it (%d)" % wall.hits, wall.hits == 1)
	wall.free()
	mantis.free()

	await _stand(600.0)
	var clam := _foe("clam", 670.0) as Clam
	await frames(20)
	clam.take_hit(4, Vector2.RIGHT)
	check("clam: shut, nothing gets through", clam.health == clam.max_health)
	await until(func() -> bool: return clam.is_open, 200)
	await frames(5)
	clam.take_hit(4, Vector2.RIGHT)
	check("...open, it does", clam.health == clam.max_health - 4)
	await tap("arm_3")
	await frames(15)
	check("...and a tentacle gets the pearls out", _all("Pearls").size() == 1 and not clam.is_open and not clam.has_pearls)
	var before := Game.pearls
	await frames(60)
	await tap("arm_3")
	await frames(40)
	check("...where the next one can get them", Game.pearls > before)
	await _stand(670.0)
	await until(func() -> bool: return clam.is_open, 200)
	check("...stay in there and it pinches you", player.health == player.max_health and await until(func() -> bool: return player.health < player.max_health, 200))
	clam.free()
	await _clear()

	await _stand(600.0)
	var anemone := _foe("anemone", 900.0) as Anemone
	await frames(20)
	player.global_position = Vector2(900, 380)
	check("anemone: it stings", await until(func() -> bool: return player.health < player.max_health, 90))
	await _stand(600.0)
	anemone.take_hit(4, Vector2.RIGHT)
	check("...hit it and it closes", anemone.is_closed() and anemone.health == anemone.max_health)
	player.global_position = Vector2(900, 380)
	player.velocity = Vector2.ZERO
	var highest := INF
	for i in 100:
		await get_tree().physics_frame
		highest = minf(highest, player.global_position.y)
	check("...then it throws you up (%d px)" % (FLOOR - 26.0 - highest), highest < 330.0 and player.health == player.max_health)
	anemone.free()

	await _stand(600.0)
	var cuttle := _foe("cuttlefish", 700.0) as Cuttlefish
	cuttle.global_position.y = FLOOR - 50.0
	player._invuln_t = 60.0
	await frames(30)
	var side := cuttle.global_position.x > player.global_position.x
	cuttle.take_hit(4, Vector2.RIGHT)
	await frames(75)
	check("cuttlefish: hit it, and it's on your other side", (cuttle.global_position.x > player.global_position.x) != side)
	cuttle.free()
	await _clear()


## The room you try them out in.
func _creature_room() -> void:
	print("  -- creature room --")
	level.free()
	Game.pearls = 7
	Game._go("res://tests/creature_room.tscn", "GateBack")
	await frames(60)
	var room := get_tree().current_scene as CreatureRoom
	check("you come in at the gate", room != null and absf(room.player.global_position.x - (room.get_node("GateBack") as Node2D).global_position.x) < 40.0)
	await frames(1200)
	var lost: Array[String] = []
	for place in room._places:
		if not is_instance_valid(place["creature"]) or (place["creature"] as Creature).global_position.x < place["bay"].x or (place["creature"] as Creature).global_position.x > place["bay"].y:
			lost.append(String(place["scene"]).get_file())
	check("everybody stays in their bay %s" % [lost], lost.is_empty())
	(room._places[0]["creature"] as Creature).take_hit(999, Vector2.RIGHT)
	await frames(10)
	check("what dies...", not is_instance_valid(room._places[0]["creature"]))
	await frames(200)
	check("...comes back", is_instance_valid(room._places[0]["creature"]))
	Once.remember("broke", room.get_node("GateBack"))
	check("nothing's remembered in there", not Once.done("broke", room.get_node("GateBack")))
	Game.pearls = 50
	Game._go("res://levels/reef.tscn", "GateToCave")
	await frames(60)
	check("the pearls from in there don't count", Game.pearls == 7)
	Game._go("res://tests/creature_room.tscn", "GateBack")
	await frames(60)
	Game.new_game()
	await frames(60)
	check("...nor in a new game started in there", Game.pearls == 0)
	get_tree().current_scene.free()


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

func _foe(kind: String, x: float) -> Creature:
	var foe := (load(FOES + kind + ".tscn") as PackedScene).instantiate() as Creature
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
	for kind: String in ["Pebble", "Pearls", "Snack", "Creature", "Timer"]:
		for thing in _all(kind):
			thing.queue_free()
	await frames(2)
