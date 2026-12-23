extends TestCase
## The way out of Mother's Cave: the siblings, the three waves, the hidden Suckers, and
## whether you're out before most of the others. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/exit_test.tscn

const CAVE := "res://levels/mothers_cave.tscn"
const EXIT := "res://levels/cave_exit.tscn"
const MOUTH := "res://levels/cave_mouth.tscn"
const TILE := 32.0


func _ready() -> void:
	get_tree().current_scene = null
	await _new_game()
	await _siblings()
	await _waves()
	await _relief()
	await _hidden()
	await _early()
	await _coming_back()
	await _late()
	await _scene_in_the_middle_of_things()
	await _scene_and_dying()
	await _scene_and_starting_over()
	await _quitting_the_race()
	finish()


func _new_game() -> void:
	Game.new_game()
	await frames(60)
	Game.unlock(Tools.SLASH)
	Game.travel(EXIT, "GateToCave", _player())
	await frames(60)


func _siblings() -> void:
	var siblings := _room().get_node("Siblings").get_children()
	check("a few siblings sit at the bottom, none of them where the fight is", siblings.size() == 4 and siblings.all(func(s: Sibling) -> bool: return s.global_position.x < _room().door.global_position.x))
	check("they're scared", siblings.all(func(s: Sibling) -> bool: return s.scared))
	await _stand((siblings[1] as Node2D).global_position)
	await tap("move_up")
	await frames(5)
	var talking := get_tree().paused
	check("you can talk to them", talking)
	for i in 10:
		if not get_tree().paused:
			break
		await tap("jump")
		await frames(5)
	check("...and it ends", not get_tree().paused)
	await frames(200)
	check("nothing happens until you go in", not _room().fighting and siblings.all(func(s: Sibling) -> bool: return not s.leaving))
	check("nobody can climb out yet, so nor can you", not Game.has(Abilities.WALL_CLING) and _room().hollow.sealed)
	check("the wall doesn't break yet", not _room().hollow.strike(Breakable.Kind.STRONG))


func _waves() -> void:
	_player()._invuln_t = 1000.0
	await _stand(Vector2(29 * TILE, 66 * TILE))
	check("go in, and the doors shut", _room().fighting and not _room().door.open and _room().gates.all(func(g: Gate) -> bool: return g.shut))
	for wave in 3:
		check("wave %d: eyes in the burrows first" % (wave + 1), _room().wave == wave and _room().burrows.filter(func(h: Hole) -> bool: return h.warning).size() == _room().WAVES[wave].size())
		await frames(65)
		var foes := _room()._foes.duplicate()
		var heavy := foes.filter(func(f: Creature) -> bool: return f.weight == Creature.Weight.NORMAL).size()
		check("...then they come out%s" % (", one of them a horseshoe crab" if wave == 2 else ""), foes.size() == _room().WAVES[wave].size() and heavy == int(wave == 2))
		check("...none of them on top of you", foes.all(func(f: Creature) -> bool: return f.global_position.distance_to(_player().global_position) > 100.0))
		await frames(120)
		if wave == 1:
			var stuck := foes[0] as Creature
			stuck.global_position = Vector2(37.5 * TILE, 48.5 * TILE)
			stuck.velocity = Vector2.ZERO
			await frames(60)
			check("one thrown onto the plank you can't get to stays up there at first (row %.0f)" % (stuck.global_position.y / TILE), stuck.global_position.y < 50.0 * TILE)
			await frames(300)
			check("...but not for good (row %.0f)" % (stuck.global_position.y / TILE), stuck.global_position.y > 55.0 * TILE)
		for i in foes.size():
			check_quietly(_room().wave == wave and _room().fighting, "the next wave waits for all of them")
			if i == 1:
				(foes[i] as Creature).get_eaten()  # counts too
			else:
				(foes[i] as Creature).take_hit(999, Vector2.ZERO)
			await frames(3)
	check("beat them all, and the doors open", not _room().fighting and _room().is_cleared() and _room().door.open and _room().gates.all(func(g: Gate) -> bool: return not g.shut))


## The last enemy's gone: they notice, and all of them come out. You can only watch.
func _relief() -> void:
	var at := _player().global_position
	check("a cutscene: you can't do anything", _player().in_scene and _bars_in())
	check("right after the fight nobody moves yet", not _room().swarm.is_going() and _room().siblings().all(func(s: Sibling) -> bool: return s.scared and not s.leaving))
	Input.action_press("move_right")
	Input.action_press("jump")
	await frames(70)
	check("then there are eyes in the dark", _room().swarm.left() == _room().swarm.amount and not _room().swarm.is_going())
	check("the camera shows where", _player().watch == _room().door.global_position)
	await until(func() -> bool: return (_room().siblings()[0].get_node("Bark") as Label).visible, 200)
	check("one of them looks around the corner first", _room().siblings()[0].global_position.x > _room().door.global_position.x and _room().siblings()[1].scared)
	await until(func() -> bool: return _room().swarm.is_going(), 300)
	check("then they all come at once", _room().siblings().all(func(s: Sibling) -> bool: return s.leaving and not s.scared))
	await frames(150)
	check("the camera goes up the wall with the first one", _player().watch.y < _room().door.global_position.y - 200.0)
	check("you haven't moved, whatever you press", _player().in_scene and _player().global_position.distance_to(at) < 2.0)
	Input.action_release("jump")
	await until(func() -> bool: return not _player().in_scene, 200)
	await frames(30)
	check("then it's your turn, with the key you're holding already", _player().global_position.x > at.x + 20.0)
	Input.action_release("move_right")
	await frames(180)
	check("the camera comes back to you", _player().watch == Vector2.INF and _player().camera.zoom.is_equal_approx(Vector2(1.25, 1.25)) and absf(_player().camera.position.x) < 80.0)
	check("the bars are gone", not _bars_in() and _room().hud.offset.y == 0.0)


func _hidden() -> void:
	check("the crowd leaves prints on the wall it climbed", (_room().get_node("WallPrints") as WallPrints).height > 40 * TILE)
	check("now the hollow wall can break", not _room().hollow.sealed)
	await frames(5)
	check("no hint yet: they've only just left", _room()._hint_t == 0.0)
	var since: float = Game.recall(CaveExit.SWARM_SINCE, 0.0)
	Game.remember(CaveExit.SWARM_SINCE, since - CaveExit.HINT_AFTER)
	await frames(5)
	check("still here much later: dust trickles from it", _room()._hint_t > 0.0)
	Game.remember(CaveExit.SWARM_SINCE, since)
	await _stand(Vector2(52.8 * TILE, 66 * TILE))
	Input.action_press("move_right")
	for i in 3:
		check_quietly(_room().has_node("HollowWall"), "it takes three hits")
		await tap("arm_%d" % (Game.loadout.find(Tools.SLASH) + 1))
		await frames(20)
	check("the slash opens it", not _room().has_node("HollowWall"))
	await until(func() -> bool: return _player().global_position.x > 56.2 * TILE, 120)
	check("...and you can walk in", _player().global_position.x > 56.2 * TILE)
	await tap("arm_%d" % (Game.loadout.find(Tools.NONE) + 1))
	Input.action_release("move_right")
	await frames(25)
	check("the Suckers are inside", Game.has(Abilities.WALL_CLING))
	await _climbing_hint()
	Input.action_press("move_left")
	await until(func() -> bool: return _player().global_position.x < 50.0 * TILE, 200)
	Input.action_release("move_left")
	check("...and out again", _player().global_position.x < 50.0 * TILE)


func _early() -> void:
	_room().swarm.set_process(false)  # (this test dawdles; how fast you must be is something for a racing bot)
	var seen := []
	_room().made_it.connect(func(place: int, early: bool) -> void: seen.append([place, early]))
	await _climb_out()
	check("with them you climb all the way up", _player().global_position.y < 12 * TILE and _player().is_on_floor())
	var out: int = seen[0][0] - 1 if not seen.is_empty() else 99
	check("quick enough, you're out before most of them (%d of %d out)" % [out, _room()._all], out * 2 < _room()._all and seen == [[out + 1, true]])
	check("...which is remembered", Game.recall(CaveExit.OUT_EARLY, false) and Game.recall(CaveExit.PLACE, 0) == out + 1)
	_room().swarm.set_process(true)
	await frames(30)
	check("...and a placeholder says so", "before most" in _room().hud._note.text)


func _coming_back() -> void:
	await until(func() -> bool: return _room().siblings_out() >= 40, 2400)
	var out := _room().siblings_out()
	await _stand((_room().get_node("GateToReef") as Node2D).global_position)
	await tap("move_up")
	await frames(60)
	check("the way on is the mouth of the cave", _path() == MOUTH)
	await _stand((get_tree().current_scene.get_node("GateToTunnel") as Node2D).global_position)
	await tap("move_up")
	await frames(60)
	var now := _room().siblings_out()
	check("back again: who's out is gone, the others are still at it", _path() == EXIT and now >= out and _room().siblings().is_empty() and _room().swarm.is_going() and _room().swarm.left() == _room()._all - now)
	await _stand(Vector2(29 * TILE, 66 * TILE))
	await frames(30)
	check("...and there's no second fight", not _room().fighting and _room().door.open)
	await until(func() -> bool: return _room().siblings_out() == _room()._all, 4000)
	await frames(60)
	check("then you're alone", _room().swarm.left() == 0 and _room().siblings_out() == _room()._all)
	await _climb_out()
	check("it only counts the first time", Game.recall(CaveExit.OUT_EARLY, false))


func _late() -> void:
	await _new_game()
	check("a new game starts it all over", not _room().is_cleared() and _room().siblings().size() == 4)
	Game.remember(CaveExit.CLEARED, true)
	Game.remember(CaveExit.SIBLINGS_OUT, 70)
	Game.unlock(Abilities.WALL_CLING)
	Game.travel(EXIT, "GateToCave", _player())
	await frames(60)
	await _climb_out()
	check("when most are out already, you're late", Game.recall(CaveExit.PLACE, 0) >= 71 and not Game.recall(CaveExit.OUT_EARLY, true))
	await _stand((_room().get_node("GateToCave") as Node2D).global_position)
	await tap("move_up")
	await frames(60)
	check("the other door leads back to Mother's Cave", _path() == CAVE)


## Up in the air, slashing, healing, something in your arms: you finish and land, that's all.
func _scene_in_the_middle_of_things() -> void:
	await _new_game()
	var pebble := _room().get_node("Pebbles/Pebble2") as Node2D
	await _stand(Vector2(pebble.global_position.x - 50.0, 66 * TILE))
	Input.action_press("move_right")
	await tap("arm_%d" % (Game.loadout.find(Tools.NONE) + 1))
	Input.action_release("move_right")
	await until(func() -> bool: return _player().grabbed_by(Game.loadout.find(Tools.NONE)) == pebble, 60)
	_player().health = 2
	var ink := _player().ink
	_player().global_position = Vector2(40.5 * TILE, 58 * TILE)
	await _last_one_dies()
	for key: String in ["move_left", "move_up", "jump", "heal", "arm_1", "arm_2", "dash"]:
		Input.action_press(key)
	await frames(120)
	check("in the air when it starts: you come down and stay there", _player().in_scene and _player().is_on_floor() and absf(_player().global_position.x - 40.5 * TILE) < 40.0)
	check("...no slash, no healing", not _player().slash.visible and _player().state == Player.State.NORMAL and _player().health == 2 and _player().ink == ink)
	check("...and still with the pebble", _player().grabbed_by(Game.loadout.find(Tools.NONE)) == pebble)
	_player().take_damage(1, Vector2.ZERO)
	_player().hit_hazard()
	await frames(30)
	check("nothing hurts you", _player().health == 2 and _player().state == Player.State.NORMAL)
	var t := _room()._relief_t
	get_tree().paused = true
	await frames(60)
	check("it waits while the game's paused", _room()._relief_t == t)
	get_tree().paused = false
	for key: String in ["move_left", "move_up", "jump", "heal", "arm_1", "arm_2", "dash"]:
		Input.action_release(key)
	check("then you're free", await until(func() -> bool: return not _player().in_scene, 600) and Engine.time_scale == 1.0)


## You and the last enemy at the same moment: that's not a win.
func _scene_and_dying() -> void:
	await _new_game()
	await _last_one_dies(func() -> void: _player().take_damage(99, Vector2.ZERO))
	await frames(90)
	check("die together with the last enemy, and it's not over", _path() == CAVE and not Game.recall(CaveExit.CLEARED, false) and not _player().in_scene and Engine.time_scale == 1.0)


## Starting the room over isn't a way to get ahead of them: they set off at once.
func _scene_and_starting_over() -> void:
	await _new_game()
	await _last_one_dies()
	await frames(60)
	Game.restart()
	await frames(30)
	check("start over during the cutscene: you're free, but they're on their way already", _room().is_cleared() and not _player().in_scene and _room().swarm.is_going() and _room().swarm.left() == _room()._all)
	await frames(600)
	await _stand((_room().get_node("GateToCave") as Node2D).global_position)
	await tap("move_up")
	await frames(60)
	check("go away for a while...", _path() == CAVE)
	await frames(750)
	await _stand((get_tree().current_scene.get_node("GateToExit") as Node2D).global_position)
	await tap("move_up")
	await frames(60)
	check("...and they didn't wait for you (%d of %d out)" % [_room().siblings_out(), _room()._all], _path() == EXIT and _room().siblings_out() * 2 > _room()._all)


## Closing the game stops the race, for you and for them.
func _quitting_the_race() -> void:
	await _new_game()
	await _last_one_dies()
	await until(func() -> bool: return _room().siblings_out() > 5, 1800)
	Game.travel(CAVE, "GateToExit", _player())
	await frames(60)
	Game.save_at(get_tree().current_scene.get_node("SaveCave"))
	var out: int = Game.recall(CaveExit.SIBLINGS_OUT, 0)
	Game.to_title()
	await frames(600)
	Game.continue_game()
	await frames(60)
	Game.travel(EXIT, "GateToCave", _player())
	await frames(60)
	check("quit during the race and go on: the fight is won and they're still running (%d, then %d out)" % [out, _room().siblings_out()],
		_room().is_cleared() and not _room().fighting and _room().door.open and _room().siblings_out() >= out and _room().siblings_out() < _room()._all)


# ---------------------------------------------------------------- helpers

## Skips to the end of the fight.
func _last_one_dies(meanwhile := Callable()) -> void:
	_room()._start_fight()
	_room().wave = CaveExit.WAVES.size() - 1
	_room()._spawn_t = -1.0
	if meanwhile.is_valid():
		meanwhile.call()
	await frames(2)


func _bars_in() -> bool:
	return _room()._bars != null and _room()._bars.visible


func check_quietly(ok: bool, what: String) -> void:
	if not ok:
		check(what, false)


func _climb_out() -> void:
	await _stand(Vector2(24 * TILE, 62 * TILE))
	_player().global_position.y = 61 * TILE
	Input.action_press("move_left")
	await frames(20)
	Input.action_press("move_up")
	await until(func() -> bool: return _player().global_position.y < 11.5 * TILE and _player().is_on_floor(), 1500)
	Input.action_release("move_up")
	Input.action_release("move_left")
	await frames(5)


## `floor_at`: where its feet go.
## Hang on a wall for the first time without knowing what to do, and the key shows up.
func _climbing_hint() -> void:
	var me := _player()
	var was := me.global_position
	var key: Label = me.visual._key_hint
	me.global_position = Vector2(22 * TILE + 16, 40 * TILE)
	me.velocity = Vector2.ZERO
	Input.action_press("move_left")
	await until(func() -> bool: return me.state == Player.State.CLING, 60)
	Input.action_release("move_left")
	await frames(30)
	check("on a wall for the first time: no hint yet", me.state == Player.State.CLING and not key.visible)
	await frames(50)
	check("...but there is one if you just hang there (%s)" % key.text, key.visible and key.text == "W")
	Input.action_press("move_up")
	await frames(40)
	Input.action_release("move_up")
	await frames(90)
	check("...climb, and it never comes back", me.state == Player.State.CLING and not key.visible)
	me.state = Player.State.NORMAL
	me.global_position = was
	me.velocity = Vector2.ZERO
	await frames(30)


func _stand(floor_at: Vector2) -> void:
	_player().global_position = floor_at - Vector2(0, 20.5)
	_player().velocity = Vector2.ZERO
	await frames(12)


func _path() -> String:
	return get_tree().current_scene.scene_file_path


func _room() -> CaveExit:
	return get_tree().current_scene as CaveExit


func _player() -> Player:
	return (get_tree().current_scene as Level).player
