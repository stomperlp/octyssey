extends TestCase
## Tuning aid for Radula: simulated players fight her with the slash, the suckers and full
## health, like someone who rested first. They press real keys, and we count how it goes.
##   godot --headless --fixed-fps 60 --path . res://tests/radula_sim.tscn -- SEED PLAYER [fury] [first] [setting=value...]
## PLAYER is new, average, good, great or perfect. They differ in how fast they notice what she's up to,
## how often they misread it completely, and how well they time things. They know her attacks and think
## a second ahead (_plan): where will I be, where will she be? They use neither rocks nor walls.
## They only go by what they see, and see it as late as they react (_look): where she was, what
## she was doing, where her arms went. How fast she is they have to find out: they start with a guess, and
## every attack they've seen gives them a better feel for it (_feel), the same with her breaks (_lasts).
## With "first" they have never seen her new attacks in the second fight.
## setting=value tries out a change to her, e.g. fury_health=200.

const MOUTH := "res://levels/cave_mouth.tscn"
const KEYS: Array[String] = ["move_left", "move_right", "jump", "arm_2", "heal"]
const PLAYERS := {  # seconds to react, share of attacks misread, how far off their timing is (share of the windup)
	"new": [0.45, 0.35, 0.12],
	"average": [0.35, 0.18, 0.08], "good": [0.27, 0.07, 0.05], "great": [0.2, 0.02, 0.03], "perfect": [0.12, 0.0, 0.0],
}
const FIRST_GUESS := Vector2(0.8, 1.3)  # how fast she'll be, before they've seen anything
const LEARN := 0.5  # how much the last time counts
const WEB_AGAIN := 0.35  # the second web in a row is that far along already
const ROUNDS := 2
const LONGEST := 200.0
const STEP := 1.0 / 20.0
const AHEAD := 20  # steps (looking further makes them play worse: it's all guesswork by then)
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
var _clumsy := 0.1
var _film: Array[Dictionary] = []  # what there was to see, up to now
var _seen := {}  # ...and the picture of it that has sunk in by now
var _since := 0.0  # how long she'd been doing that in it
var _webbed := false  # this windup is for a second web
var _feel := 1.0  # how fast they think she is
var _timing := 1.0  # how far off they are this time
var _lasts := {}  # how long they think she takes for a break, or between attacks
var _hit_in := 0.0  # when they think it hits, from now. Below 0: that long ago
var _unsure := 0.0  # seconds to be careful before and after that
var _overdue := false  # it should have come by now, but nothing yet: any moment
var _path: Array[Vector2] = []  # where they think she'll be, a STEP apart. The first one is now
var _mine := PackedVector2Array()  # where I've been
var _misread := false
var _first_try := false  # doesn't know her new attacks yet, and gets every third one wrong at first
var _plan_now := [0, false]
var _waves := {}  # running along the floor: since when


func _ready() -> void:
	get_tree().current_scene = null
	var args := OS.get_cmdline_user_args()
	seed(int(args[0]) if args.size() > 0 else 1)
	var who := args[1] if args.size() > 1 else "good"
	_react = PLAYERS[who][0]
	_slips = PLAYERS[who][1]
	_clumsy = PLAYERS[who][2]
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
		_film.clear()
		_mine.clear()
		_seen = {}
		_since = 0.0
		_misread = false
		_feel = randf_range(FIRST_GUESS.x, FIRST_GUESS.y)
		_lasts = {Radula.State.RECOVER: 1.0, Radula.State.ROAM: 0.7}
		_plan_now = [0, false]
		_waves.clear()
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
			left.append(int(100.0 * _her.health / _her.max_health))
		time += _t
		print("round %s %s %s %d %d %d %s" % ["fury" if fury else "test", who, "win" if _me.health > 0 and not _her.is_fighting() else "loss", _me.health, int(_t), int(100.0 * _her.health / _her.max_health), JSON.stringify(hurt_by)])
		hurt_by = {}
		await frames(10)
	print("%s %s: won %d of %d, %.1f hearts left, %.0f s each. Lost with this much of her left: %s %%" % ["fury" if fury else "test", who, wins, ROUNDS, float(hearts) / maxi(wins, 1), time / ROUNDS, left])
	get_tree().quit()


## Takes in what's to be seen of her, and works out what it means. Nothing else here asks her
## what she's doing or how fast she is.
func _look() -> void:
	var dirs: Array[Vector2] = []  # of the arms on their way
	for throw: Dictionary in _her._throws:
		dirs.append(throw["dir"])
	_film.append({"state": _her.state, "attack": _her.attack, "at": _her.global_position, "side": _her._side, "turn": _her._web_turn,
		"dirs": dirs, "arms": _her._grabbers().size(), "angry": _her.angry})
	_mine.append(_me.global_position)
	var before := _seen
	var at := maxi(0, _film.size() - 1 - roundi(_react * 60.0))
	_seen = _film[at]
	_since += 1.0 / 60.0
	if before.is_empty() or before["state"] != _seen["state"] or before["attack"] != _seen["attack"]:
		if not before.is_empty():
			_learn(before, _since)
		if before.is_empty() or before["attack"] != _seen["attack"]:
			var new_to_us: bool = _first_try and _her._showing and _seen["attack"] not in [Radula.Attack.GRAB, Radula.Attack.SLAP]
			_misread = randf() < (maxf(_slips, 0.3) if new_to_us else _slips)
		if _seen["state"] == Radula.State.WINDUP:
			_webbed = _seen["attack"] == Radula.Attack.WEB and not before.is_empty() and before["attack"] == Radula.Attack.WEB
			_timing = maxf(0.5, randfn(1.0, _clumsy))
		_since = 0.0
	_hit_in = -_since - _react
	_unsure = 0.0
	_overdue = false
	if _seen["state"] == Radula.State.WINDUP:
		# (Still winding up in that picture, so it can't have hit before then)
		_unsure = _usual_windup(_seen["attack"]) / _feel * _clumsy
		_hit_in = maxf(_usual_windup(_seen["attack"]) / _feel * _timing + _hit_in, -_react)
		_overdue = _hit_in < 0.0
	_path.clear()
	for i in AHEAD + 1:
		_path.append(_she_will_be(i * STEP, at))


## That's over, after so many seconds: next time they know better.
func _learn(what: Dictionary, took: float) -> void:
	var then: int = _seen["state"]
	match what["state"]:
		Radula.State.WINDUP:
			if then == Radula.State.STRIKE and took > 0.0:
				_feel = lerpf(_feel, _usual_windup(what["attack"]) / took, LEARN)
		Radula.State.RECOVER:
			if then == Radula.State.ROAM:  # (or she got away)
				_lasts[Radula.State.RECOVER] = lerpf(_lasts[Radula.State.RECOVER], took, LEARN)
		Radula.State.ROAM:
			if then in [Radula.State.WINDUP, Radula.State.LEAP]:
				_lasts[Radula.State.ROAM] = lerpf(_lasts[Radula.State.ROAM], took, LEARN)


## How long she takes for it at a speed of 1.
func _usual_windup(what: Radula.Attack) -> float:
	var time: float = {Radula.Attack.GRAB: _her.grab_windup, Radula.Attack.SLAP: _her.slap_windup, Radula.Attack.TOSS: _her.toss_windup,
		Radula.Attack.WEB: _her.web_windup, Radula.Attack.POUND: _her.pound_hang}.get(what, 1.0)
	return time * (1.0 - WEB_AGAIN) if _webbed and what == Radula.Attack.WEB else time


## In `t` seconds, going by how she moved in picture `at`.
func _she_will_be(t: float, at: int) -> Vector2:
	var pos: Vector2 = _seen["at"]
	if _seen["state"] not in [Radula.State.ROAM, Radula.State.LEAP] or at < 2:
		return pos
	var v: Vector2 = (pos - _film[at - 1]["at"]) * 60.0
	var bend := Vector2.ZERO
	t += _react
	if _seen["state"] == Radula.State.LEAP:
		if _since < 0.04:
			return pos
		bend = (pos - 2.0 * _film[at - 1]["at"] + _film[at - 2]["at"]) * 3600.0
	else:
		t = minf(t, 0.5)  # she doesn't keep going the same way for long
	pos += v * t + bend * t * t * 0.5
	var r := _her._track()
	return pos.clamp(r.position, r.end)


## Where I was so many seconds ago.
func _i_was(ago: float) -> Vector2:
	return _mine[maxi(0, _mine.size() - 1 - roundi(ago * 60.0))]


func _looks_dangerous() -> bool:
	return _seen["state"] not in [Radula.State.RECOVER, Radula.State.HOLDING, Radula.State.ROAR]


func _play() -> void:
	_swing -= 1
	_look()
	for thing in _room.get_children():
		if thing is ShockWave:
			_waves[thing] = _waves.get(thing, 0.0) + 1.0 / 60.0
	for thing: Variant in _waves.keys():
		if not is_instance_valid(thing):
			_waves.erase(thing)
	var want := {}
	if _me.is_caught():
		_caught_t += 1.0 / 60.0
		if _caught_t > _react + 0.15:
			want["arm_2"] = true
		_press(want)
		return
	_caught_t = 0.0
	if _me.state == Player.State.HEALING and _seen["state"] != Radula.State.STRIKE:
		want["heal"] = true
		_press(want)
		return
	if int(_t * 60.0) % 4 == 0:
		_plan_now = _plan()
	var way: int = _plan_now[0]
	var to := _path[0] - _me.global_position
	if _seen["state"] == Radula.State.RECOVER and _waves.is_empty() and _lasts[Radula.State.RECOVER] - _since - _react > 0.12:
		# Now! Straight at her
		way = 0 if absf(to.x) < 56.0 else 1 if to.x > 0.0 else -1
		_plan_now = [way, false]
	if way != 0:
		want["move_right" if way > 0 else "move_left"] = true
	if _plan_now[1] or (_down.has("jump") and _me.velocity.y < 0.0):
		want["jump"] = true
	# In reach: slash. Turning around for it takes a moment of walking at her
	if _swing <= 0 and absf(to.x) < 88.0 and absf(to.y) < 44.0 and _seen["state"] != Radula.State.LEAP:
		var toward := 1 if to.x > 0.0 else -1
		if _me.facing == toward and way != -toward:
			want["arm_2"] = true
			_swing = 22
		elif way == 0:
			want["move_right" if toward > 0 else "move_left"] = true
	elif _me.health < _me.max_health and _me.ink >= _me.heal_ink_cost and _me.is_on_floor() and _calm_for() > _me.heal_time + 0.1 \
			and (_seen["state"] != Radula.State.RECOVER or _me.health == 1):
		want = {"heal": true}
	_press(want)


## How long until something can hurt us right here, as far as we can tell.
func _calm_for() -> float:
	if not _waves.is_empty():
		return 0.0
	match _seen["state"]:
		Radula.State.RECOVER:
			return _lasts[Radula.State.RECOVER] - _since - _react + 0.7
		Radula.State.ROAM:
			return _lasts[Radula.State.ROAM] - _since - _react + 0.55 if (_path[0] - _me.global_position).length() > 170.0 else 0.0
	return 0.0


## Tries out where running and jumping would get us, and picks what gets us hurt the least
## and otherwise to where we'd like to be. Returns which way to run and whether to jump now.
func _plan() -> Array:
	var best := [0, false]
	var best_cost := INF
	var goal := _goal()
	var danger: bool = _seen["state"] not in [Radula.State.ROAM, Radula.State.RECOVER] or not _waves.is_empty()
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
	var hers := _path[0]
	var side := signf(_me.global_position.x - hers.x)
	if side == 0.0:
		side = 1.0
	var gap := 165.0
	if _seen["state"] == Radula.State.RECOVER or _seen["attack"] not in [Radula.Attack.NONE, Radula.Attack.SLAP]:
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
	var grabs: bool = _seen["attack"] == Radula.Attack.GRAB and not _misread
	# Where her arms go. The first: at us, until shortly before she throws
	var aims: Array[Vector2] = []
	aims.resize(_seen["arms"])
	for k in mini(aims.size(), _seen["dirs"].size()):
		aims[k] = _seen["dirs"][k]
	var locks := _hit_in - _her.grab_lock
	var follows := grabs and aims[0] == Vector2.ZERO
	if follows:
		aims[0] = (_i_was(maxf(0.0, -locks)) - _path[0]).normalized()
	var off := 0.0
	var been := [pos]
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
		if follows and t < locks:
			aims[0] = (pos - _path[0]).normalized()
		if grabs:
			for k in range(1, aims.size()):
				var starts := _hit_in + k * _her.grab_gap / _feel
				if aims[k] != Vector2.ZERO or t < starts:
					continue
				# (The later ones go where we were a moment before)
				var moment: float = starts - (_her.fierce_lag if _seen["angry"] else _her.grab_lag)
				var then: Vector2 = _i_was(-moment) if moment < 0.0 else been[mini(been.size() - 1, roundi(moment / STEP))]
				aims[k] = (then - _path[0]).normalized()
		if _hurts(pos, t, aims):
			cost += 1000.0 * (1.6 - t)
		off += absf(pos.x - goal.x) + absf(pos.y - goal.y) * 0.4
	return cost + off / AHEAD + (6.0 if jump_after >= 0 else 0.0) - (8.0 if first_way == int(_plan_now[0]) else 0.0)


## Would we get hurt there in `t` seconds?
func _hurts(pos: Vector2, t: float, aims: Array[Vector2]) -> bool:
	for thing: Node2D in _waves:
		if _waves[thing] < _react * (1.3 if _misread else 1.0) or not is_instance_valid(thing):
			continue
		if absf(pos.x - thing.global_position.x - (thing as ShockWave).speed * t) < 28.0 and pos.y + 20.0 > thing.global_position.y - ShockWave.HEIGHT - 4.0:
			return true
	var her := _path[mini(AHEAD, roundi(t / STEP))]
	if _misread or _seen["attack"] == Radula.Attack.NONE:
		return _looks_dangerous() and _touch(pos, her, Radula.HALF)
	var since := t - _hit_in  # of the strike
	var to := pos - her
	match _seen["attack"]:
		Radula.Attack.GRAB:
			for k in aims.size():
				var length := _her.grab_speed * _feel * (since + _unsure - k * _her.grab_gap / _feel)
				if aims[k] != Vector2.ZERO and length > 0.0 and length < _her.grab_range * 1.6 and _on_line(to, aims[k], minf(length, _her.grab_range)):
					return true
		Radula.Attack.SLAP:
			if _could_hit(since, _her.slap_time) and Vector2(maxf(absf(to.x) - 11.0, 0.0), maxf(absf(to.y) - 20.0, 0.0)).length() < _her.slap_reach + 6.0 and to.x * _seen["side"] > -17.0:
				return true
		Radula.Attack.WEB:
			if _could_hit(since, _her.web_time):
				for i in Radula.WEB_ARMS:
					if _on_line(to, Vector2.from_angle(_seen["turn"] + TAU * i / Radula.WEB_ARMS), 2000.0):
						return true
		Radula.Attack.POUND:
			var x := her.x
			if _seen["state"] == Radula.State.WINDUP:  # follows us until shortly before
				x = move_toward(x, _me.global_position.x, 420.0 * maxf(0.0, _hit_in + _react - 0.16))
			var y := _her._track().position.y + _her.pound_speed * maxf(0.0, since)
			if y < _her._track().end.y + 40.0:
				return _touch(pos, Vector2(x, minf(y, _her._track().end.y)), Radula.HALF)
			var rolled := (y - _her._track().end.y) / _her.pound_speed * _her.wave_speed * _feel + 26.0
			return absf(absf(pos.x - x) - rolled) < 26.0 and pos.y + 20.0 > _room.arena.end.y - ShockWave.HEIGHT
	return _looks_dangerous() and _touch(pos, her, Radula.HALF)


## A hit that lasts this long: could it be on `since` seconds after they think it starts?
func _could_hit(since: float, lasts: float) -> bool:
	return since > -0.03 - _unsure and (_overdue or since < lasts + 0.03 + _unsure)


func _touch(pos: Vector2, other: Vector2, half: Vector2) -> bool:
	return absf(pos.x - other.x) < half.x + 11.0 + SIDE_MARGIN and absf(pos.y - other.y) < half.y + 20.0 + 5.0


func _on_line(to: Vector2, dir: Vector2, length: float) -> bool:
	var wide := absf(dir.y) * 11.0 + absf(dir.x) * 20.0 + Radula.ARM_RADIUS + 5.0
	return absf(to.cross(dir)) < wide and to.dot(dir) > -10.0 and to.dot(dir) < length + absf(dir.x) * 11.0 + absf(dir.y) * 20.0 + 5.0


func _press(want: Dictionary) -> void:
	for key in KEYS:
		if want.has(key) and not _down.has(key):
			Input.action_press(key)
		elif _down.has(key) and not want.has(key):
			Input.action_release(key)
	_down = want
