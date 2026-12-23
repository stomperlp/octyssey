extends TestCase
## Checks what happens after Kresnek is beaten: following it into its cave, and each
## of the choices there, by really going from level to level. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/cave_test.tscn

const DEN := "res://levels/eel_den.tscn"
const CAVE := "res://levels/eel_cave.tscn"


func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	await get_tree().process_frame
	seed(3)
	Game.set_unlocked(Abilities.SQUEEZE, false)
	await _go(DEN)

	# --- beat it and follow it
	await _beat()
	check("beating it is remembered", Game.fate(Eel.KRESNEK) == Eel.Fate.BEATEN)
	await frames(80)  # what it left behind flies past
	var way := _way()
	check("its eyes glow in one of the holes", way != null and way.warning)
	_player().global_position = way.global_position
	await frames(1)
	await tap("move_up")
	check("you can't follow without squeezing", _level() == DEN and not _player().is_hidden())
	await _leave_and_return()
	check("leave without what it left, and it's still there", not _den().fighting and _den().reward.visible and not _den().reward.kept)
	_player().global_position = _den().reward.global_position
	await tap("arm_%d" % (Game.loadout.find(Tools.NONE) + 1))
	await frames(20)
	check("now you can squeeze", Game.has(Abilities.SQUEEZE))
	await _follow()
	check("the hole leads to its cave", _level() == CAVE and _player().visual.visible)
	check("it lies there with a scar over its eye, harmless", _eel().state == Eel.State.RESTING and _eel().visible
		and (_eel().get_node("Head/Visual/JawTop/Scar") as Node2D).visible and not _eel().touch_hurts()
		and _eel().parts().all(func(p: EelSegment) -> bool: return p.collision_layer == 0))
	var health := _player().health
	_player()._invuln_t = 0.0
	_player().global_position = _eel().head.global_position
	await frames(30)
	check("...even if you stand in it", _player().health == health)

	# --- restarting in the middle of a dialog
	(_level_node() as EelCave)._talk()
	await get_tree().process_frame
	var was_paused := get_tree().paused
	get_tree().reload_current_scene()
	await get_tree().scene_changed
	check("a restart during a dialog doesn't leave the game paused", was_paused and not get_tree().paused)
	await frames(10)

	# --- leave it alone
	await _choose(EelCave.LEAVE)
	check("leaving it alone: it stays, and so does its pearl", Game.fate(Eel.KRESNEK) == Eel.Fate.SPARED
		and _eel().state == Eel.State.RESTING and not Game.has(Abilities.PEARL))
	await _through_gate("GateToDen")
	check("the den stays empty", _level() == DEN and not _den().fighting)
	_player().global_position = Vector2(800, 491)
	await frames(60)
	check("...no matter where you go", _den().eel.state == Eel.State.ASLEEP and not _den().gate.shut)
	await _follow()
	check("you can come back", _level() == CAVE and _eel().state == Eel.State.RESTING)

	# --- challenge it again
	await _choose(EelCave.CHALLENGE)
	await frames(60)
	check("challenging it takes you back to the den", _level() == DEN and _den().fighting and _den().eel.desperate)
	check("...where it's much tougher (%d health)" % _den().eel.max_health, _den().eel.max_health == 240 and _den().eel.angry and _den().eel.tempo() > 1.0)
	_player().global_position = Vector2(700, 491)
	await frames(10)
	check("...and the door shuts again", _den().gate.shut and _den().eel.state != Eel.State.ASLEEP)
	_player()._invuln_t = 0.0
	_player().take_damage(99, Vector2.ZERO)
	await frames(40)
	check("lose, and it gets away", Game.fate(Eel.KRESNEK) == Eel.Fate.ESCAPED and not _den().fighting and not _den().gate.shut)
	check("...you're told so", (_level_node() as Level).hud._note.text == BossArena.PLACEHOLDER_GONE)
	var blocked := get_tree().get_nodes_in_group("holes").filter(func(h: Hole) -> bool: return h.blocked)
	check("...and the way to its cave is blocked", _way() == null and blocked.size() == 1 and blocked[0].get_node("Visual/Rubble").visible)
	_player().global_position = blocked[0].global_position + blocked[0].out * 40.0
	await frames(1)
	await tap("move_up")
	await frames(60)
	check("...even if you can squeeze", _level() == DEN and not _player().is_hidden())
	_player().global_position = Vector2(700, 491)
	await frames(60)
	check("...and nobody comes to fight", _den().eel.state == Eel.State.ASLEEP and not _den().gate.shut)
	await _leave_and_return()
	check("it stays that way", _way() == null and not _den().fighting and (_level_node() as Level).hud._note.text == "")

	# --- both at once
	await _rematch()
	_den().eel._hit_t = 0.0
	_den().eel.take_damage(999)
	_player()._invuln_t = 0.0
	_player().take_damage(99, Vector2.ZERO)
	check("dying while it dies still counts as a win", Game.fate(Eel.KRESNEK) == Eel.Fate.DEAD)
	await frames(60)

	# --- win it
	await _rematch()
	var before := _den().eel.tempo()
	_den().eel._hit_t = 0.0
	_den().eel.take_damage(125)
	check("below half health it's faster still", _den().eel.tempo() > before)
	_den().eel._hit_t = 0.0
	_den().eel.take_damage(999)
	check("this time it doesn't flee", _den().eel.state == Eel.State.DYING)
	await frames(2)
	check("...that counts already, but the door stays shut until it's gone", Game.fate(Eel.KRESNEK) == Eel.Fate.DEAD and _den().gate.shut)
	await until(func() -> bool: return _den().eel.state == Eel.State.GONE, 300)
	check("...it dies, and the door opens", Game.fate(Eel.KRESNEK) == Eel.Fate.DEAD and not _den().gate.shut and not _den().eel.visible)
	await _leave_and_return()
	check("dead is dead", not _den().fighting and _way() == null)

	# --- rob it
	Game.set_fate(Eel.KRESNEK, Eel.Fate.BEATEN)
	await _leave_and_return()
	await _follow()
	var most := _player().max_health
	await _choose(EelCave.ROB)
	await until(func() -> bool: return _eel().state == Eel.State.GONE, 400)
	check("robbing it gets you its pearl, and it's gone", Game.has(Abilities.PEARL) and _eel().state == Eel.State.GONE and not (_level_node() as EelCave).pearl.visible)
	check("...worth one more mask", _player().max_health == most + 1 and (_level_node() as Level).hud._masks.size() == most + 1)
	await _through_gate("GateToDen")
	check("...also in the next room", _player().max_health == most + 1 and _player().health <= most + 1)
	check("...and there's no way back in", _way() == null and not _den().fighting)
	await _quitting()
	finish()


## In a real, saved game: quit at the worst moments, and go on.
func _quitting() -> void:
	Game.new_game()
	await _arrived()
	await _travel("res://levels/combat_room.tscn", "GateToEel")
	Game.save_at(_level_node().get_node("SaveEel"))
	await _travel(DEN, "GateToArena")
	_player()._invuln_t = 999.0
	_player().global_position = Vector2(700, 491)
	await until(func() -> bool: return _den().eel.state == Eel.State.STALK, 400)
	_den().eel._hit_t = 0.0
	_den().eel.take_damage(999)
	await frames(5)
	check("it's beaten and about to flee", _den().eel.state == Eel.State.FLEEING and _den().gate.shut)
	_player()._invuln_t = 0.0
	_player().take_damage(99, Vector2.ZERO)
	await _arrived()
	check("die before it's gone, and you've still won", Game.fate(Eel.KRESNEK) == Eel.Fate.BEATEN)
	await _quit_and_go_on()
	await _travel(DEN, "GateToArena")
	check("...also after quitting, and what it left is there", not _den().fighting and _way() != null and _den().reward.visible and _den().reward.reachable)

	Game.unlock(Abilities.SQUEEZE)
	await _travel(CAVE, "GateToDen")
	await _choose(EelCave.ROB)
	await _quit_and_go_on()
	check("rob it and quit right away: the pearl is yours", Game.fate(Eel.KRESNEK) == Eel.Fate.ROBBED and Game.has(Abilities.PEARL) and _player().max_health == 4)

	for win: bool in [true, false]:
		Game.set_fate(Eel.KRESNEK, Eel.Fate.REMATCH)
		await _travel(DEN, "GateToArena")
		_player()._invuln_t = 999.0
		_player().global_position = Vector2(700, 491)
		await until(func() -> bool: return _den().eel.state == Eel.State.STALK, 400)
		if win:
			_den().eel._hit_t = 0.0
			_den().eel.take_damage(999)
			await frames(5)
			await _quit_and_go_on()
			check("win the last fight and quit before it has fallen apart: it's dead", Game.fate(Eel.KRESNEK) == Eel.Fate.DEAD)
		else:
			_player()._invuln_t = 0.0
			_player().take_damage(99, Vector2.ZERO)
			await _arrived()
			await _quit_and_go_on()
			check("lose it and quit without resting: it got away", Game.fate(Eel.KRESNEK) == Eel.Fate.ESCAPED)


func _quit_and_go_on() -> void:
	Game.to_title()
	await _arrived()
	Game.continue_game()
	await _arrived()


func _travel(level: String, gate: String) -> void:
	Game.travel(level, gate, _player())
	await _arrived()


func _arrived() -> void:
	await until(func() -> bool: return not Game.is_travelling())
	await frames(20)


## Straight into the second fight.
func _rematch() -> void:
	Game.set_fate(Eel.KRESNEK, Eel.Fate.REMATCH)
	await _leave_and_return()
	_player()._invuln_t = 999.0
	_player().global_position = Vector2(700, 491)
	await until(func() -> bool: return _den().eel.state == Eel.State.STALK, 400)


func _beat() -> void:
	_player()._invuln_t = 999.0
	_player().global_position = Vector2(700, 491)
	await until(func() -> bool: return _den().eel.state == Eel.State.STALK, 400)
	_den().eel._hit_t = 0.0
	_den().eel.take_damage(999)
	await until(func() -> bool: return _den().eel.state == Eel.State.GONE, 600)


## Into the hole with the eyes in it.
func _follow() -> void:
	_player().global_position = _way().global_position + _way().out * 40.0
	await frames(1)
	await tap("move_up")
	await frames(60)


## Talks to it and answers with the keys.
func _choose(answer: int) -> void:
	_player().global_position = (_level_node() as EelCave).spot.global_position + Vector2(0, -21)
	await frames(10)
	await tap("move_up")
	check("up talks to it", get_tree().paused and _dialog() != null)
	for i in 40:
		if _dialog()._answers.visible:
			break
		await _menu_tap("jump")
	for i in answer:
		await _menu_tap("move_down")
	await _menu_tap("jump")
	await _menu_tap("jump")
	check("...and the game waits for the reply too", get_tree().paused and _dialog() != null)
	for i in 60:
		if not get_tree().paused and _dialog() == null:
			break
		await _menu_tap("jump")
	await frames(3)


func _dialog() -> Dialog:
	for thing in _level_node().get_children():
		if thing is Dialog and not thing.is_queued_for_deletion():
			return thing
	return null


## Dialogs run while the game is paused, on idle frames.
func _menu_tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame
	await get_tree().process_frame


func _leave_and_return() -> void:
	await _go("res://levels/combat_room.tscn")
	await _go(DEN)


func _go(level: String) -> void:
	get_tree().change_scene_to_file(level)
	await get_tree().scene_changed
	await frames(10)


func _through_gate(gate: String) -> void:
	_player().global_position = _level_node().get_node(gate).global_position + Vector2(0, -21)
	await frames(10)
	await tap("move_up")
	await frames(60)


func _way() -> Hole:
	for hole: Hole in get_tree().get_nodes_in_group("holes"):
		if hole.target_level != "":
			return hole
	return null


func _level_node() -> Node:
	return get_tree().current_scene


func _level() -> String:
	return _level_node().scene_file_path


func _den() -> BossArena:
	return _level_node() as BossArena


func _eel() -> Eel:
	return _level_node().get_node("Eel")


func _player() -> Player:
	return _level_node().get_node("Player")
