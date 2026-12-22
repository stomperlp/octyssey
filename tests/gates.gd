extends Node
## Checks the doors between levels by really switching scenes. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/gates.tscn

const MAIN := "res://main.tscn"
const ARENA := "res://combat_room.tscn"
const BOSS := "res://boss_arena.tscn"

var failures := 0


func _ready() -> void:
	# Step out of the current scene, so changing levels doesn't free the test
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	await get_tree().process_frame
	get_tree().change_scene_to_file(MAIN)
	await get_tree().scene_changed
	await _frames(30)
	var spawn := _player().global_position
	_check("a fresh start uses the Player node's spot", spawn.distance_to(Vector2(112, 715.5)) < 5.0)

	# --- up does nothing away from the door
	await _tap_up()
	_check("pressing up elsewhere does nothing", _level() == MAIN)

	# --- walk to the door, prompt shows, go through
	await _walk_to("GateToArena")
	var gate := get_tree().current_scene.get_node("GateToArena") as Gate
	_check("standing at the door shows the prompt (%s)" % gate._prompt.text, gate._prompt.visible)
	_player().health = 3
	_player().ink = 40.0
	await _tap_up()
	_check("pressing up goes to the second level", _level() == ARENA)
	_check("...and comes out of its door", _at_gate("GateToReef"))
	_check("...with the same health and ink (%d, %.0f)" % [_player().health, _player().ink],
		_player().health == 3 and is_equal_approx(_player().ink, 40.0))
	var lit := 0
	for mask in (get_tree().current_scene.get_node("Hud") as Hud)._masks:
		lit += 1 if mask.color == Hud.MASK_FULL else 0
	_check("...and the HUD agrees (%d masks)" % lit, lit == 3)
	_check("the screen fades back in and the game runs", Game._fade.color.a < 0.01 and not get_tree().paused)

	# --- nothing jumps you at the door
	await _frames(120)
	_check("it's safe to stand at the door for a moment", _player().health == 3)

	# --- dying puts you back at the door with full health
	_player()._invuln_t = 0.0
	_player().take_damage(3, Vector2.ZERO)
	await _frames(40)
	_check("dying restarts the level at the door, healed", _level() == ARENA and _at_gate("GateToReef")
		and _player().health == _player().max_health)

	# --- on to the boss, die there, and leave again
	_player().global_position = get_tree().current_scene.get_node("GateToEel").global_position + Vector2(0, -21)
	_player()._invuln_t = 60.0
	await _frames(20)
	await _tap_up()
	_check("the far door leads to the boss", _level() == BOSS and _at_gate("GateToArena"))
	Input.action_press("move_right")
	await _frames(60)
	Input.action_release("move_right")
	var eel := get_tree().current_scene.get_node("Eel") as Eel
	_check("walking away from the door starts the fight", eel.state != Eel.State.ASLEEP)
	_player()._invuln_t = 0.0
	_player().take_damage(5, Vector2.ZERO)
	await _frames(40)
	eel = get_tree().current_scene.get_node("Eel")
	_check("dying puts you back at its door, with the eel asleep", _level() == BOSS and _at_gate("GateToArena") and eel.state == Eel.State.ASLEEP)
	await _tap_up()
	_check("...so you can leave", _level() == ARENA and _at_gate("GateToEel"))
	_player().global_position = Vector2(120, 459)
	await _frames(20)

	# --- and back again
	await _walk_to("GateToReef")
	await _tap_up()
	_check("the door leads back to the first level", _level() == MAIN and _at_gate("GateToArena"))

	print("\n%s (%d failure%s)" % ["PASS" if failures == 0 else "FAIL", failures, "" if failures == 1 else "s"])
	get_tree().quit(1 if failures else 0)


func _level() -> String:
	return get_tree().current_scene.scene_file_path


func _player() -> Player:
	return get_tree().current_scene.get_node("Player")


func _at_gate(gate: String) -> bool:
	var to: Vector2 = _player().global_position - get_tree().current_scene.get_node(gate).global_position
	return absf(to.x) < 12.0 and absf(to.y + 20.5) < 3.0 and _player().is_on_floor()


func _walk_to(gate: String) -> void:
	var x: float = get_tree().current_scene.get_node(gate).global_position.x
	for i in 200:
		var dx := x - _player().global_position.x
		if absf(dx) < 10.0:
			break
		var key := "move_right" if dx > 0.0 else "move_left"
		Input.action_press(key)
		await get_tree().physics_frame
		Input.action_release(key)
	await _frames(20)


## Tap up and give a level change time to finish.
func _tap_up() -> void:
	Input.action_press("move_up")
	await _frames(3)
	Input.action_release("move_up")
	await _frames(60)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(what: String, ok: bool) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1
