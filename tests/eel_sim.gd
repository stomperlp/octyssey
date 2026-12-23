extends Node
## Tuning aid for the eel: simulated players fight it with a given set of
## abilities, pressing real inputs, and we count how it goes. Run one set at a time
## (several of them side by side is fine):
##   godot --headless --fixed-fps 60 --path . res://tests/eel_sim.tscn -- basic 12
## Sets, each adding one thing to the one before:
##   basic   slash and one tentacle: no cling, dash, float or shield
##   float, cling, dash, full (= with the shield, everything there is so far)
##   ...or one thing on top of basic: only_cling, only_dash, only_shield
## Optional third argument: only this player (new, average, good, masher). Add
## "verbose" to see how each hit happened, or setting=value to try out a change to the
## eel, e.g. patience=2.0. With "nofish" they leave the fish to the eel, and
## "rematch" is the fight to the death.
##
## Players differ in how fast they react and how often a warning slips by them.
## They stay near the floor, keep away from holes, dodge, punish, throw rocks and
## heal while the eel hides, and snatch fish that swim past. They never grab the eel. They know nothing the screen doesn't show, but they never get better
## at it or panic either: compare the numbers, don't take them as exact.

const TIME_LIMIT := 200.0
const LIVES := 1000  # extra health, so running out doesn't restart the scene
const FLOOR_Y := 512.0
const HELD: Array[String] = ["move_left", "move_right", "move_up", "move_down", "jump", "dash", "heal", "arm_1", "arm_2", "arm_3"]
const SETS := {
	"basic": [], "float": ["float"], "cling": ["float", "wall_cling"], "dash": ["float", "wall_cling", "dash"],
	"full": ["float", "wall_cling", "dash", "shield"],
	"only_cling": ["wall_cling"], "only_dash": ["dash"], "only_shield": ["shield"],
}
const PLAYERS := {
	# react (s), chance to miss a warning, how greedy (0-1: attacks outside of openings)
	"new": [0.42, 0.3, 0.5],
	"average": [0.34, 0.16, 0.5],
	"good": [0.27, 0.05, 0.7],
	"masher": [9.0, 1.0, 1.0],
}

var level: BossArena
var player: Player
var eel: Eel
var has: Array = []
var react := 0.3
var slip := 0.0
var greed := 0.5
var hits := {}
var verbose := false
var eats_fish := true
var rematch := false
var _held := {}
var _seen := {}  # what we've noticed: id -> seconds since
var _delay := {}
var _swing := 0
var _greedy := false
var _greedy_t := 0.0
var _hopping := false  # jumping over a dash
var _hop_way := 0.0
var _dash_keys: Array[String] = []
var _leap := 0.0  # which way we jumped off a wall
var _over := 0  # which way we are jumping over it


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var kit := args[0] if args.size() > 0 else "basic"
	var rounds := int(args[1]) if args.size() > 1 else 12
	verbose = "verbose" in args
	eats_fish = "nofish" not in args
	rematch = "rematch" in args
	has = SETS[kit]
	for ability in Abilities.INFO:
		Game.set_unlocked(ability, ability in [Abilities.TENTACLE, Abilities.THIRD_ARM, Abilities.FOURTH_ARM] or ability in has)
	Game.equip(0, Tools.SHIELD if "shield" in has else Tools.NONE)
	Game.equip(1, Tools.SLASH)
	for who: String in PLAYERS:
		if args.size() > 2 and who != args[2]:
			continue
		seed(hash(who))
		await _fights(kit, who, rounds)
	get_tree().quit()


func _fights(kit: String, who: String, rounds: int) -> void:
	react = PLAYERS[who][0]
	slip = PLAYERS[who][1]
	greed = PLAYERS[who][2]
	hits = {}
	var wins := 0
	var win_time := 0.0
	var win_masks := 0
	var lost_at := 0.0
	var timeouts := 0
	var attacks := 0
	var healed := 0
	for r in rounds:
		await _set_up()
		var t := 0.0
		var last_hp := player.health
		while true:
			await get_tree().physics_frame
			t += 1.0 / 60.0
			if player.health < last_hp:
				var by := "touch" if _nearest_part(player.global_position).length() < 75.0 and eel.touch_hurts() else "rock"
				if eel._biting or eel.attack in [Eel.Attack.DASH, Eel.Attack.SNAP, Eel.Attack.AMBUSH, Eel.Attack.POKE] and eel.state in [Eel.State.STRIKE, Eel.State.EMERGING, Eel.State.POKE]:
					by = Eel.Attack.keys()[eel.attack].to_lower()
				hits[by] = hits.get(by, 0) + 1
				if verbose:
					print("   %5.1fs hit by %-6s eel %s t=%.2f aim (%.2f, %.2f) head at (%.0f, %.0f) from us, us (%.0f, %.0f) %s, noticed %s, angry %s" % [
						t, by, Eel.State.keys()[eel.state], eel._t, eel.aim().x, eel.aim().y,
						(eel.head.global_position - player.global_position).x, (eel.head.global_position - player.global_position).y,
						player.global_position.x, player.global_position.y, "ground" if player.is_on_floor() else "air",
						_seen.keys().filter(func(k: String) -> bool: return _seen[k] >= _delay[k]), eel.angry])
			elif player.health > last_hp:
				healed += 1
			last_hp = player.health
			if player.health <= LIVES:
				lost_at += float(eel.health) / eel.max_health
				break
			if eel.is_beaten():
				wins += 1
				win_time += t
				win_masks += player.health - LIVES
				break
			if t > TIME_LIMIT:
				timeouts += 1
				break
			_think(1.0 / 60.0)
		attacks += eel.attacks_started
		_press_only([])
	var lost := rounds - wins - timeouts
	var by := []
	for kind in ["dash", "snap", "poke", "ambush", "touch", "rock"]:
		by.append("%s %.1f" % [kind, float(hits.get(kind, 0)) / rounds])
	print("%-11s %-8s win %3.0f%%  in %-5s masks left %-4s | loses with boss at %-4s | timeouts %d | attacks %.0f healed %.1f | hits/fight: %s" % [
		kit, who, 100.0 * wins / rounds, "%.0fs" % (win_time / wins) if wins else "-", "%.1f" % (float(win_masks) / wins) if wins else "-",
		"%.0f%%" % (100.0 * lost_at / lost) if lost else "-", timeouts, float(attacks) / rounds, float(healed) / rounds, "  ".join(by)])


func _set_up() -> void:
	_press_only([])
	if level != null:
		level.queue_free()
		await get_tree().process_frame
	Game.set_fate(Eel.KRESNEK, Eel.Fate.REMATCH if rematch else Eel.Fate.WILD)
	level = (load("res://levels/eel_den.tscn") as PackedScene).instantiate()
	add_child(level)
	player = level.player
	eel = level.eel
	for arg in OS.get_cmdline_user_args():
		if "=" in arg:
			eel.set(arg.get_slice("=", 0), float(arg.get_slice("=", 1)))
	eel.health = eel.max_health
	await get_tree().physics_frame
	player.max_health += LIVES
	player.health = player.max_health
	player.global_position = Vector2(400, FLOOR_Y - 21)
	level.gate.queue_free()  # (we press up)
	level.set_physics_process(false)
	eel.wake()
	_seen.clear()
	_delay.clear()


## True once we've had time to react to something that's going on.
func _noticed(id: String, going_on: bool, delta: float) -> bool:
	if not going_on:
		_seen.erase(id)
		return false
	if not _seen.has(id):
		_seen[id] = 0.0
		_delay[id] = maxf(0.15, react + randf_range(-0.05, 0.05)) + (0.3 if randf() < slip else 0.0)
	_seen[id] += delta
	return _seen[id] >= _delay[id]


func _think(delta: float) -> void:
	var keys: Array[String] = []
	_swing -= 1
	var me := player.global_position
	var head := eel.head.global_position
	var masher := react > 1.0
	_greedy_t -= delta
	if _greedy_t <= 0.0:
		_greedy_t = 1.5
		_greedy = randf() < greed

	var locked := _noticed("lock", eel.is_locked() and eel.attack == Eel.Attack.DASH, delta)
	var jaws := _noticed("jaws", eel.is_attacking() and eel.attack == Eel.Attack.SNAP, delta)
	var eyes := _noticed("eyes", eel.hole != null and eel.hole.warning, delta)
	var lunge := _noticed("lunge", eel.state == Eel.State.POKE or (eel.state == Eel.State.EMERGING and eel.attack == Eel.Attack.AMBUSH), delta)
	var hiding := _noticed("hiding", eel.state in [Eel.State.HIDDEN, Eel.State.LURK], delta)
	var opening := _noticed("opening", eel.state in [Eel.State.RECOVER, Eel.State.SLAP], delta)

	if not locked and player.is_on_floor():
		_hopping = false
	if player.state == Player.State.DASH and not masher:
		return _press_only(_dash_keys)  # keep pointing that way until it's done
	if player.state in [Player.State.CLING, Player.State.CEILING] and not masher:
		# On a wall: jump off if anything's coming, or once there's nothing to climb for
		if locked or jaws or lunge or not eel.is_open():
			_leap = 1.0 if me.x < 512.0 else -1.0
			keys.append("move_right" if _leap > 0.0 else "move_left")
			if not _held.get("jump", false):
				keys.append("jump")
			return _press_only(keys)
	if not masher:
		if _hopping and not player.is_on_floor():
			if _stay_up(me):
				keys.append("jump")
			keys.append("move_right" if _hop_way > 0.0 else "move_left")
			return _press_only(keys)
		if locked and _dodge_dash(keys, me, head):
			return _press_only(keys)
		if (jaws or lunge) and me.distance_to(head) < 190.0:
			if _shield(keys, me, head):
				return _press_only(keys)
			var away := "move_left" if me.x < head.x else "move_right"
			if (away == "move_left" and me.x < 110.0) or (away == "move_right" and me.x > 914.0):
				away = "move_right" if away == "move_left" else "move_left"
				keys.append("jump")  # cornered: over it
			keys.append(away)
			_try_dash(keys)
			return _press_only(keys)
		var rock := _rock_above(delta, me)
		if rock != 0:
			keys.append("move_right" if rock > 0 else "move_left")
			return _press_only(keys)
		var ending := _noticed("ending", eel.state == Eel.State.RECOVER and eel._length - eel._t < Eel.STIR_TIME, delta * 1.6)
		if (ending or eel.state not in [Eel.State.RECOVER, Eel.State.SLAP]) and eel.is_out() and _keep_clear(keys, me, head):
			_poke(keys, me, false)
			return _press_only(keys)
		if eyes and eel.hole != null and me.distance_to(eel.hole.global_position) < eel.ambush_range + 20.0:
			var side := 1.0 if me.x > eel.hole.global_position.x else -1.0
			if me.x + side * 60.0 < 90.0 or me.x + side * 60.0 > 934.0:
				side = -side
			keys.append("move_right" if side > 0.0 else "move_left")
			return _press_only(keys)
		if not eel.is_out() and absf(_safe_x(me) - me.x) > 10.0:
			keys.append("move_right" if _safe_x(me) > me.x else "move_left")
			return _press_only(keys)
		if (hiding or (eel.state == Eel.State.RETREAT and me.distance_to(head) > 260.0)) \
				and player.health < player.max_health and player.ink >= player.heal_ink_cost and player.is_on_floor():
			return _press_only(["heal"])

		if eats_fish and not opening and eel.state in [Eel.State.HIDDEN, Eel.State.LURK, Eel.State.STALK, Eel.State.FEED] and _go_for_fish(keys, me):
			return _press_only(keys)

	if not eel.is_out():
		return _press_only(keys)
	if opening or masher or _greedy or eel.state in [Eel.State.RETREAT, Eel.State.TO_WALL]:
		_attack(keys, me, head)
	else:
		_poke(keys, me)
		if keys.is_empty() and me.distance_to(head) < 150.0 and absf(me.y - head.y) < 80.0:
			keys.append("move_left" if me.x < head.x and me.x > 110.0 or me.x > 914.0 else "move_right")
	_press_only(keys)


## Gets off the line it's going to take. False if we aren't on it.
func _dodge_dash(keys: Array[String], me: Vector2, head: Vector2) -> bool:
	var aim := eel.aim()
	var to := me - head
	var along := to.dot(aim)
	var off := aim.cross(to)
	# (it bends towards us, so keep going for a while once we're off the line)
	if along < -20.0 or absf(off) > 52.0 + along * eel.dash_seek * 0.4:
		return false
	if _shield(keys, me, head):
		return true
	var speed := eel.dash_speed * eel.tempo()
	var left := maxf(0.0, eel._length - eel._t) if eel.state == Eel.State.WINDUP else 0.0
	# Where its line crosses above the spot we'd stand on
	var gap := INF
	if absf(aim.x) > 0.3:
		gap = FLOOR_Y - 21.0 - (head.y + aim.y / aim.x * to.x)
	if gap > 44.0 and gap < INF and aim.y < 0.1:
		return true  # goes over our head if we stay down
	if _can_dash() and absf(aim.y) < 0.8:
		if left + maxf(along - 40.0, 0.0) / speed < 0.42:
			_dash_keys = ["move_up"]  # straight up over it
			keys.append_array(["move_up", "dash"])
	elif not player.is_on_floor():
		keys.append("move_left" if aim.x > 0.0 else "move_right")  # drop out of it
		_try_dash(keys)
	elif absf(aim.y) < 0.8:
		# Low: jump it, so that we're up when it gets here
		if left + maxf(along - 40.0, 0.0) / speed < 0.36:
			keys.append("jump")
			_hopping = true
			_hop_way = signf(aim.x) if aim.y > 0.25 else -signf(aim.x)
			keys.append("move_right" if _hop_way > 0.0 else "move_left")
	else:
		# From above: go under it, or out of the way if it comes straight down
		var under := "move_left" if aim.x > 0.0 else "move_right"
		if absf(aim.x) < 0.3:
			under = "move_right" if off * -aim.y > 0.0 or to.x > 0.0 else "move_left"
		if (under == "move_left" and me.x < 90.0) or (under == "move_right" and me.x > 934.0):
			under = "move_right" if under == "move_left" else "move_left"
		keys.append(under)
		_try_dash(keys)
	return true


## Keep holding jump: still rising, or it's right below us.
func _stay_up(me: Vector2) -> bool:
	return player.velocity.y < 0.0 or eel.parts().any(func(part: Node2D) -> bool:
		var to := part.global_position - me
		return absf(to.x) < 60.0 and to.y > 0.0 and to.y < 130.0)


## The nearest place on the floor that isn't close to any hole.
func _safe_x(me: Vector2) -> float:
	var best := me.x
	var closest := INF
	for x in range(90, 940, 12):
		var spot := Vector2(x, FLOOR_Y - 21.0)
		if absf(x - me.x) < closest and eel._holes.all(func(h: Hole) -> bool: return h.global_position.distance_to(spot) > eel.poke_range + 10.0):
			closest = absf(x - me.x)
			best = x
	return best


## Its body hurts: jump over it when it comes along the floor, or back off.
func _keep_clear(keys: Array[String], me: Vector2, head: Vector2) -> bool:
	var coming := (me.x - head.x) * eel.aim().x > 0.0 and absf(eel.aim().x) > 0.5
	if player.is_on_floor():
		if coming and absf(head.y - me.y) < 50.0 and absf(head.x - me.x) < 115.0:
			keys.append("jump")
			keys.append("move_right" if head.x > me.x else "move_left")
			_over = 1 if head.x > me.x else -1
			return true
	elif _over != 0:
		if _stay_up(me):
			keys.append("jump")
		keys.append("move_right" if _over > 0 else "move_left")
		return true
	if player.is_on_floor():
		_over = 0
	for part in eel.parts():
		var to := part.global_position - me
		if absf(to.y) < 52.0 and absf(to.x) < 50.0:
			var way := -signf(to.x) if to.x != 0.0 else 1.0
			if (me.x < 90.0 and way < 0.0) or (me.x > 934.0 and way > 0.0):
				way = -way
				keys.append("jump")
			keys.append("move_right" if way > 0.0 else "move_left")
			return true
	return false


func _can_dash() -> bool:
	return "dash" in has and player.ink >= player.dash_ink_cost and player._dash_cd <= 0.0 and player._can_air_dash


func _try_dash(keys: Array[String]) -> void:
	if _can_dash():
		_dash_keys = keys.filter(func(k: String) -> bool: return k != "jump")
		keys.append("dash")


func _shield(keys: Array[String], me: Vector2, head: Vector2) -> bool:
	if "shield" not in has or player.ink < player.shield_ink_cost * (eel.dash_damage if eel.attack == Eel.Attack.DASH else 1):
		return false
	var to := head - me
	if absf(to.x) < absf(to.y) * 0.5:
		keys.append("move_up")
	elif signf(player.facing) != signf(to.x):
		keys.append("move_right" if to.x > 0.0 else "move_left")
	keys.append("arm_1")
	return true


## Which way to get out from under a rock: -1, 1 or 0 if there's none.
func _rock_above(delta: float, me: Vector2) -> int:
	var danger: Array[float] = []
	for rock: FallingRock in get_tree().get_nodes_in_group("falling_rocks"):
		if rock.wait <= 0.0 and not rock.is_queued_for_deletion() and rock._land_y > me.y and rock.global_position.y < me.y + 10.0:
			if _noticed("rock%d" % rock.get_instance_id(), true, delta):
				danger.append(rock.global_position.x)
	if not danger.any(func(x: float) -> bool: return absf(x - me.x) < 32.0):
		return 0
	for step in range(1, 12):
		for side: int in [1, -1]:
			var x := me.x + side * step * 16.0
			if x > 80.0 and x < 944.0 and not danger.any(func(d: float) -> bool: return absf(d - x) < 34.0):
				return side
	return 1


func _nearest_part(me: Vector2) -> Vector2:
	var best := Vector2.INF
	for part in eel.parts():
		var to := part.global_position - me
		# Easier to get at when it's level with us
		if Vector2(to.x, to.y * 1.6).length() < Vector2(best.x, best.y * 1.6).length() or not best.is_finite():
			best = to
	return best


## Slashes whatever is in reach. True if something is.
func _poke(keys: Array[String], me: Vector2, turn := true) -> bool:
	var to := _nearest_part(me)
	var reach := false
	if absf(to.y) < 30.0 and absf(to.x) < 84.0:
		reach = true
		if signf(player.facing) != signf(to.x) and absf(to.x) > 12.0:
			if not turn:
				return false
			keys.append("move_right" if to.x > 0.0 else "move_left")
	elif to.y < 0.0 and to.y > -84.0 and absf(to.x) < 38.0:
		reach = true
		keys.append("move_up")
	elif to.y > 0.0 and to.y < 84.0 and absf(to.x) < 38.0 and not player.is_on_floor():
		reach = true
		keys.append("move_down")
	if reach and _swing <= 0:
		keys.append("arm_2")
		_swing = 24
	return reach


## Goes after it.
func _attack(keys: Array[String], me: Vector2, head: Vector2) -> void:
	if _throw_pebble(keys, me):
		return
	if _poke(keys, me):
		return
	var to := _nearest_part(me)
	var toward := "move_right" if to.x > 0.0 else "move_left"
	if to.y < -84.0 and eel.is_open() and "wall_cling" in has and (me.x + to.x < 110.0 or me.x + to.x > 914.0):
		keys.append("move_up" if player.state == Player.State.CLING else toward)  # up the wall after it
		return
	if absf(to.x) > (30.0 if to.y < -30.0 else 60.0):
		keys.append(toward)
	if to.y < -84.0 and to.y > -215.0 and absf(to.x) < 110.0:
		keys.append("jump")


## Picks up a pebble nearby and throws it when the eel is level with us.
## Snatches a fish if there's one within a jump, so the eel can't have it.
func _go_for_fish(keys: Array[String], me: Vector2) -> bool:
	if eel.health >= eel.max_health or player._arms[2].state != Player.Tentacle.IDLE or player._arms[2].cd > 0.0:
		return false
	for fish: Fish in get_tree().get_nodes_in_group("fish"):
		var to := fish.global_position - me
		if not fish.is_about() or absf(to.x) > 150.0 or absf(to.y) > 210.0:
			continue
		if to.length() < player.tentacle_range * 0.95:
			if absf(to.x) > absf(to.y) * 0.5:
				keys.append("move_right" if to.x > 0.0 else "move_left")
			if to.y < -absf(to.x) * 0.5:
				keys.append("move_up")
			if not _held.get("arm_3", false):
				keys.append("arm_3")
			return true
		if absf(to.x) > 40.0:
			keys.append("move_right" if to.x > 0.0 else "move_left")
		elif player.is_on_floor() and not _held.get("jump", false) or not player.is_on_floor() and player.velocity.y < 0.0:
			keys.append("jump")
		return true
	return false


func _throw_pebble(keys: Array[String], me: Vector2) -> bool:
	var arm := player._arms[2]
	var to := _nearest_part(me)
	if arm.held is Pebble:
		if absf(to.y) < 26.0 and absf(to.x) < 380.0 and absf(to.x) > 50.0:
			if signf(player.facing) != signf(to.x):
				keys.append("move_right" if to.x > 0.0 else "move_left")
			elif _swing <= 0:
				keys.append("arm_3")
				_swing = 20
			return true
		return false
	if to.length() < 130.0 or _swing > 0 or arm.state != Player.Tentacle.IDLE:
		return false
	if is_instance_valid(player.marker.grab_target) and player.marker.grab_target is Pebble:
		keys.append("arm_3")
		_swing = 20
		return true
	return false


func _press_only(keys: Array) -> void:
	for key in HELD:
		var want := key in keys
		if want and not _held.get(key, false):
			Input.action_press(key)
		elif not want and _held.get(key, false):
			Input.action_release(key)
		_held[key] = want
