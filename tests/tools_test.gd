extends TestCase
## Checks throwing the tools in your arms, and getting them back (see ThrownTool). Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/tools_test.tscn

const FLOOR := 23 * 32

var level: Level
var player: Player


func _ready() -> void:
	level = (load("res://tests/test_room.tscn") as PackedScene).instantiate()
	add_child(level)
	player = level.player
	for thing in level.get_children():
		if thing is Creature:
			thing.free()
	await frames(30)
	_equip()
	await _throwing()
	await _fetching()
	await _hitting()
	await _never_lost()
	await _menu()
	finish()


func _equip() -> void:
	for slot in 4:
		Game.equip(slot, [Tools.SHIELD, Tools.SLASH, Tools.NONE, Tools.NONE][slot])


func _throwing() -> void:
	await _stand(8)
	await tap("arm_2")
	check("without the key, the slash just slashes", _out(Tools.SLASH) == null and player.slash.cooldown > 0.0)
	await frames(30)
	Input.action_press("throw_tool")
	Input.action_press("arm_2")
	await frames(3)
	var blade := _out(Tools.SLASH)
	check("with it, the slash is in your arm, winding up", blade != null and player.grabbed_by(1) == blade and player.carrying.charging(blade) != null and player.slash.active_t <= 0.0)
	Input.action_release("throw_tool")
	await frames(25)
	check("...three clicks, also without the key", player._arms[1].clicks == ThrowCharge.CLICKS and blade.is_held())
	var from := blade.global_position.x
	Input.action_release("arm_2")
	await frames(2)
	check("let go and it flies", blade.is_flying() and not blade.is_held() and blade.linear_velocity.x > 500.0)
	check("the slot is a bare tentacle now, and still the slash's", player._arms[1].tool == Tools.NONE and Game.loadout[1] == Tools.SLASH)
	check("...which you can see", level.hud._arm_slots[1]._away.visible and not level.hud._arm_slots[0]._away.visible)
	await frames(90)
	var full := blade.global_position.x - from
	await _fetch("arm_3", blade)

	await _stand(8)
	await _throw("arm_2", 2)
	blade = _out(Tools.SLASH)
	from = blade.global_position.x
	await frames(90)
	check("a tap throws it less far (%.0f, not %.0f px)" % [blade.global_position.x - from, full], blade.global_position.x - from < full * 0.7)
	await _fetch("arm_3", blade)

	await _stand(8)
	await _throw("arm_1", 40)
	check("the shield can be thrown too, and then blocks nothing", _out(Tools.SHIELD) != null and player._arms[0].tool == Tools.NONE)
	_out(Tools.SHIELD).teleport(Vector2(26 * 32, FLOOR - 11))  # (or it'd fetch it right away)
	Input.action_press("arm_1")
	await frames(3)
	check("...its arm grabs instead", not player.shield.is_up and player._arms[0].state != Arm.State.IDLE)
	Input.action_release("arm_1")
	await frames(60)
	await _throw("arm_2", 30)
	check("both at once: four bare tentacles", player._arms.all(func(a: Arm) -> bool: return a.tool == Tools.NONE) and _lying() == 2)
	await frames(90)
	await _fetch("arm_4", _out(Tools.SHIELD))
	await _fetch("arm_4", _out(Tools.SLASH))
	check("...and both back", _all_back())


func _fetching() -> void:
	for arm in ["arm_1", "arm_2", "arm_3", "arm_4"]:
		await _stand(8)
		if arm == "arm_1":
			await _throw("arm_1", 2)  # (so that one's bare)
			await frames(60)
		await _throw("arm_2", 2)
		await frames(80)
		await _fetch(arm, _out(Tools.SLASH))
		check("fetched with %s: back in its own slot" % arm, player._arms[1].tool == Tools.SLASH and _out(Tools.SLASH) == null and Game.loadout[1] == Tools.SLASH)
		if arm == "arm_1":
			await _fetch("arm_3", _out(Tools.SHIELD))
	check("...and the hotbar shows it", not level.hud._arm_slots[1]._away.visible)
	await _stand(8)
	await frames(30)
	await tap("arm_2")
	check("it slashes again", player.slash.cooldown > 0.0)

	# --- its arm is busy when it comes back
	await _stand(8)
	await frames(30)
	await _throw("arm_2", 2)
	await frames(80)
	var pebble := (load("res://world/pebble.tscn") as PackedScene).instantiate() as Pebble
	level.add_child(pebble)
	pebble.teleport(player.global_position + Vector2(0, -30))
	player.carrying.attach(player._arms[1], pebble)
	pebble.grab()
	await frames(20)
	check("the free slot carries a pebble", player.grabbed_by(1) == pebble)
	await _fetch("arm_3", _out(Tools.SLASH))
	check("...and drops it when its tool is back", player._arms[1].tool == Tools.SLASH and player.grabbed_by(1) == null and not pebble.is_held())
	pebble.queue_free()

	# --- let go on the way
	await _stand(8)
	await _throw("arm_2", 20)
	await frames(80)
	var blade := _out(Tools.SLASH)
	player.carrying.attach(player._arms[2], blade)
	blade.grab()
	await frames(1)
	player.tentacles.cancel()
	await frames(3)
	check("dropped while fetching it, it stays there", is_instance_valid(blade) and not blade.is_held() and _out(Tools.SLASH) == blade)
	await _fetch("arm_3", blade)


func _hitting() -> void:
	for case: Array in [["arm_2", Tools.SLASH, player.attack_damage], ["arm_1", Tools.SHIELD, 3]]:
		await _stand(8)
		var foe := (load("res://enemies/waddler.tscn") as PackedScene).instantiate() as Creature
		level.add_child(foe)
		foe.global_position = player.global_position + Vector2(170, 4)
		foe.set_physics_process(false)
		var before := foe.health
		await _throw(case[0], 32)
		await frames(50)
		check("the %s hurts what it hits, once (%d)" % [case[1], before - foe.health], before - foe.health == case[2])
		check("...and doesn't break", is_instance_valid(_out(case[1])) and not _out(case[1]).is_flying())
		foe.free()
		await _fetch("arm_3", _out(case[1]))
	for kind: Breakable.Kind in [Breakable.Kind.WEAK, Breakable.Kind.NORMAL, Breakable.Kind.STRONG]:
		for case: Array in [["arm_2", Tools.SLASH, Breakable.Kind.NORMAL], ["arm_1", Tools.SHIELD, Breakable.Kind.WEAK]]:
			await _stand(8)
			var wall := (load("res://world/breakable.tscn") as PackedScene).instantiate() as Breakable
			wall.kind = kind
			level.add_child(wall)
			wall.global_position = Vector2(player.global_position.x + 150, FLOOR)
			await _throw(case[0], 32)
			await frames(50)
			check("the %s against a %s wall" % [case[1], Breakable.Kind.keys()[kind]], wall.hits == int(kind <= case[2]))
			wall.free()
			await _fetch("arm_3", _out(case[1]))


func _never_lost() -> void:
	await _stand(8)
	Input.action_press("throw_tool")
	Input.action_press("arm_2")
	await frames(6)
	player._invuln_t = 0.0
	player.take_damage(1, player.global_position + Vector2(30, 0))
	await frames(3)
	check("hit while winding up: it's back in its slot", _all_back())
	Input.action_release("arm_2")
	Input.action_release("throw_tool")
	await frames(60)

	await _stand(8)
	await _throw("arm_2", 2)
	await frames(20)
	_out(Tools.SLASH).teleport(level.terrain.get_bounds().end + Vector2(60, 60))
	await frames(4)
	check("out of the room: it comes back", _all_back())

	await _stand(8)
	await _throw("arm_2", 2)
	await frames(60)
	var spikes := Spikes.new()
	var box := CollisionShape2D.new()
	box.shape = RectangleShape2D.new()
	(box.shape as RectangleShape2D).size = Vector2(60, 40)
	spikes.add_child(box)
	level.add_child(spikes)
	spikes.global_position = _out(Tools.SLASH).global_position
	await frames(60)
	check("in spikes it stays for a moment", _out(Tools.SLASH) != null)
	await frames(int(Pebble.LOST_AFTER * 60.0))
	check("...then it comes back", _all_back())
	spikes.free()

	Game.set_unlocked(Abilities.TENTACLE, false)
	await _stand(8)
	await _throw("arm_2", 5)
	check("without tentacles to fetch it you can't throw it", _all_back())
	Game.unlock(Abilities.TENTACLE)
	await frames(30)


func _menu() -> void:
	await _stand(8)
	await _throw("arm_2", 2)
	await frames(60)
	Game.equip(3, Tools.SLASH)
	await frames(2)
	check("give it another slot meanwhile...", player._arms[3].tool == Tools.NONE and player._arms[1].tool == Tools.NONE and _lying() == 1)
	await _fetch("arm_2", _out(Tools.SLASH))
	check("...and that's where it goes", player._arms[3].tool == Tools.SLASH and player._arms[1].tool == Tools.NONE)
	await _throw("arm_4", 2)
	await frames(60)
	Game.equip(3, Tools.NONE)
	await frames(3)
	check("take it out of its slot, and it's put away", player.carrying.tools_out.is_empty() and _lying() == 0)
	Game.equip(1, Tools.SLASH)
	await frames(2)
	check("...ready to be used again", player._arms[1].tool == Tools.SLASH)
	Input.action_press("throw_tool")
	Input.action_press("arm_2")
	await frames(5)
	Game.equip(1, Tools.NONE)
	await frames(3)
	check("also while it's in your arm", player.carrying.tools_out.is_empty() and _lying() == 0 and player.grabbed_by(1) == null)
	Input.action_release("arm_2")
	Input.action_release("throw_tool")
	_equip()
	await _stand(8)
	await _throw("arm_2", 2)
	await frames(30)
	var saved := Game.loadout.duplicate()
	level.queue_free()
	await frames(3)
	level = (load("res://tests/test_room.tscn") as PackedScene).instantiate()
	add_child(level)
	player = level.player
	await frames(10)
	check("in the next room you have it again", Game.loadout == saved and _all_back())


# ---------------------------------------------------------------- helpers

func _stand(tile: int) -> void:
	player.tentacles.cancel()
	player.health = player.max_health
	player.global_position = Vector2(tile * 32, FLOOR - 21)
	player.velocity = Vector2.ZERO
	player.facing = 1
	player.state = Player.State.NORMAL
	await frames(25)


## Holds the key and the arm for so many frames, then lets go.
func _throw(arm: String, held: int) -> void:
	Input.action_press("throw_tool")
	await hold(arm, held)
	Input.action_release("throw_tool")
	await frames(2)


## Goes next to it and gets it with this arm.
func _fetch(arm: String, thing: ThrownTool) -> void:
	if thing == null:
		check("something to fetch", false)
		return
	thing.teleport(Vector2(clampf(thing.global_position.x, 4 * 32, 12 * 32), FLOOR - 11))
	await frames(5)
	player.global_position = Vector2(thing.global_position.x - 60, FLOOR - 21)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await frames(30)
	var tool := thing.tool
	await tap(arm)
	if not await until(func() -> bool: return _out(tool) == null, 90):
		check("%s fetches the %s" % [arm, tool], false)
	await frames(20)


func _out(tool: StringName) -> ThrownTool:
	return player.carrying.tools_out.get(tool)


func _lying() -> int:
	return get_tree().get_nodes_in_group(ThrownTool.GROUP).filter(func(t: Node) -> bool: return not t.is_queued_for_deletion()).size()


func _all_back() -> bool:
	return player.carrying.tools_out.is_empty() and _lying() == 0 and player._arms[0].tool == Tools.SHIELD and player._arms[1].tool == Tools.SLASH
