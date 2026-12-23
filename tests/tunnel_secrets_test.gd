extends TestCase
## The secrets in the way out of Mother's Cave: each can be got with what it's meant for,
## and not without it, and nothing in there traps you. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/tunnel_secrets_test.tscn

const EXIT := "res://levels/cave_exit.tscn"
const TILE := 32.0
const TRIES := 60  # random attempts at each place you shouldn't get to
const KEYS: Array[String] = ["move_left", "move_right", "move_up", "move_down", "jump", "arm_1", "arm_2", "arm_3", "arm_4", "dash"]


func _ready() -> void:
	get_tree().current_scene = null
	Game.new_game()
	await frames(60)
	Game.unlock(Tools.SLASH)
	Game.unlock(Abilities.WALL_CLING)
	Game.remember(CaveExit.CLEARED, true)
	Game.remember(CaveExit.SIBLINGS_OUT, 99)
	Game.remember(CaveExit.PLACE, 60)
	await _enter()
	check("two scraps, two heaps of pearls, a note and a trinket", _secret("Scrap") is Scrap and _secret("LoreNote") is LoreNote and _secret("Trinket") is Trinket
		and _secret("ScrapAtTheTop") is Scrap and ["PearlsByTheLedge", "PearlsAcross"].all(func(heap: String) -> bool: return _secret(heap) is Pearls))
	await _without()
	await _cracked_wall()
	await _thin_wall()
	await _den()
	await _cave()
	await _passage()
	await _afterwards()
	finish()


# ---------------------------------------------------------------- with only the slash and the Suckers

func _without() -> void:
	seed(5)
	for bare: bool in [false, true]:
		if bare:
			Game.equip(Game.loadout.find(Tools.SLASH), Tools.NONE)
		var with := "two bare arms" if bare else "the slash"
		var starts: Array[Vector2] = [Vector2(51.5, 31), Vector2(54.4, 31), Vector2(55.4, 28), Vector2(79.6, 37), Vector2(76, 42)]
		check("with %s the wide cave is too wide" % with, await _siege("PearlsAcross", starts, 55.0))
		starts = [Vector2(49.6, 20), Vector2(52, 20), Vector2(56.3, 20), Vector2(53.6, 17)]
		check("with %s you don't get through the low passage" % with, await _siege("Trinket", starts, 57.0))
	Game.equip(Game.loadout.find(Tools.NONE), Tools.SLASH)
	Game.unlock(Abilities.FLOAT)
	check("nor do you if you can float", await _siege("Trinket", [Vector2(49.6, 20), Vector2(52, 20), Vector2(56.3, 20)], 57.0))
	Game.set_unlocked(Abilities.FLOAT, false)
	await _stand(23.0, 48.0)
	_player().global_position = _secret("HoleToDen").global_position
	await tap("move_up")
	await frames(3)
	check("the hole to the den is too small for you", not _player().is_hidden())


## Tries all sorts of things to get at it. Did it stay where it is?
func _siege(what: String, starts: Array[Vector2], edge: float) -> bool:
	for i in TRIES:
		_player().health = 5
		var start := starts[i % starts.size()]
		await _stand(start.x, start.y, 2)
		if randf() < 0.6:  # planted arms make you faster
			Input.action_press("move_down")
			await frames(2)
			for arm in 2:
				if Game.loadout[arm] == Tools.NONE:
					await tap("arm_%d" % (arm + 1))
					await frames(3)
			Input.action_release("move_down")
		Input.action_press("move_right")
		var jump_at := edge * TILE + randf_range(-30.0, 14.0)
		await until(func() -> bool: return _player().global_position.x > jump_at, 60)
		Input.action_press("jump")
		await frames(randi_range(1, 40))
		for step in randi_range(3, 12):
			for key in KEYS:
				if key.begins_with("move") or randf() < 0.3:
					Input.action_release(key)
			Input.action_press("move_right" if randf() < 0.8 else KEYS[randi() % 4])
			if randf() < 0.4:
				Input.action_press(KEYS[2 + randi() % 2])
			if randf() < 0.3:
				Input.action_press("jump")
			if randf() < 0.5:
				await tap("arm_%d" % randi_range(1, 2))
			await frames(randi_range(1, 20))
			if _player().state == Player.State.FROZEN:
				break
		_let_go()
		if not _is_there(what):
			return false
	return true


# ---------------------------------------------------------------- the walls

func _cracked_wall() -> void:
	await _stand(52.5, 44)
	for i in 4:
		check_quietly(_is_there("CrackedWall"), "the cracked wall takes four hits")
		await _slash("move_right")
	check("four slashes at the cracks by the first ledge, and there's a hole", not _is_there("CrackedWall"))
	await _walk_to(55.5)
	await _reach("move_right")
	check("...with pearls in it", not _is_there("PearlsByTheLedge") and Game.pearls == 8)
	await _walk_to(52.0)
	check("...and out again", _tile().x < 52.5)


func _thin_wall() -> void:
	await _stand(14.5, 12)
	await _reach("move_left")
	for i in 3:
		var pebble := _player().grabbed_by(_bare()) as Pebble
		check_quietly(pebble != null, "there's a pebble to throw")
		await _reach("move_left")  # throws it
		await frames(60)
		if i < 2:
			await _walk_to(pebble.global_position.x / TILE + 1.0)
			await _reach("move_left")
	check("up at the exit a thin wall breaks from a pebble", not _is_there("ThinWall"))
	await _walk_to(10.5)
	await _reach("move_left")
	check("...and there's scrap metal, for a better slash", not _is_there("ScrapAtTheTop") and Game.pearls == 8 and Game.material(Materials.SCRAP) == 1)


# ---------------------------------------------------------------- the den

func _den() -> void:
	await _stand(22.4, 45.6, 1)
	Input.action_press("move_left")
	await frames(8)
	Input.action_release("move_left")
	await tap("move_up")
	check("too big for the hole: it only bubbles", _tile().x > 20.0 and _player().squeezing.cooldown > 0.0 and _player().state != Player.State.IN_HOLE)
	await frames(40)
	Game.unlock(Abilities.SQUEEZE)
	await _into_den()
	check("small enough, you slip through the hole into the den", _tile().x < 19.5 and _tile().x > 8.0 and _tile().y > 41.0)
	await _walk_to(15.7)
	var note := _secret("LoreNote") as LoreNote
	check("a note nobody has read yet", not note.was_read())
	for i in 2:
		await tap("move_up")
		await frames(5)
		check("you can read it%s" % ("" if i == 0 else " again"), get_tree().paused)
		for k in 10:
			if get_tree().paused:
				await tap("jump")
				await frames(5)
		await frames(40)
	check("...which is remembered", not get_tree().paused and note.was_read())
	await _walk_to(8.7)
	for i in 5:
		await _slash("move_left")
	check("a slash does nothing to the thick wall", (_secret("ThickWall") as Breakable).hits == 0)
	await _throw_boulders(2)
	check("a boulder does", _is_there("ThickWall") and (_secret("ThickWall") as Breakable).hits == 2)
	# Leave halfway: it's whole again, but so are the boulders
	await _walk_to(18.4)
	await tap("move_up")
	await frames(40)
	check("the hole leads out again", _tile().x > 22.0)
	_let_go()
	await _enter()
	check("back later, there are five boulders again", _boulders().size() == 5 and (_secret("ThickWall") as Breakable).hits == 0 and _is_there("LoreNote") and (_secret("LoreNote") as LoreNote).was_read())
	await _into_den()
	await _throw_boulders(3)
	check("three of them break it", not _is_there("ThickWall") and _boulders().size() >= 2)
	await _walk_to(8.4)
	await _walk_to(7.0)
	await _reach("move_left")
	check("...and there's scrap metal behind it", not _is_there("Scrap") and Game.material(Materials.SCRAP) == 2)
	await _walk_to(18.4)
	check("nothing in there keeps you from leaving", _tile().x > 18.0)
	Game.set_unlocked(Abilities.SQUEEZE, false)


func _into_den() -> void:
	await _stand(22.4, 45.6, 1)
	Input.action_press("move_left")  # clinging to the wall next to it
	await frames(8)
	Input.action_release("move_left")
	await tap("move_up")
	await frames(60)


func _throw_boulders(n: int) -> void:
	for i in n:
		var nearest := _boulders()[0]
		for boulder in _boulders():
			if boulder.global_position.x < nearest.global_position.x:
				nearest = boulder
		await _walk_to(nearest.global_position.x / TILE + 1.5)
		await _reach("move_left")
		check_quietly(_player().grabbed_by(_bare()) is Rock, "you can pick up a boulder")
		await _reach("move_left")
		await frames(60)


func _boulders() -> Array[Rock]:
	var out: Array[Rock] = []
	out.assign(get_tree().get_nodes_in_group("rocks").filter(func(r: Node) -> bool: return not r.is_queued_for_deletion()))
	return out


# ---------------------------------------------------------------- the hard to reach ones

func _cave() -> void:
	Game.unlock(Abilities.FLOAT)
	var across := 0
	for jump_at: float in [54.2, 54.8, 55.3]:  # (nobody hits the edge exactly)
		await _stand(51.5, 31)
		Input.action_press("move_right")
		await until(func() -> bool: return _tile().x > jump_at, 120)
		Input.action_press("jump")
		await until(func() -> bool: return _player().is_on_floor() and _tile().x > 57.0 or _player().state == Player.State.CLING or _player().state == Player.State.FROZEN, 400)
		_let_go()
		await frames(20)
		if _tile().x > 73.7 and _tile().y < 33.0:
			across += 1
	check("a jump and a glide take you across the wide cave, even a sloppy one (%d of 3)" % across, across == 3)
	Game.set_unlocked(Abilities.FLOAT, false)
	await _walk_to(76.0)
	await _reach("move_right")
	check("...to the pearls", not _is_there("PearlsAcross") and Game.pearls == 20)
	# Back without gliding: down, over the floor and up the wall
	await _climb_back()
	check("you get back without it too", _tile().x < 54.0 and _tile().y < 31.0)


func _climb_back() -> void:
	Input.action_press("move_left")
	await until(func() -> bool: return _tile().y > 38.0 and _player().is_on_floor(), 300)
	Input.action_press("move_up")
	await until(func() -> bool: return _tile().x < 54.0, 900)
	_let_go()
	await frames(30)


func _passage() -> void:
	Game.unlock(Abilities.DASH)
	var through := 0
	for from: float in [55.6, 56.2, 56.9]:
		await _stand(from - 1.0, 20)
		_player().ink = 100.0
		await _dash("move_right", from)
		if _tile().x > 65.5 and _tile().y < 20.0:
			through += 1
	check("a long dash goes right through the low passage (%d of 3)" % through, through == 3)
	await _walk_to(68.6)
	await _reach("move_right")
	check("...to the trinket", not _is_there("Trinket") and Trinkets.found() == [Trinkets.SHELL])
	check("...which says it's a placeholder", (_room().hud._note.text).begins_with("[Placeholder]"))
	# No ink left: there's enough to eat in there
	_player().ink = 0.0
	await _walk_to(67.6)
	for i in 80:
		if _player().ink >= 45.0:
			break
		await _reach("move_up")
		await frames(30)
	check("there's plankton in there, so you never run dry", _player().ink >= 45.0)
	await _walk_to(67.0)
	await _dash("move_left", 66.2)
	check("...and with that you get out again", _tile().x < 57.0 and _tile().y < 20.0)


func _dash(way: String, from: float) -> void:
	Input.action_press(way)
	var ahead := 1.0 if way == "move_right" else -1.0
	await until(func() -> bool: return (_tile().x - from) * ahead > 0.0, 120)
	Input.action_press("dash")
	await frames(5)
	await until(func() -> bool: return _player().state == Player.State.FROZEN or (_player().state == Player.State.NORMAL and _player().is_on_floor()), 90)
	_let_go()
	await frames(30)


# ---------------------------------------------------------------- once you have it all

func _afterwards() -> void:
	await _enter()
	check("back again, everything you took is gone for good", ["Scrap", "Trinket", "PearlsByTheLedge", "ScrapAtTheTop", "PearlsAcross", "CrackedWall", "ThinWall", "ThickWall"].all(func(what: String) -> bool: return not _is_there(what)))
	check("...apart from the note", _is_there("LoreNote"))
	await tap("menu")
	await frames(5)
	var menu := (Game.get_node("GameMenu") as GameMenu).tools
	var leg := menu.get_node("Octopus/Slot5") as TextureButton
	check("the trinket shows up on a leg in the menu", menu.is_visible_in_tree() and (leg.get_node("Trinket") as ThingIcon).visible and not (menu.get_node("Octopus/Slot6/Trinket") as ThingIcon).visible)
	leg.grab_focus()
	await frames(3)
	check("...with what it is", (menu.get_node("Info") as Label).text.begins_with("[Placeholder]"))
	await tap("menu")
	await frames(5)
	Game.new_game()
	await frames(60)
	check("a new game has none of it", Trinkets.found().is_empty())


# ---------------------------------------------------------------- helpers

func check_quietly(ok: bool, what: String) -> void:
	if not ok:
		check(what, false)


func _enter() -> void:
	Game.travel(EXIT, "GateToCave", _player())
	await frames(60)


## Feet on the floor of that row.
func _stand(x: float, floor_row: float, wait := 12) -> void:
	_let_go()
	_player().tentacles.cancel()
	_player().state = Player.State.NORMAL
	_player().velocity = Vector2.ZERO
	_player().arrive_at(Vector2(x * TILE, floor_row * TILE - 20.5))
	await frames(wait)


func _walk_to(x: float) -> void:
	var key := "move_right" if x > _tile().x else "move_left"
	Input.action_press(key)
	var ahead := signf(x - _tile().x)
	await until(func() -> bool: return (x - _tile().x) * ahead < 0.25, 400)
	Input.action_release(key)
	await frames(15)


func _slash(way: String) -> void:
	Input.action_press(way)
	await frames(1)
	await tap("arm_%d" % (Game.loadout.find(Tools.SLASH) + 1))
	Input.action_release(way)
	await frames(24)


## Sends out the bare arm, or throws what it holds.
func _reach(way: String) -> void:
	Input.action_press(way)
	await tap("arm_%d" % (_bare() + 1))
	Input.action_release(way)
	await frames(28)


func _bare() -> int:
	return Game.loadout.find(Tools.NONE)


func _let_go() -> void:
	for key in KEYS:
		Input.action_release(key)


func _is_there(what: String) -> bool:
	var thing := _room().get_node_or_null("Secrets/" + what)
	return thing != null and not thing.is_queued_for_deletion()


func _secret(what: String) -> Node2D:
	return _room().get_node("Secrets/" + what) as Node2D


func _tile() -> Vector2:
	return _player().global_position / TILE


func _room() -> CaveExit:
	return get_tree().current_scene as CaveExit


func _player() -> Player:
	return (get_tree().current_scene as Level).player
