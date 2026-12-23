extends TestCase
## Checks things behind the scenes that are easy to break without noticing: pausing,
## things happening twice in one frame, and restarting at an awkward moment. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/upkeep_test.tscn

const TEST_ROOM := "res://tests/test_room.tscn"
const ARENA := "res://levels/combat_room.tscn"


func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	await get_tree().process_frame
	await _pausing()
	await _twice_in_one_frame()
	await _restarting()
	finish()


func _pausing() -> void:
	await _go(TEST_ROOM)
	var snack := (load("res://world/snack.tscn") as PackedScene).instantiate() as Snack
	snack.respawn_time = 0.5
	_level().add_child(snack)
	await frames(2)
	snack.get_eaten()
	get_tree().paused = true
	await get_tree().create_timer(1.5).timeout
	check("nothing grows back while the game is paused", not snack.visible)
	get_tree().paused = false
	await frames(45)
	check("...but it does afterwards", snack.visible)


func _twice_in_one_frame() -> void:
	await _go(TEST_ROOM)
	var crawler := (load("res://tests/dummies/small.tscn") as PackedScene).instantiate() as Creature
	crawler.position = Vector2(300, 600)
	_level().add_child(crawler)
	await frames(3)
	var before := _snacks()
	crawler.take_hit(99, Vector2.RIGHT)
	crawler.take_hit(99, Vector2.RIGHT)
	await frames(2)
	var dropped := _snacks() - before
	check("killed by two things at once, it only dies once (%d snacks)" % dropped,
		dropped == Creature.SNACKS_DROPPED[Creature.Weight.SMALL])

	var pebble := (load("res://world/pebble.tscn") as PackedScene).instantiate() as Pebble
	pebble.position = Vector2(300, 600)
	_level().add_child(pebble)
	await frames(3)
	pebble.grab()
	pebble.release_hold()
	pebble.grab()
	await frames(3)
	check("dropped and caught in one go, a pebble stays caught", pebble.is_held() and pebble.freeze)
	pebble.release_hold()
	await frames(3)
	check("...and falls when it's let go", not pebble.freeze)


func _restarting() -> void:
	await _go(TEST_ROOM)
	Game.restart()
	Game.restart()
	Game.travel(ARENA, "GateToReef", _player())
	await frames(60)
	check("restarting twice, or while going through a door, is just one restart", _path() == TEST_ROOM and not get_tree().paused)

	Game.set_unlocked(Abilities.PEARL, true)
	_player().health = _player().max_health
	Game.travel(ARENA, "GateToReef", _player())
	Game.set_unlocked(Abilities.PEARL, false)
	await frames(60)
	check("health never goes over the maximum on the way", _path() == ARENA and _player().health == _player().max_health)


func _snacks() -> int:
	return _level().get_children().filter(func(n: Node) -> bool: return n is Snack and not n.is_queued_for_deletion()).size()


func _go(level: String) -> void:
	get_tree().change_scene_to_file(level)
	await get_tree().scene_changed
	await frames(10)


func _level() -> Node:
	return get_tree().current_scene


func _path() -> String:
	return _level().scene_file_path


func _player() -> Player:
	return _level().get_node("Player")
