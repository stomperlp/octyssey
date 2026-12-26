extends Node
## Tuning aid for pebble ball: simulated players play whole games against Pia, pressing real
## inputs. Use it after changing Pia.SKILLS or how the ball flies. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/court_sim.tscn -- BOT WINS [GAMES] [SEED]
## BOT, from bad to good (see BOTS): new, average, good, expert. They all stand still to throw if
## Pia leaves them the time, catch the ball with the key down, and jump for it, but see things
## later or sooner, aim worse or better, and take the ball from her less or more often.
## WINS: how often you've beaten her before, 0 to 2 (she's better every time).
## Before you trust what the bots say about her, check that they are what they're called:
##   ... res://tests/court_sim.tscn -- drill [TRIES] [SEED]
## lets each of them throw without her in the way, and Pia without you in hers. A better one has to
## hit more often. The same goes for the points in games against the same Pia.
## LOG=1 in front of it prints who had the ball when, LOG=2 also what happens in between.

const BOTS := {
	"new": {"react": 0.45, "off": 40.0, "steal": 0.3, "jumps": 0.2},
	"average": {"react": 0.32, "off": 24.0, "steal": 0.6, "jumps": 0.5},
	"good": {"react": 0.24, "off": 12.0, "steal": 0.9, "jumps": 0.8},
	"expert": {"react": 0.17, "off": 4.0, "steal": 1.0, "jumps": 0.8},
}
const KEYS: Array[String] = ["move_left", "move_right", "move_up", "move_down", "jump", "arm_3"]
const VARIES := 0.3  # so much quicker or slower than usual it sees things: nobody is a clockwork
const TIME_LIMIT := 240.0
const RUN := 190.0
const ARMS := 100.0
const JUMPS := 130.0
const HURRY := 170.0  # with Pia this near there's no time to walk to a better spot

var court: Court
var bot: Dictionary
var _film: Array[Dictionary] = []  # what there was to see, frame by frame
var _late := 0.3  # how old what it sees is, this time
var _with: Node2D
var _hers_before := false  # she had it already, as far as it knows
var _will_steal := false
var _will_jump := false
var _aim_off := 0.0
var _rest_t := 0.0  # until it reaches for the ball again
var _aiming := 0
var _was_off := INF
var _dribbles := false
var _how := ""
var _said := {}


func _ready() -> void:
	SaveFile.pattern = "user://save_sim_%d.cfg"
	var args := OS.get_cmdline_user_args()
	get_tree().current_scene = null
	if args[0] == "drill":
		await _drill(int(args[1]) if args.size() > 1 else 60, int(args[2]) if args.size() > 2 else 1)
		get_tree().quit()
		return
	bot = BOTS[args[0]]
	var wins := int(args[1])
	var games := int(args[2]) if args.size() > 2 else 6
	seed(int(args[3]) if args.size() > 3 else 1)
	var won := 0
	var time := 0.0
	var points := Vector2i.ZERO
	var unfinished := 0
	for i in games:
		await _open_court()
		Game.remember(Court.WINS, wins)
		court.pia.did.connect(func(what: String) -> void: _said[what] = _said.get(what, 0) + 1)
		court.start()
		_film.clear()
		var t := 0.0
		while court.playing and t < TIME_LIMIT:
			await get_tree().physics_frame
			t += 1.0 / 60.0
			_play(1.0 / 60.0)
		_let_go_of_keys()
		won += int(court.yours >= Court.POINTS)
		unfinished += int(court.playing)
		points += Vector2i(court.yours, court.hers)
		time += t
		court.free()
		await get_tree().physics_frame
	print("%s, %d wins before: won %d of %d, points %d : %d, %.0f s a game%s, Pia did %s" % [args[0], wins, won, games, points.x, points.y, time / games,
		", %d NOT FINISHED" % unfinished if unfinished > 0 else "", _said])
	get_tree().quit()


func _open_court() -> void:
	court = (load("res://levels/court.tscn") as PackedScene).instantiate() as Court
	get_tree().root.add_child.call_deferred(court)
	await court.ready
	await get_tree().physics_frame


var _log_last := []
var _log_t := 0


## LOG=1: who has the ball, from where they throw it, and the score.
func _log() -> void:
	_log_t += 1
	var ball := court._ball
	var now := [ball.holder, court.yours, court.hers]
	if now != _log_last or (OS.get_environment("LOG") == "2" and _log_t % 12 == 0):
		var who := "nobody" if ball.holder == null else "YOU" if ball.holder == court.player else "PIA"
		print("%5.1f %-6s ball %s v %s  you %s  pia %s %s left %.2f  %d : %d  %s  (she wants %.0f in %.2f, hop %.2f, hands %.2f)" % [_log_t / 60.0, who, ball.position.round(), ball.linear_velocity.round(), court.player.position.round(), court.pia.position.round(), Pia.Plan.keys()[court.pia.plan], ball.time_left, court.yours, court.hers, _how, court.pia._catch_x, court.pia._catch_in, court.pia._hop_in, court.pia._hands_t])
	_log_last = now


func _let_go_of_keys() -> void:
	for key in KEYS:
		Input.action_release(key)


# ---------------------------------------------------------------- throwing on their own

## Everybody gets the same balls dropped in front of them, from near to far. How many go
## in?
func _drill(tries: int, number: int) -> void:
	for who: String in BOTS:
		bot = BOTS[who]
		await _open_court()
		court.start()
		court.pia.doing = Pia.Doing.WAITING
		var hits := 0
		var thrown := 0
		for i in tries:
			seed(number * 1000 + i)
			_let_go_of_keys()
			_aiming = 0
			_film.clear()
			court.yours = 0
			court.pia.position.x = 200.0
			court.player.tentacles.cancel()
			var gap := lerpf(255.0, 345.0, float(i) / tries)  # (from nearer or further away it would have to dribble first)
			court.player.position = Vector2(court.your_basket.position.x - gap, 619.5)
			court.player.velocity = Vector2.ZERO
			await _give(court.player, court.player.position + Vector2(30, -110))
			var had := false
			for f in 320:
				await get_tree().physics_frame
				if had and court._ball.holder == null:
					break
				had = had or court._ball.holder == court.player
				_play(1.0 / 60.0)
			thrown += int(had and court._ball.thrown_by == court.player and court._ball.since_throw < 0.2)
			hits += int(await _goes_in(true))
		print("drill %s: %d of %d in (%d %%), %d thrown" % [who, hits, tries, 100 * hits / tries, thrown])
		court.free()
		await get_tree().physics_frame
	_let_go_of_keys()
	for level in Pia.SKILLS.size():
		await _open_court()
		Game.remember(Court.WINS, level)
		court.start()
		court.player.position = Vector2(1180, 619.5)
		var hits := 0
		var threw := 0
		var slams := 0
		for i in tries:
			seed(number * 1000 + i)
			court.hers = 0
			court.pia.position.x = 270.0 + lerpf(60.0, 420.0, float(i) / tries)
			court.pia.ready_up()
			await _give(court.pia, court.pia.position + Vector2(0, -40))
			var pia := court.pia
			for f in 900:
				await get_tree().physics_frame
				if court.hers > 0 or (court._ball.thrown_by == pia and court._ball.holder == null and pia._hands_t > 0.55):
					break
			slams += int(court.hers > 0)
			threw += int(court.hers == 0)
			if court.hers == 0:
				pia.doing = Pia.Doing.WAITING
				hits += int(await _goes_in(false))
				pia.doing = Pia.Doing.PLAYING
		print("drill Pia, level %d: %d of %d throws in (%d %%), and %d slams" % [level + 1, hits, threw, 100 * hits / maxi(threw, 1), slams])
		court.free()
		await get_tree().physics_frame


func _give(who: Node2D, at: Vector2) -> void:
	var ball := court._ball
	ball.knock_loose(Vector2.ZERO)
	for f in 20:
		await get_tree().physics_frame
	court._next_t = 0.0
	ball.dead = false
	ball.teleport(at)
	ball._slips_t = 0.0
	ball.since_throw = 10.0
	court.pia._hands_t = 0.0
	ball.kept_for = who
	court._kept_t = 5.0


func _goes_in(yours: bool) -> bool:
	for f in 130:
		await get_tree().physics_frame
		if (court.yours if yours else court.hers) > 0:
			return true
	return false


# ---------------------------------------------------------------- playing

func _hold(key: String, down: bool) -> void:
	if down != Input.is_action_pressed(key):
		if down:
			Input.action_press(key)
		else:
			Input.action_release(key)


func _go(to_x: float, close := 10.0) -> void:
	var way := to_x - court.player.position.x
	_hold("move_right", way > close)
	_hold("move_left", way < -close)


func _play(delta: float) -> void:
	var ball := court._ball
	if ball == null:
		return
	if OS.has_environment("LOG"):
		_log()
	var me := court.player
	_film.append({"at": ball.position, "v": ball.linear_velocity, "hers": ball.holder == court.pia, "open": ball.is_open, "her_x": court.pia.position.x, "her_y": court.pia.position.y})
	if ball.holder != _with:
		_with = ball.holder
		_hold("jump", false)
		_late = float(bot["react"]) * clampf(randfn(1.0, VARIES), 0.4, 1.8)
		_will_jump = randf() < bot["jumps"]
	_hold("move_down", false)
	if ball.holder == me:
		_throw_it(ball, me)
		return
	_aiming = 0
	_hold("move_up", false)
	if not me.grips.arms.is_empty():  # reached past the ball and has hold of the floor or a wall: let go
		_hold("arm_3", not Input.is_action_pressed("arm_3"))
		return
	if _dribbles and ball.holder == null and ball.thrown_by == me and ball.position.distance_to(me.position) < ARMS:
		_hold("move_down", true)  # it's coming back up
		return
	_dribbles = false
	_rest_t -= delta
	# What it sees is a bit old (react), but it can tell where a flying ball has got to since.
	# What it has thrown itself is no surprise.
	var late := 0 if ball.holder == null and ball.thrown_by == me else roundi(_late * 60.0)
	var seen: Dictionary = _film[maxi(0, _film.size() - 1 - late)]
	if seen["hers"]:
		if not _hers_before:
			_will_steal = randf() < bot["steal"]
		_hers_before = true
		_hold("jump", false)
		var earlier: Dictionary = _film[maxi(0, _film.size() - 7 - late)]
		var her_x: float = seen["her_x"] + (seen["her_x"] - earlier["her_x"]) * late / 6.0
		_go(her_x + signf(court.her_basket.position.x - her_x) * 40.0)
		if _will_steal and seen["open"] and seen["at"].distance_to(me.position) < ARMS + 15.0:
			_reach_for(seen["at"], me)
		else:
			_hold("arm_3", false)
		return
	_hers_before = false
	# To where it can have it first, jumping if it has to
	var flight := _flight(seen["at"], seen["v"], late + 110)
	var now: Vector2 = seen["at"] if late == 0 else flight[mini(late, flight.size()) - 1]
	var to_x := flight[-1].x
	var jump := false
	for i in range(late, flight.size()):
		var time := (i - late) / 60.0
		var up := me.position.y - flight[i].y - ARMS * 0.8
		if absf(flight[i].x - me.position.x) - 60.0 > RUN * maxf(0.0, time - 0.1) or up > (JUMPS if _will_jump else 0.0):
			continue
		to_x = flight[i].x
		jump = up > 0.0 and time < 0.12 + 0.4 * up / JUMPS
		break
	_hold("jump", (jump and me.is_on_floor()) or (Input.is_action_pressed("jump") and me.velocity.y < -20.0 and not me.is_on_floor()))
	_go(clampf(to_x, 80.0, 1200.0), 25.0)
	if now.distance_to(me.position) < ARMS + 8.0 and ball.is_free_for(me) and (ball.thrown_by != me or ball.since_throw > 0.25):
		_reach_for(now, me)
	else:
		_hold("arm_3", false)


## Like Ball.path, but it bounces off the floor and the walls.
func _flight(at: Vector2, v: Vector2, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var ground := court.pia.floor_y - Ball.SIZE
	for i in steps:
		v = Ball.slowed(v)
		at += v / 60.0
		if at.y > ground:
			at.y = ground
			v.y *= -Ball.BOUNCE
		if at.x < 64.0 + Ball.SIZE or at.x > 1216.0 - Ball.SIZE:
			at.x = clampf(at.x, 64.0 + Ball.SIZE, 1216.0 - Ball.SIZE)
			v.x *= -Ball.BOUNCE
		out.append(at)
	return out


## Keeps the key down as it catches the ball, so it's winding up at once.
func _reach_for(at: Vector2, me: Player) -> void:
	_point_at(at, me)
	if _rest_t <= 0.0:
		_hold("arm_3", true)
		if me._arms[2].state in [Arm.State.RETRACT, Arm.State.ATTACHED]:
			_hold("arm_3", false)  # missed, or it's stuck to the floor: once more
			_rest_t = 0.1


func _point_at(at: Vector2, me: Player) -> void:
	var to := at - me.position
	_hold("move_up", to.y < -absf(to.x) * 0.45)
	_hold("move_down", to.y > absf(to.x) * 0.45 and not me.is_on_floor())
	if absf(to.x) > absf(to.y) * 0.45:
		_hold("move_right", to.x > 0.0)
		_hold("move_left", to.x < 0.0)


## With Pia away it walks to where a full throw fits, and takes its time. Else it jumps, and lets
## go when the dots look right to this one (off). Too near for both: a short throw back. Too far:
## one ahead. With room around it, it dribbles there instead.
func _throw_it(ball: Ball, me: Player) -> void:
	var ring := court.your_basket.position
	var side := signf(ring.x - me.position.x)
	var gap := absf(ring.x - me.position.x)
	var late := roundi(float(bot["react"]) * 60.0)
	var seen: Dictionary = _film[maxi(0, _film.size() - 1 - late)]
	var near: bool = Vector2(seen["her_x"], seen["her_y"] - 30.0).distance_to(me.position) < HURRY
	var clicks := me._arms[2].clicks
	if _aiming == 0:
		_aim_off = randfn(0.0, bot["off"])
		_was_off = INF
		_how = _pick(gap, near)
	elif _how == "floor" and near and me.is_on_floor():
		_how = _pick(gap, near)
	_aiming += 1
	_dribbles = _how in ["back", "ahead"] and not near and me.is_on_floor()
	_hold("arm_3", true)
	if _dribbles:
		_hold("jump", false)
		_hold("move_up", false)
		_hold("move_down", true)
		_hold("move_right", (side > 0.0) == (_how == "ahead"))
		_hold("move_left", (side > 0.0) != (_how == "ahead"))
		return
	_hold("move_up", true)
	# How much too far it would go, thrown at the hoop right now
	var way := Vector2(side, -1).normalized() * me.throw_speed * Ball.THROW * ThrowCharge.POWER[clicks] + Vector2(0, -60)
	var off := (_comes_down(ball.global_position, way, ring.y) - ring.x) * side - _aim_off
	match _how:
		"floor":
			_hold("jump", false)
			_hold("move_right", (off < -4.0 if side > 0.0 else off > 4.0) and clicks == 3)
			_hold("move_left", (off > 4.0 if side > 0.0 else off < -4.0) and clicks == 3)
			if clicks > 0 and (absf(off) < 6.0 or court._held_t > Court.HOLD_TIME - 0.05):
				_fling(side)
		"jump":
			_hold("move_right", false)
			_hold("move_left", false)
			_hold("jump", true)
			if clicks > 0 and not me.is_on_floor() and (absf(off) < 6.0 or (_was_off < 0.0) != (off < 0.0) and minf(absf(off), absf(_was_off)) < 20.0 or court._held_t > Court.HOLD_TIME - 0.05):
				_fling(side)
			_was_off = off
		"back":
			if clicks >= 1:
				_fling(-side)
		"ahead":
			_hold("move_right", side > 0.0)
			_hold("move_left", side < 0.0)
			_hold("jump", near)
			if clicks >= (1 if near else 2):
				_fling(side)


## Points there and lets go in the same moment.
func _fling(way: float) -> void:
	_hold("move_right", way > 0.0)
	_hold("move_left", way < 0.0)
	_hold("arm_3", false)


func _pick(gap: float, near: bool) -> String:
	var full := _fits_from(3, 0.0)
	if not near and absf(gap - full) < 50.0:
		return "floor"
	for clicks: int in [1, 2, 3]:
		if gap > _fits_from(clicks, 20.0) - 15.0 and gap < _fits_from(clicks, 125.0) + 15.0 and _fits_from(clicks, 125.0) > 0.0 and _fits_from(clicks, 20.0) > 0.0:
			return "jump"
	# Back away from the hoop, if there's room for it before the wall. Else past it, to the other side
	var ring := court.your_basket.position.x
	var x := court.player.position.x
	var behind := 1216.0 - x if x > ring else x - 64.0
	return "back" if gap < full and behind > minf(_fits_from(3, 20.0), full) - gap + 30.0 else "ahead"


## How far from the hoop a throw with so many clicks goes in, from this high up. 0: it doesn't.
func _fits_from(clicks: int, up: float) -> float:
	var way := Vector2(1, -1).normalized() * 720.0 * Ball.THROW * ThrowCharge.POWER[clicks] + Vector2(0, -60)
	return maxf(0.0, _comes_down(Vector2(0, court.pia.floor_y - 20.5 - 46.0 - up), way, court.your_basket.position.y))


## Where it comes down at this height, or -INF.
func _comes_down(from: Vector2, way: Vector2, height: float) -> float:
	var flight := Ball.path(from, way, 160)
	for i in range(1, flight.size()):
		if flight[i - 1].y < height and flight[i].y >= height:
			return flight[i].x
	return -INF
