extends TestCase
## The way out of Mother's Cave: the siblings, the three waves, the hidden Suckers, and
## whether you're out before most of the others. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/exit_test.tscn

const CAVE := "res://levels/mothers_cave.tscn"
const EXIT := "res://levels/cave_exit.tscn"
const REEF := "res://levels/reef.tscn"
const TILE := 32.0


func _ready() -> void:
	get_tree().current_scene = null
	await _new_game()
	await _siblings()
	await _waves()
	await _hidden()
	await _early()
	await _coming_back()
	await _late()
	finish()


func _new_game() -> void:
	Game.new_game()
	await frames(60)
	Game.unlock(Tools.SLASH)
	Game.travel(EXIT, "GateToCave", _player())
	await frames(60)


func _siblings() -> void:
	var siblings := _room().get_node("Siblings").get_children()
	check("seven siblings are there, you're the eighth", siblings.size() == 7)
	await _stand((siblings[4] as Node2D).global_position)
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
		check("wave %d: eyes in the burrows first" % (wave + 1), _room().wave == wave and _room().burrows.filter(func(h: Hole) -> bool: return h.warning).size() == 3)
		await frames(65)
		var foes := _room()._foes.duplicate()
		var brutes := foes.filter(func(f: Crawler) -> bool: return f.weight == Crawler.Weight.NORMAL).size()
		check("...then three come out%s" % (", one of them a brute" if wave == 2 else ""), foes.size() == 3 and brutes == int(wave == 2))
		check("...none of them on top of you", foes.all(func(f: Crawler) -> bool: return f.global_position.distance_to(_player().global_position) > 100.0))
		await frames(120)
		for i in 3:
			check_quietly(_room().wave == wave and _room().fighting, "the next wave waits for all three")
			if i == 1:
				(foes[i] as Crawler).get_eaten()  # counts too
			else:
				(foes[i] as Crawler).take_hit(999, Vector2.ZERO)
			await frames(3)
	check("beat them all, and the doors open", not _room().fighting and _room().is_cleared() and _room().door.open and _room().gates.all(func(g: Gate) -> bool: return not g.shut))


func _hidden() -> void:
	check("now the hollow wall can break", not _room().hollow.sealed)
	var waiting := _room()._waiting.size()
	await frames(150)
	check("the siblings leave one at a time", _room()._waiting.size() == waiting - 1)
	await _stand(Vector2(52.8 * TILE, 66 * TILE))
	Input.action_press("move_right")
	await tap("arm_%d" % (Game.loadout.find(Tools.SLASH) + 1))
	await frames(25)
	check("a slash opens it", not _room().has_node("HollowWall"))
	await frames(30)
	Input.action_release("move_right")
	Input.action_press("move_right")
	await until(func() -> bool: return _player().global_position.x > 56.2 * TILE, 120)
	check("...and you can walk in", _player().global_position.x > 56.2 * TILE)
	await tap("arm_%d" % (Game.loadout.find(Tools.NONE) + 1))
	Input.action_release("move_right")
	await frames(25)
	check("the Suckers are inside", Game.has(Abilities.WALL_CLING))
	Input.action_press("move_left")
	await until(func() -> bool: return _player().global_position.x < 50.0 * TILE, 200)
	Input.action_release("move_left")
	check("...and out again", _player().global_position.x < 50.0 * TILE)


func _early() -> void:
	var seen := []
	_room().made_it.connect(func(place: int, early: bool) -> void: seen.append([place, early]))
	await _climb_out()
	check("with them you climb all the way up", _player().global_position.y < 12 * TILE and _player().is_on_floor())
	var out := _room().siblings_out()
	check("quick enough, you're out before most of them (%d of 7 out)" % out, out < 4 and seen == [[out + 1, true]])
	check("...which is remembered", Game.recall(CaveExit.OUT_EARLY, false) and Game.recall(CaveExit.PLACE, 0) == out + 1)
	await frames(30)
	check("...and a placeholder says so", "before most" in _room().hud._note.text)


func _coming_back() -> void:
	await until(func() -> bool: return _room().siblings_out() == 4, 1800)
	await _stand((_room().get_node("GateToReef") as Node2D).global_position)
	await tap("move_up")
	await frames(60)
	check("the way on is the reef", _path() == REEF)
	check("no Suckers there any more", not get_tree().current_scene.has_node("PickupWallCling"))
	await _stand((get_tree().current_scene.get_node("GateToCave") as Node2D).global_position)
	await tap("move_up")
	await frames(60)
	check("back again: who's out is gone, the others are still at it", _path() == EXIT and _room().siblings_out() == 4 and _room()._waiting.size() == 3)
	await _stand(Vector2(29 * TILE, 66 * TILE))
	await frames(30)
	check("...and there's no second fight", not _room().fighting and _room().door.open)
	await until(func() -> bool: return _room()._waiting.size() == 1, 2000)
	await frames(1100)
	check("the last one stays a while", _room()._waiting.size() == 1 and _room().siblings_out() == 6)
	await until(func() -> bool: return _room().siblings_out() == 7, 3000)
	check("then you're alone", _room().get_node("Siblings").get_child_count() == 0)
	await _climb_out()
	check("it only counts the first time", Game.recall(CaveExit.OUT_EARLY, false))


func _late() -> void:
	await _new_game()
	check("a new game starts it all over", not _room().is_cleared() and _room()._waiting.size() == 7)
	Game.remember(CaveExit.CLEARED, true)
	Game.remember(CaveExit.SIBLINGS_OUT, 4)
	Game.unlock(Abilities.WALL_CLING)
	Game.travel(EXIT, "GateToCave", _player())
	await frames(60)
	await _climb_out()
	check("when most are out already, you're late", Game.recall(CaveExit.PLACE, 0) >= 5 and not Game.recall(CaveExit.OUT_EARLY, true))
	await _stand((_room().get_node("GateToCave") as Node2D).global_position)
	await tap("move_up")
	await frames(60)
	check("the other door leads back to Mother's Cave", _path() == CAVE)


# ---------------------------------------------------------------- helpers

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
