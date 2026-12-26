extends Node
## Looks for bugs in the fights: presses random keys around an enemy or a boss, meddles
## (things vanish, you die, tools change), and checks every frame that nothing impossible
## happens: everything is inside the room and out of the walls, nobody is stuck, whatever
## is held is held by somebody, and you only get hurt where the overlay (F6) shows
## something. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/fuzz_sim.tscn -- SEED KIND [SECONDS]
## KIND is the name of an enemy, "zoo" for all of them at once, "currents" for that in the
## room full of currents, "reef" for the reef with everything that lives there, or eel, eel2,
## radula or radula2 (2: the second fight). Prints each kind of problem once, with the frame it was at.

const ZOO: Array[String] = ["guppy", "waddler", "slug", "shrimp", "jelly", "thrower", "urchin", "horseshoe", "manta", "shellback", "snapper", "lancer", "puffer",
	"mantis", "clam", "anemone", "torpedo", "cuttlefish", "angler"]
const KEYS: Array[String] = ["move_left", "move_right", "move_up", "move_down", "jump", "dash", "heal", "arm_1", "arm_2", "arm_3", "arm_4", "throw_tool"]
const TOOLS: Array[StringName] = [Tools.NONE, Tools.SLASH, Tools.SHIELD]
const ROOMS := {"eel": ["eel_den"], "radula": ["cave_mouth"], "currents": ["../tests/current_room"], "reef": ["reef"]}
const DEEP_IN_WALL := 5.0  # px
const STUCK_AFTER := 30  # frames inside a wall
# The longest anything should stay in one state, in seconds
const EEL_STATE := 25.0
const RADULA_STATE := 12.0
const YOUR_STATE := 4.0
const ATTACK_PHASE := 6.0
const AFTERWARDS := 600  # frames: a round goes on for a while, what comes after a fight can go wrong too

var kind := "zoo"
var level: Level
var player: Player
var _frame := 0
var _said := {}
var _down := {}
var _in_wall := {}  # id -> frames
var _since := {}  # what -> [value, frame]
var _ends_at := INF  # this round, once the fight is decided
var _rounds := 0
var _won := 0
var _hurt := 0
var _last_health := 0
var _wall := PhysicsShapeQueryParameters2D.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().current_scene = null
	var args := OS.get_cmdline_user_args()
	seed(int(args[0]) if args.size() > 0 else 1)
	if args.size() > 1:
		kind = args[1]
	var last := int(float(args[2]) * 60.0) if args.size() > 2 else 60 * 120
	_wall.collision_mask = Player.LAYER_WORLD | Player.LAYER_SLICK
	while _frame < last:
		await _set_up()
		while _frame < _ends_at and _frame < last and get_tree().current_scene == null:  # (somewhere else: that's another room)
			if _is_on():
				_press()
				_meddle()
			else:
				_key("jump", not _down.get("jump", false))  # (whatever there is to read)
			await get_tree().physics_frame
			_frame += 1
			if _is_on():
				_check()
	for key in KEYS:
		Input.action_release(key)
	await _clean_up()
	if Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) > 0:
		_problem("orphan nodes")
		Node.print_orphan_nodes()
	print("%s: %d rounds, %d won, hurt %d times, %d kinds of problems" % [kind, _rounds, _won, _hurt, _said.size()])
	get_tree().quit()


func _is_on() -> bool:
	return is_instance_valid(player) and not get_tree().paused and not Game.is_travelling()


# ---------------------------------------------------------------- rounds

func _set_up() -> void:
	await _clean_up()
	_rounds += 1
	_ends_at = INF
	_since.clear()
	_in_wall.clear()
	Game.forget_fates()
	Game.unlock_everything()
	var tools: Array[StringName] = [Tools.SHIELD, Tools.SLASH, Tools.NONE, Tools.NONE]
	for i in tools.size():
		Game.equip(i, tools[i])
	if kind == "eel2":
		Game.set_fate(Eel.KRESNEK, Eel.Fate.REMATCH)
	elif kind == "radula2":
		Game.set_fate(Radula.RADULA, Radula.Fate.LET_GO)
	var rooms: Array = ROOMS.get(kind.trim_suffix("2"), ["combat_room", "reef"])
	level = (load(("res://levels/%s.tscn" % rooms.pick_random()).simplify_path()) as PackedScene).instantiate()
	add_child(level)
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	Debug.hitboxes = true
	player = level.player
	player.died.connect(func() -> void: _ends_at = _frame)
	player.knocked_out.connect(_end)
	await get_tree().physics_frame
	if level is BossArena:
		_start_eel(level as BossArena)
	elif level is CaveMouth:
		_start_radula(level as CaveMouth)
	elif kind == "reef":
		player.global_position = _somewhere(player.body_size)
	else:
		_add_enemies()
	_last_health = player.health
	player.health_changed.connect(_on_health)


func _start_eel(den: BossArena) -> void:
	den.eel.wake()
	den.eel.health = randi_range(20, den.eel.max_health)  # (or it'd hardly ever get to the end)
	den.gate.shut = true
	den.eel.defeated.connect(_win.unbind(1))
	den.eel.died.connect(_win)


func _start_radula(mouth: CaveMouth) -> void:
	mouth.set_physics_process(false)  # no talking
	mouth._shut(true)
	mouth.radula.beaten.connect(_win)
	player.global_position = Vector2(700, 491)
	if kind == "radula2":
		player.spared = true
		mouth.radula.fury()
	else:
		mouth.radula.test()
	mouth.radula.health = randi_range(20, mouth.radula.max_health)


func _add_enemies() -> void:
	for thing in level.get_children():
		if thing is Spot:
			(thing as Spot).on = false
		elif thing is Creature:
			thing.free()
		elif thing is Nearby and thing.name == &"Enemies":
			(thing as Nearby).clear()
	player.global_position = _somewhere(player.body_size)
	for what: String in ZOO if kind in ["zoo", "currents"] else [kind, kind]:
		var enemy := (load("res://enemies/%s.tscn" % what) as PackedScene).instantiate() as Creature
		level.add_child(enemy)
		enemy.global_position = _somewhere(enemy.half_size() * 2.0, player.global_position)


func _win() -> void:
	if _ends_at == INF:
		_won += 1
		_end()


func _end() -> void:
	_ends_at = _frame + AFTERWARDS


func _clean_up() -> void:
	await get_tree().physics_frame
	while Game.is_travelling():
		await get_tree().process_frame
	get_tree().paused = false
	if get_tree().current_scene != null:
		get_tree().current_scene.free()
		get_tree().current_scene = null
	if is_instance_valid(level):
		level.free()
	await get_tree().process_frame


## A free place in the room, near another one if you say so.
func _somewhere(size: Vector2, near := Vector2.INF) -> Vector2:
	var bounds := level.terrain.get_bounds().grow(-48.0)
	if near.is_finite():
		bounds = bounds.intersection(Rect2(near - Vector2(260, 200), Vector2(520, 400)))
	for i in 300:
		var at := Vector2(randf_range(bounds.position.x, bounds.end.x), randf_range(bounds.position.y, bounds.end.y))
		if not _touches_wall(at, size + Vector2(6, 6)):
			return at
	return bounds.get_center()


func _touches_wall(at: Vector2, size: Vector2) -> bool:
	var shape := RectangleShape2D.new()
	shape.size = size.maxf(2.0)
	_wall.shape = shape
	_wall.transform = Transform2D(0.0, at)
	return not level.get_world_2d().direct_space_state.intersect_shape(_wall, 1).is_empty()


# ---------------------------------------------------------------- what we do

func _press() -> void:
	if randf() < 0.12:
		var toward := _nearest() - player.global_position
		_key("move_left", randf() < (0.7 if toward.x < 0.0 else 0.2))
		_key("move_right", randf() < (0.7 if toward.x > 0.0 else 0.2))
		_key("move_up", randf() < (0.45 if toward.y < -30.0 else 0.1))
		_key("move_down", randf() < (0.45 if toward.y > 10.0 else 0.1))
	for key: String in KEYS.slice(4):
		if _down.get(key, false):
			_key(key, randf() > (0.02 if key == "heal" else 0.15))
		else:
			_key(key, randf() < {"dash": 0.006, "heal": 0.006, "jump": 0.03}.get(key, 0.05))


func _key(key: String, down: bool) -> void:
	if down == _down.get(key, false):
		return
	_down[key] = down
	if down:
		Input.action_press(key)
	else:
		Input.action_release(key)


func _nearest() -> Vector2:
	var best := Vector2.INF
	for enemy: Node2D in _enemies() + _bosses():
		if enemy.global_position.distance_to(player.global_position) < best.distance_to(player.global_position):
			best = enemy.global_position
	return best if best.is_finite() else player.global_position


## Now and then something unusual happens.
func _meddle() -> void:
	player.ink = maxf(player.ink, 20.0)
	if randf() < 0.004:
		Game.equip(randi_range(0, 3), TOOLS.pick_random())
	if randf() < 0.01 and player.health > 0:
		player.heal(1)
	if level is BossArena or level is CaveMouth:
		if randf() < 0.004:
			var rock := (load("res://world/%s.tscn" % ["pebble", "rock"].pick_random()) as PackedScene).instantiate() as Pebble
			rock.position = _somewhere(Vector2(30, 30), player.global_position)
			level.add_child(rock)
		return
	if kind == "reef" and randf() < 0.004:  # off to somewhere else, near or far
		player.global_position = _somewhere(player.body_size, player.global_position if randf() < 0.3 else Vector2.INF)
	var enemies := _enemies()
	if enemies.is_empty():
		if kind != "reef":
			_win()
			_ends_at = _frame
	elif randf() < 0.001:
		enemies.pick_random().queue_free()
	elif randf() < 0.002:
		enemies.pick_random().take_hit(99, Vector2.UP)
	elif randf() < 0.002:
		enemies.pick_random().global_position = _somewhere(Vector2(70, 60), player.global_position)
	elif randf() < 0.0008:
		player.global_position = _somewhere(player.body_size)


# ---------------------------------------------------------------- what has to be true

func _check() -> void:
	var bounds := level.terrain.get_bounds()
	_check_place("you", player, player.body_size * 0.5, bounds, player.state in [Player.State.IN_HOLE, Player.State.FROZEN, Player.State.CAUGHT, Player.State.CORNER])
	for enemy: Creature in _enemies():
		_check_enemy(enemy, bounds)
	for thing in _all():
		if (thing is Pebble or thing is Snack) and not thing.is_queued_for_deletion():
			_check_thing(thing as Node2D, bounds)
	for group in level.get_children():
		if group is Nearby:
			_check_nearby(group as Nearby)
	_check_arms()
	_check_tools()
	_check_player()
	if level is BossArena:
		_check_eel((level as BossArena).eel, bounds)
	elif level is CaveMouth:
		_check_radula((level as CaveMouth).radula)


## Everything in the room, also what's in groups.
func _all() -> Array[Node]:
	var out: Array[Node] = []
	for thing in level.get_children():
		if thing is Nearby:
			out.append_array(thing.get_children())
		else:
			out.append(thing)
	return out


## What it thinks is there is there, once, and nothing's missing where you are.
func _check_nearby(group: Nearby) -> void:
	var known := {}
	for thing in group._here:
		if not is_instance_valid(thing.node) or known.has(thing.node):
			_problem("%s: %s is there without being there" % [group.name, thing.name], "%s ghost" % group.name)
			continue
		known[thing.node] = true
	for thing in group.get_children():
		if thing.has_meta(Nearby.PLACED) and not known.has(thing) and not thing.is_queued_for_deletion():
			_problem("%s: nobody knows about %s" % [group.name, thing.name], "%s lost" % group.name)
	var around := Rect2(player.global_position, Vector2.ZERO).grow(150.0)
	for thing in group.things:
		if thing.node == null and not thing.gone and around.intersects(thing.area, true):
			_since["missing %s" % thing.name] = _since.get("missing %s" % thing.name, 0) + 1
			if _since["missing %s" % thing.name] > 3:
				_problem("%s: %s is missing" % [group.name, thing.name], "%s missing" % group.name)
		else:
			_since.erase("missing %s" % thing.name)


func _check_enemy(enemy: Creature, bounds: Rect2) -> void:
	var what := _what(enemy)
	_check_place(what, enemy, enemy.half_size(), bounds)
	var on := _arms_on(enemy)
	if enemy.arms_on != on:
		_problem("%s thinks %d arms are on it, but it's %d" % [what, enemy.arms_on, on], "%s arms" % what)
	if enemy.is_held() != (on > 0 and enemy.is_pinned() and player.tentacles.latch_target != enemy):
		_problem("%s held: %s, arms %d" % [what, enemy.is_held(), on], "%s held" % what)
	if enemy is Attacker:
		var free := (enemy as Attacker).phase == Attacker.Phase.READY or enemy.is_held() or on > 0
		_check_progress("phase of %s %d" % [what, enemy.get_instance_id()], -1 if free else (enemy as Attacker).phase, ATTACK_PHASE)


func _check_thing(thing: Node2D, bounds: Rect2) -> void:
	var what := _what(thing)
	var hers := level is CaveMouth and (level as CaveMouth).radula._rock == thing and (level as CaveMouth).radula._has_rock()
	var on := _arms_on(thing)
	if thing.call("is_held") != (on > 0 or hers):
		_problem("%s held: %s, arms %d" % [what, thing.call("is_held"), on], "%s held" % what)
	if thing is Pebble:
		_check_place(what, thing, (thing as Pebble).half_size(), bounds)
	elif on > 0 and thing.collision_layer == 0:
		_problem("holding a %s that isn't there" % what)


func _check_arms() -> void:
	var where := "in " + str(Player.State.keys()[player.state])
	for arm in player._arms:
		if arm.state != Arm.State.ATTACHED:
			if arm in player.tentacles.latch_arms or arm in player.grips.arms:
				_problem("loose arm counts as holding on %s" % where)
		elif arm in player.tentacles.latch_arms:
			if player.state != Player.State.LATCH:
				_problem("latched arm %s" % where)
		elif arm.grappling:
			if player.state not in [Player.State.GRAPPLE, Player.State.HANG, Player.State.SPAN]:
				_problem("grappling arm %s" % where)
		elif arm not in player.grips.arms:
			_problem("arm attached to nothing %s" % where)


## Every tool in a slot is either there, or somewhere in the room (once).
func _check_tools() -> void:
	var about := {}
	for thing: ThrownTool in get_tree().get_nodes_in_group(ThrownTool.GROUP):
		if not thing.is_queued_for_deletion():
			about[thing.tool] = about.get(thing.tool, 0) + 1
	for tool: StringName in [Tools.SLASH, Tools.SHIELD]:
		var slot := Game.loadout.find(tool)
		var there := slot >= 0 and player._arms[slot].tool == tool
		var count: int = about.get(tool, 0) + int(there)
		if count != int(slot >= 0) or player.carrying.tools_out.has(tool) != about.has(tool):
			_problem("the %s is there %d times, slot %d" % [tool, count, slot], "%s count" % tool)


func _check_player() -> void:
	if not player.velocity.is_finite():
		_problem("infinitely fast")
	if player._invuln_t > 5.0:
		_problem("untouchable for %.0f s" % player._invuln_t, "untouchable")
	var helpless := player.state in [Player.State.CAUGHT, Player.State.HURT, Player.State.FROZEN, Player.State.CORNER]
	_check_progress("you", player.state if helpless else -1, YOUR_STATE)
	_check_progress("slow motion", 1 if Engine.time_scale < 1.0 else -1, YOUR_STATE)


## Asked the moment it happens, so it has to be exactly what the overlay draws (apart from
## what isn't an attack: spikes, and what comes of grabbing the wrong thing).
func _on_health(now: int, _most: int) -> void:
	if now >= _last_health:
		_last_health = now
		return
	_last_health = now
	_hurt += 1
	if _ends_at < INF and not level is CaveMouth:
		_problem("hurt after the fight: %s" % _around(), "hurt afterwards")
	var how := get_stack().map(func(call: Dictionary) -> String: return call["function"])
	if how.any(func(call: String) -> bool: return call in ["hit_hazard", "bite_grabber", "break_free", "drag_out", "_state_caught", "prick"]):
		return
	var overlay: HitboxDebug = level.find_children("*", "HitboxDebug", true, false)[0]
	for box in overlay.live():
		if box.kind == Hitbox.Kind.HURTS_YOU and box.touches(player.hurtbox):
			return
	_problem("hurt, but the overlay shows nothing there (%s) %s" % [_around(), how], "hurt by nothing")


func _check_eel(eel: Eel, bounds: Rect2) -> void:
	var doing: String = Eel.State.keys()[eel.state]
	for part in eel.parts():
		if eel.is_out() and part.out and not bounds.grow(-8.0).has_point(part.global_position):
			_problem("the eel is outside: %s %s" % [part.global_position, doing], "eel outside")
	_check_progress("riding a tail that's gone", 1 if player.is_riding(eel.tail) and not eel.tail.out else -1, 0.1)
	_check_progress("eel", eel.state if not player.is_hidden() else -1, EEL_STATE)
	for fish: Fish in get_tree().get_nodes_in_group("fish"):
		if fish.hunted and eel._prey != fish:
			_problem("a fish still thinks it's hunted")


func _check_radula(her: Radula) -> void:
	if not her.area.grow(-10.0).has_point(her.global_position) and her.mood != Radula.Mood.AWAY:
		_problem("Radula is outside: %s" % her.global_position, "radula outside")
	_check_progress("you're caught, but not by her", 1 if player.is_caught() != (her.state == Radula.State.HOLDING) else -1, 0.1)
	if her.is_fighting():
		var waiting := her.state == Radula.State.ROAM and player.is_hidden()
		_check_progress("radula", -1 if waiting else her.state, RADULA_STATE)


func _check_place(what: String, thing: Node2D, half: Vector2, bounds: Rect2, may_be_in_wall := false) -> void:
	if not thing.global_position.is_finite() or not bounds.grow(8.0).has_point(thing.global_position):
		_problem("%s left the room: %s" % [what, thing.global_position], "%s left" % what)
		return
	var id := thing.get_instance_id()
	if may_be_in_wall or not _touches_wall(thing.global_position, half * 2.0 - Vector2.ONE * DEEP_IN_WALL * 2.0):
		_in_wall.erase(id)
		return
	_in_wall[id] = _in_wall.get(id, 0) + 1
	if _in_wall[id] == STUCK_AFTER:
		_problem("%s is stuck in a wall at %s" % [what, thing.global_position], "%s in wall" % what)


## The same `value` for too long? (-1: fine)
func _check_progress(what: String, value: int, seconds: float) -> void:
	if value == -1 or not _since.has(what) or _since[what][0] != value:
		_since[what] = [value, _frame]
	elif _frame - _since[what][1] == int(seconds * 60.0):
		_problem("%.1f s without an end: %s (%s)" % [seconds, what, value], "stuck %s" % what)


# ---------------------------------------------------------------- helpers

func _enemies() -> Array:
	return _all().filter(func(thing: Node) -> bool: return thing is Creature and not thing.is_queued_for_deletion())


func _bosses() -> Array:
	if level is BossArena and (level as BossArena).eel.is_out():
		return (level as BossArena).eel.parts()
	return [(level as CaveMouth).radula] if level is CaveMouth else []


func _arms_on(thing: Node) -> int:
	return player._arms.filter(func(arm: Arm) -> bool:
		return arm.state == Arm.State.HOLD and arm.held == thing or arm in player.tentacles.latch_arms and player.tentacles.latch_target == thing).size()


func _what(thing: Node) -> String:
	return thing.scene_file_path.get_file().get_basename()


## Who's near, for the log.
func _around() -> String:
	var near: Array[String] = [Player.State.keys()[player.state]]
	if level is BossArena:
		var eel := (level as BossArena).eel
		near.append("eel %s %s" % [Eel.State.keys()[eel.state], Eel.Attack.keys()[eel.attack]])
	elif level is CaveMouth:
		var her := (level as CaveMouth).radula
		near.append("radula %s %s" % [Radula.State.keys()[her.state], Radula.Attack.keys()[her.attack]])
	for enemy: Creature in _enemies():
		if enemy.global_position.distance_to(player.global_position) < 130.0:
			near.append("%s %s" % [_what(enemy), (enemy.global_position - player.global_position).round()])
	return ", ".join(near)


## Says each `sort` of problem only once.
func _problem(what: String, sort := what) -> void:
	if not _said.has(sort):
		_said[sort] = true
		print("PROBLEM frame %d round %d: %s" % [_frame, _rounds, what])
