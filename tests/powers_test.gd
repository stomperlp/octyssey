extends TestCase
## Checks how abilities and tools are gained (Unlocks, Pickup, the menu and the debug
## panel) and how the octopus gets around in holes. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/powers_test.tscn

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
	await _gaining()
	await _debug_panel()
	await _tunnels()
	await _in_the_way()
	finish()


func _gaining() -> void:
	check("a room run on its own gives you everything but the pearl", Unlocks.all().all(func(what: StringName) -> bool:
		return Game.has(what) == (what != Abilities.PEARL)))
	check("everything has a name and says how to use it, with real keys", Unlocks.all().all(func(what: StringName) -> bool:
		return Unlocks.title(what) != "" and Unlocks.how_to(what) != "" and not "{" in Unlocks.how_to(what)))
	var pickups: Array[Pickup] = []
	for thing in level.get_children():
		if thing is Pickup:
			pickups.append(thing)
	check("what you have already isn't lying around (%d pickups)" % pickups.size(),
		pickups.size() == 3 and pickups.all(func(p: Pickup) -> bool: return not p.visible))

	# --- without them
	for pickup in pickups:
		Game.set_unlocked(pickup.gives, false)
	await frames(2)
	check("what you don't have is", pickups.all(func(p: Pickup) -> bool: return p.visible))
	check("a tool you lose leaves your arm bare", Game.loadout[0] == Tools.NONE)
	Game.set_unlocked(Abilities.FOURTH_ARM, false)
	Game.equip(1, Tools.NONE)
	Game.equip(2, Tools.SLASH)
	Game.equip(3, Tools.SLASH)
	check("no tool for an arm you don't have", Game.arm_count() == 3 and Game.loadout[2] == Tools.SLASH and player._arms[3].tool == Tools.LOCKED
		and not level.hud._arm_slots[3].visible)
	Game.set_unlocked(Abilities.THIRD_ARM, false)
	check("lose an arm, and its tool moves to another", Game.loadout[2] == Tools.NONE and Game.loadout[1] == Tools.SLASH)
	Game.unlock(Abilities.THIRD_ARM)
	Game.unlock(Abilities.FOURTH_ARM)
	check("four arms again", Game.arm_count() == 4 and player._arms[3].tool == Tools.NONE and level.hud._arm_slots[3].visible)
	Game.equip(2, Tools.SHIELD)
	check("...and can't be equipped", Tools.SHIELD not in Game.loadout)
	var game_menu := Game.get_node("GameMenu") as GameMenu
	var menu := game_menu.tools
	game_menu.open(menu)
	check("the menu only shows what you have", not menu._tools[1].visible and menu._tools[0].visible
		and "Squeeze" in menu._abilities.text and not "Float" in menu._abilities.text)
	game_menu.close()
	player.global_position = Vector2(300, 170)
	await frames(1)
	Input.action_press("dash")
	await frames(3)
	Input.action_release("dash")
	check("no dash without the ability", player.state == Player.State.NORMAL)

	# --- and getting them
	for pickup in pickups:
		player.global_position = pickup.global_position
		await frames(4)
		check("touching it does nothing", not Game.has(pickup.gives))
		player.global_position = pickup.global_position
		await tap("arm_%d" % (Game.loadout.find(Tools.NONE) + 1))
		await frames(12)
		check("a tentacle gives you: %s" % Unlocks.title(pickup.gives), Game.has(pickup.gives) and not pickup.visible)
	check("a new tool goes into its arm from settings.cfg", Game.loadout[0] == Tools.SHIELD)
	var had := Game.loadout.duplicate()
	Game.set_unlocked(Tools.SHIELD, false)
	Game.set_unlocked(Abilities.THIRD_ARM, false)
	Game.set_unlocked(Abilities.FOURTH_ARM, false)
	Game.equip(1, Tools.SLASH)
	Game.set_unlocked(Tools.SHIELD, true)
	check("...but never into your last bare arm", Game.loadout[0] == Tools.NONE and Tools.SHIELD not in Game.loadout)
	Game.set_unlocked(Abilities.THIRD_ARM, true)
	Game.set_unlocked(Abilities.FOURTH_ARM, true)
	Game.loadout = had
	Game.loadout_changed.emit()
	await frames(20)
	check("...and a note says how it works", level.hud._note.modulate.a > 0.5 and Unlocks.title(Tools.SHIELD) in level.hud._note.text)


func _debug_panel() -> void:
	check("nothing covers the screen until you ask for it", not Debug.visible)
	press_key(KEY_F1)
	await frames(2)
	check("the debug panel opens", Debug.visible)
	var last := Unlocks.all().size()
	press_key(Debug.ROW_KEYS[last - 1])
	check("its number keys take things away", not Game.has(Unlocks.all()[last - 1]))
	press_key(Debug.ROW_KEYS[last - 1])
	check("...and give them back", Game.has(Unlocks.all()[last - 1]))
	press_key(KEY_F1)
	press_key(KEY_1)
	check("closed, the number keys do nothing", not Debug.visible and Game.has(Unlocks.all()[0]))
	press_key(KEY_R)
	check("...and R doesn't restart the room", not Game.is_travelling())


func _tunnels() -> void:
	# --- a tunnel with two ends takes you straight through
	var outside := level.get_node("NookOutside") as Hole
	var inside := level.get_node("NookInside") as Hole
	player.global_position = outside.global_position + Vector2(0, 10)
	await frames(1)
	await tap("move_up")
	check("up at a hole slips you in", player.is_hidden() and not player.visual.visible)
	await until(func() -> bool: return not player.is_hidden(), 120)
	check("...and out of the other end", player.global_position.distance_to(inside.global_position) < 30.0 and player.visual.visible)
	await frames(100)
	check("...on your feet in there", player.is_on_floor() and player.global_position.y < 5 * 32 and player.global_position.x > 118 * 32)

	# --- with more, you choose
	var start := level.get_node("TunnelStart") as Hole
	var top := level.get_node("TunnelTop") as Hole
	var arena := level.get_node("TunnelArena") as Hole
	player.global_position = Vector2(368, 715)
	await frames(10)
	check("a hole you can enter lights up", start._hinting)
	await tap("arm_3")
	await frames(2)
	await tap("move_up")
	await frames(20)
	check("with several ends you wait inside", player.hole() == start)
	check("...with your arms pulled in", player.busy_arms() == 0 and player._arms.all(func(a: Arm) -> bool: return not a.line.visible))
	player.health = 5
	player.take_damage(1, Vector2.ZERO)
	check("...where nothing can hurt you", player.health == 5)
	Input.action_press("move_up")
	Input.action_press("move_right")
	await until(func() -> bool: return player.hole() == top, 120)
	Input.action_release("move_up")
	Input.action_release("move_right")
	check("point at another one to go there", player.hole() == top)
	await tap("jump")
	await frames(1)
	check("jump to come out", not player.is_hidden() and player.velocity.y < 0.0 and player.collision_layer == Player.LAYER_PLAYER)
	await until(player.is_on_floor, 240)
	check("...onto the ledge up there", player.is_on_floor() and player.global_position.y < 200.0)

	player.squeezing.cooldown = 0.0
	player.global_position = arena.global_position
	await frames(1)
	await tap("move_up")
	for hole: Hole in [start, top, arena]:
		player.squeezing.inside_t = player.hole_max_time - 0.1
		player.squeezing._squeeze_to(hole)
		await until(func() -> bool: return player.hole() == hole, 240)
	check("every hole gives you a new breath", player.is_hidden() and player.squeezing.inside_t < 0.1)
	await until(func() -> bool: return not player.is_hidden(), 240)
	check("you can't stay in there forever", not player.is_hidden() and player.squeezing.inside_t >= player.hole_max_time)
	await frames(60)

	# --- it takes the ability
	Game.set_unlocked(Abilities.SQUEEZE, false)
	player.global_position = Vector2(368, 715)
	await frames(10)
	await tap("move_up")
	check("without the ability it's just a hole", not player.is_hidden() and not start._hinting)
	Game.set_unlocked(Abilities.SQUEEZE, true)


## Things that could go wrong on the way in.
func _in_the_way() -> void:
	# Carrying something
	var pebble := (load("res://world/pebble.tscn") as PackedScene).instantiate() as Pebble
	pebble.position = Vector2(330, 725)
	level.add_child(pebble)
	player.global_position = Vector2(368, 715)
	player.facing = -1
	await frames(20)
	await tap("arm_3")
	await frames(20)
	var held := pebble.is_held()
	await tap("move_up")
	await frames(3)
	check("you drop what you carry", held and player.is_hidden() and not pebble.is_held())
	await tap("jump")
	await frames(60)
	# Dropping through a plank just before
	player._drop_t = 0.2
	player.squeezing.cooldown = 0.0
	player.global_position = Vector2(368, 700)
	await tap("move_up")
	await frames(30)
	check("nothing makes you solid again while you're inside", player.is_hidden() and player.collision_mask == 0)
	# A dash in the last moment
	await tap("jump")
	await frames(60)
	player.ink = 100.0
	Input.action_press("dash")
	await frames(2)
	Input.action_release("dash")
	await tap("move_up")
	check("not in the middle of a dash", not player.is_hidden())
	await frames(60)
	# Every hole has room outside
	for level_path: String in ["res://tests/test_room.tscn", "res://levels/eel_den.tscn"]:
		if level_path != level.scene_file_path:
			level.queue_free()
			await get_tree().process_frame
			level = (load(level_path) as PackedScene).instantiate()
			add_child(level)
			player = level.player
			await frames(5)
		var stuck: Array[String] = []
		for h: Hole in get_tree().get_nodes_in_group("holes"):
			player.squeezing.enter(h)
			player.squeezing.heading_for = null
			player.squeezing.inside = h
			player.squeezing.leave()
			if not player._free_at(player.global_position):
				stuck.append(h.name)
			await frames(2)
		check("every hole in %s has room outside %s" % [level_path.get_file(), stuck], stuck.is_empty())
