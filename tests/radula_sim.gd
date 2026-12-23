extends TestCase
## Tuning aid for Radula: simulated players fight her with the slash, the suckers and full
## health, like someone who rested first. They press real keys, and we count how it goes.
##   godot --headless --fixed-fps 60 --path . res://tests/radula_sim.tscn -- SEED PLAYER [fury] [first] [setting=value...]
## PLAYER is new, average, good, great or perfect. They differ in how fast they notice what she's up to
## and how often they misread it completely. They know her attacks and think a second
## ahead (_plan): where will I be, where will she be? They use neither rocks nor walls.
## With "first" they have never seen her new attacks in the second fight.
## setting=value tries out a change to her, e.g. fury_health=200.

const MOUTH := "res://levels/cave_mouth.tscn"
const KEYS: Array[String] = ["move_left", "move_right", "jump", "arm_2", "heal"]
const PLAYERS := {  # seconds to react, share of attacks misread
	"new": [0.45, 0.35],
	"average": [0.35, 0.18], "good": [0.27, 0.07], "great": [0.2, 0.02], "perfect": [0.12, 0.0],
}
const ROUNDS := 2
const LONGEST := 200.0
const STEP := 1.0 / 20.0
const AHEAD := 20  # steps
const PLANKS: Array[Rect2] = [Rect2(544, 384, 128, 0), Rect2(1120, 384, 128, 0), Rect2(800, 288, 192, 0)]
const JUMP_AFTER: Array[int] = [-1, 0, 2, 4, 7]
const TURN_AFTER := 6
const SIDE_MARGIN := 7.0

var _down := {}
var _react := 0.3
var _slips := 0.1
var _room: CaveMouth
var _me: Player
var _her: Radula
var _t := 0.0
var _caught_t := 0.0
var _swing := 0
var _seen_state := -1
var _seen_attack := -1
var _seen_t := 0.0
var _misread := false
var _first_try := false  # doesn't know her new attacks yet, and gets every third one wrong at first
var _plan_now := [0, false]
var _blobs := {}  # what flies around: since when


func _ready() -> void:
	get_tree().current_scene = null
	var args := OS.get_cmdline_user_args()
	seed(int(args[0]) if args.size() > 0 else 1)
	var who := args[1] if args.size() > 1 else "good"
	_react = PLAYERS[who][0]
	_slips = PLAYERS[who][1]
	var fury := "fury" in args
	_first_try = "first" in args
	var wins := 0
	var hearts := 0
	var time := 0.0
	var left := []
	var hurt_by := {}
	for round_ in ROUNDS:
		Game.new_game()
		await frames(40)
		Game.unlock(Tools.SLASH)
		Game.unlock(Abilities.WALL_CLING)
		if fury:
			Game.set_fate(Radula.RADULA, Radula.Fate.LET_GO)
		Game.travel(MOUTH, "GateToTunnel", (get_tree().current_scene as Level).player)
		await frames(50)
		_room = get_tree().current_scene as CaveMouth
		_me = _room.player
		_her = _room.radula
		for arg in args.slice(2):
			if "=" in arg:
				_her.set(arg.get_slice("=", 0), str_to_var(arg.get_slice("=", 1)))
		_room._busy = true
		_me.heal(9)
		_me.arrive_at(Vector2(17, 15.3) * 32.0)
		_me.spared = true  # so the room stays where it is
		_room._shut(true)
		_her.wait_at(1200.0)
		if fury:
			_her.fury()
		else:
			_her.test()
		_t = 0.0
		_blobs.clear()
		var before := _me.health
		var doing := ""
		while _me.health > 0 and _her.is_fighting() and _t < LONGEST:
			await get_tree().physics_frame
			_t += 1.0 / 60.0
			if _me.health < before:
				hurt_by[doing] = hurt_by.get(doing, 0) + 1
			before = _me.health
			doing = "slam" if _me.is_caught() else "%s%s" % [Radula.Attack.keys()[_her.attack] if _her.attack != Radula.Attack.NONE else Radula.State.keys()[_her.state], "!" if _misread else ""]
			_play()
		for key in KEYS:
			Input.action_release(key)
		_down.clear()
		if _me.health > 0 and not _her.is_fighting():
			wins += 1
			hearts += _me.health
		else:
			left.append(int(100.0 * _her.health / _her.most))
		time += _t
		print("round %s %s %s %d %d %d %s" % ["fury" if fury else "test", who, "win" if _me.health > 0 and not _her.is_fighting() else "loss", _me.health, int(_t), int(100.0 * _her.health / _her.most), JSON.stringify(hurt_by)])
		hurt_by = {}
		await frames(10)
	print("%s %s: won %d of %d, %.1f hearts left, %.0f s each. Lost with this much of her left: %s %%" % ["fury" if fury else "test", who, wins, ROUNDS, float(hearts) / maxi(wins, 1), time / ROUNDS, left])
	get_tree().quit()


func _play() -> void:
	_swing -= 1
	if _her.state != _seen_state or _her.attack != _seen_attack:
		if _her.attack != _seen_attack:
			var new_to_us: bool = _first_try and _her._showing and _her.attack not in [Radula.Attack.GRAB, Radula.Attack.SLAP]
			_misread = randf() < (maxf(_slips, 0.3) if new_to_us else _slips)
		if _her.attack != _seen_attack or _her.state != Radula.State.STRIKE:
			_seen_t = 0.0  # (you saw a strike coming)
		_seen_state = _her.state
		_seen_attack = _her.attack
	_seen_t += 1.0 / 60.0
	for thing in _room.get_children():
		if thing is InkBlob or thing is ShockWave:
			_blobs[thing] = _blobs.get(thing, 0.0) + 1.0 / 60.0
	for thing: Variant in _blobs.keys():
		if not is_instance_valid(thing):
			_blobs.erase(thing)
	var want := {}
	if _me.is_caught():
		_caught_t += 1.0 / 60.0
		if _caught_t > _react + 0.15:
			want["arm_2"] = true
		_press(want)
		return
	_caught_t = 0.0
	if _me.state == Player.State.HEALING and not _her.state == Radula.State.STRIKE:
		want["heal"] = true
		_press(want)
		return
	if int(_t * 60.0) % 4 == 0:
		_plan_now = _plan()
	var way: int = _plan_now[0]
	var to := _her.global_position - _me.global_position
	if _her.state == Radula.State.RECOVER and _seen_t > _react * 0.5 and _blobs.is_empty() and _her._recover_time() - _her._t > 0.12:
		# Now! Straight at her
		way = 0 if absf(to.x) < 56.0 else 1 if to.x > 0.0 else -1
		_plan_now = [way, false]
	if way != 0:
		want["move_right" if way > 0 else "move_left"] = true
	if _plan_now[1] or (_down.has("jump") and _me.velocity.y < 0.0):
		want["jump"] = true
	# In reach: slash. Turning around for it takes a moment of walking at her
	if _swing <= 0 and absf(to.x) < 88.0 and absf(to.y) < 44.0 and _her.state != Radula.State.LEAP:
		var toward := 1 if to.x > 0.0 else -1
		if _me.facing == toward and way != -toward:
			want["arm_2"] = true
			_swing = 22
		elif way == 0:
			want["move_right" if toward > 0 else "move_left"] = true
	elif _me.health < _me.max_health and _me.ink >= _me.heal_ink_cost and _me.is_on_floor() and _calm_for() > _me.heal_time + 0.1 \
			and (_her.state != Radula.State.RECOVER or _me.health == 1):
		want = {"heal": true}
	_press(want)


## How long until something can hurt us right here, as far as we can tell.
func _calm_for() -> float:
	if not _blobs.is_empty():
		return 0.0
	match _her.state:
		Radula.State.RECOVER:
			return _her._recover_time() - _her._t + 0.7
		Radula.State.ROAM:
			return _her._rest_t + 0.55 if (_her.global_position - _me.global_position).length() > 170.0 else 0.0
	return 0.0


## Tries out where running and jumping would get us, and picks what gets us hurt the least
## and otherwise to where we'd like to be. Returns which way to run and whether to jump now.
func _plan() -> Array:
	var best := [0, false]
	var best_cost := INF
	var goal := _goal()
	var danger := _her.state != Radula.State.ROAM and _her.state != Radula.State.RECOVER or not _blobs.is_empty()
	for way: int in [0, -1, 1]:
		for later: int in [0, -1, 1]:
			if later != way and not danger:
				continue
			for after in JUMP_AFTER:
				if after >= 0 and not _me.is_on_floor():
					continue
				var cost := _try(way, later, after, goal, best_cost)
				if cost < best_cost:
					best_cost = cost
					best = [way, after == 0]
	return best


## Where we'd like to stand.
func _goal() -> Vector2:
	var hers := _her.global_position
	var side := signf(_me.global_position.x - hers.x)
	if side == 0.0:
		side = 1.0
	var gap := 165.0
	if _her.state == Radula.State.RECOVER or (_her.attack != Radula.Attack.NONE and _her.attack != Radula.Attack.SLAP and _seen_t > _react):
		gap = 58.0  # past her attack and toward her, to be there when it's over
	var x := hers.x + side * gap
	if x < _room.arena.position.x + 40.0 or x > _room.arena.end.x - 40.0:
		x = hers.x - side * gap
	return Vector2(x, 491.0)


## First one way, then maybe another. Gives up once it's worse than `limit`.
func _try(first_way: int, later: int, jump_after: int, goal: Vector2, limit: float) -> float:
	var pos := _me.global_position
	var v := _me.velocity
	var floating := not _me.is_on_floor()
	var fall := _me._fall_t
	var cost := 0.0
	var first := _her._aim  # where her arms go: she aims at us until shortly before she throws
	var second := Vector2.ZERO
	var off := 0.0
	var been := [pos]
	var knows := _seen_t >= _react and not _misread
	for i in AHEAD:
		if cost > limit:
			return cost
		var way := first_way if i < TURN_AFTER else later
		var t := (i + 1) * STEP
		if i == jump_after and not floating:
			v.y = -110.0
			floating = true
		elif jump_after >= 0 and i == jump_after + 1:
			v.y = -_me._jump_velocity
		v.x = lerpf(v.x, way * _me.run_speed, 1.0 - exp(-(_me.air_response if floating else _me.ground_response) * STEP))
		if floating and i != jump_after:
			var g := _me._gravity
			if v.y > 0.0:
				fall += STEP
				g *= lerpf(_me.fall_start_mult, _me.fall_gravity_mult, smoothstep(0.0, 1.0, fall / _me.fall_ramp_time))
				v.y -= v.y * _me.water_drag * STEP
			else:
				fall = 0.0
				v.y -= v.y * _me.rise_drag * STEP
			v.y = minf(v.y + g * STEP, _me.max_fall_speed)
		var feet := pos.y + 20.0
		pos += v * STEP
		pos.x = clampf(pos.x, _room.arena.position.x + 11.0, _room.arena.end.x - 11.0)
		if v.y >= 0.0:
			var ground := _room.arena.end.y
			for plank in PLANKS:
				if feet <= plank.position.y + 1.0 and pos.x > plank.position.x - 10.0 and pos.x < plank.end.x + 10.0:
					ground = minf(ground, plank.position.y)
			if pos.y + 20.0 >= ground:
				pos.y = ground - 20.5
				v.y = 0.0
				floating = false
			else:
				floating = true
		been.append(pos)
		if knows and _her.state == Radula.State.WINDUP and _her.attack in [Radula.Attack.GRAB, Radula.Attack.TOSS] and t < _her._windup_time() - _her._t - _her.grab_lock:
			first = (pos - _her.global_position).normalized()
		if knows and _her.attack == Radula.Attack.GRAB and second == Vector2.ZERO:
			var starts: float = _her._windup_time() + _her.grab_gap / _her._tempo() - (_her._t if _her.state == Radula.State.WINDUP else _her._t + _her._windup_time())
			if t >= starts:
				var lag: float = _her.fierce_lag if _her.angry else _her.grab_lag
				var then: Vector2 = been[maxi(0, been.size() - 1 - roundi(lag / STEP))]
				if t < lag:
					then = _her._where_you_were(lag - t)
				second = (then - _her.global_position).normalized()
				if _her.state == Radula.State.STRIKE and _her._throws.size() > 1 and _her._throws[1]["dir"] != Vector2.ZERO:
					second = _her._throws[1]["dir"]
		if _hurts(pos, t, knows, first, second):
			cost += 1000.0 * (1.6 - t)
		off += absf(pos.x - goal.x) + absf(pos.y - goal.y) * 0.4
	return cost + off / AHEAD + (6.0 if jump_after >= 0 else 0.0) - (8.0 if first_way == int(_plan_now[0]) else 0.0)


## Would we get hurt there in `t` seconds?
func _hurts(pos: Vector2, t: float, knows: bool, first: Vector2, second: Vector2) -> bool:
	for thing: Node2D in _blobs:
		if (_misread and _blobs[thing] < _react * 1.3) or not is_instance_valid(thing):
			continue
		if thing is InkBlob:
			var at := thing.global_position + (thing as InkBlob).velocity * t
			if absf(at.x - pos.x) < 23.0 and absf(at.y - pos.y) < 32.0:
				return true
		elif absf(pos.x - thing.global_position.x - (thing as ShockWave).speed * t) < 28.0 and pos.y + 20.0 > thing.global_position.y - ShockWave.HEIGHT - 4.0:
			return true
	var her := _her.global_position
	var winding := _her.state == Radula.State.WINDUP
	if _her.state == Radula.State.LEAP:
		var part := minf(1.0, (_her._t + t) / _her._leap_time)
		return _touch(pos, _her._leap_from.lerp(_her._leap_over, part).lerp(_her._leap_over.lerp(_her._leap_to, part), part), Radula.HALF)
	if not knows or _her.attack == Radula.Attack.NONE:
		return _her._touch_hurts() and _touch(pos, her, Radula.HALF)
	var since := t + _her._t - (_her._windup_time() if winding else 0.0)  # of the strike
	var to := pos - her
	match _her.attack:
		Radula.Attack.GRAB:
			if since > 0.0:
				var length := _her.grab_speed * _her._tempo() * since
				if length < _her.grab_range * 1.6 and _on_line(to, first, minf(length, _her.grab_range)):
					return true
				length = _her.grab_speed * _her._tempo() * (since - _her.grab_gap / _her._tempo())
				if second != Vector2.ZERO and length > 0.0 and length < _her.grab_range * 1.6 and _on_line(to, second, minf(length, _her.grab_range)):
					return true
		Radula.Attack.SLAP:
			if since > -0.03 and since < _her.slap_time + 0.03 and to.length() < _her.slap_reach + 14.0 and to.x * _her._side > -20.0:
				return true
		Radula.Attack.WHIRL:
			var way := _her._whirl_way if not winding else signf(_her._way(_her._at, _her._track_at(_me.global_position)))
			var there := _her._on_track(_her._at + way * _her.whirl_speed * _her._tempo() * maxf(t if not winding else since, 0.0))
			return _touch(pos, there, Vector2(32, 32))
		Radula.Attack.WEB:
			if since > -0.03 and since < _her.web_time + 0.03:
				for i in Radula.WEB_ARMS:
					if _on_line(to, _her._web_dir(i), 2000.0):
						return true
		Radula.Attack.INK:
			if winding and since > 0.0:
				for i in 5:
					if _touch(pos, her + _her._aim.rotated((i - 2) * _her.ink_spread) * (30.0 + _her.ink_speed * _her._tempo() * since), Vector2.ONE * 9.0):
						return true
		Radula.Attack.POUND:
			var x := her.x
			if winding and since < 0.0:
				x = move_toward(x, _me.global_position.x, 420.0 * maxf(0.0, _her._windup_time() - _her._t - 0.16))
			var y := her.y + _her.pound_speed * maxf(0.0, since if winding else t)
			if y < _her._track().end.y + 40.0:
				return _touch(pos, Vector2(x, minf(y, _her._track().end.y)), Radula.HALF)
			var rolled := (y - _her._track().end.y) / _her.pound_speed * _her.wave_speed * _her._tempo() + 26.0
			return absf(absf(pos.x - x) - rolled) < 26.0 and pos.y + 20.0 > _room.arena.end.y - ShockWave.HEIGHT
	return _her._touch_hurts() and _touch(pos, her, Radula.HALF)


func _touch(pos: Vector2, other: Vector2, half: Vector2) -> bool:
	return absf(pos.x - other.x) < half.x + 11.0 + SIDE_MARGIN and absf(pos.y - other.y) < half.y + 20.0 + 5.0


func _on_line(to: Vector2, dir: Vector2, length: float) -> bool:
	return absf(to.cross(dir)) < 24.0 and to.dot(dir) > 0.0 and to.dot(dir) < length + 20.0


func _press(want: Dictionary) -> void:
	for key in KEYS:
		if want.has(key) and not _down.has(key):
			Input.action_press(key)
		elif _down.has(key) and not want.has(key):
			Input.action_release(key)
	_down = want
