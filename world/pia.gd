class_name Pia
extends Npc
## Pia, the hermit crab with a basketball shirt for a shell. Off the court she's somebody to
## talk to. On it (see Court) she plays against you, by your rules and with nothing you don't
## have: as fast as you with two arms planted, jumps as high, winds up as long, throws no
## harder, and reaches less far. What she has is a plan:
##   - The ball is loose, or you've thrown it: a moment later (react) she has worked out where
##     she can get to in time (_find_catch), runs there and jumps into its way if she has to,
##     right up to the hoop.
##   - She has it (_choose): she looks for the throw you can't get to, from either side of the
##     hoop. If you're standing in front of her, ready to jump, she holds on and waits until
##     you do. If you come close, she dribbles or throws the ball past you and runs after it.
##     With nobody near she slams it, or shows off.
##   - You have it: she comes and takes it, if you let her claw near it for a moment (snatch).
## She sees what you do a moment late (react), like anybody.
## She doesn't always go equally fast: she strolls when there's time and sprints when it's close.
## How good she is goes up with every game you win (see SKILLS).

## Something you'd want to hear about: one of Court.PLACEHOLDER_BARKS.
signal did(what: String)

enum Doing { WAITING, PLAYING }
enum Plan {
	CARRY,  ## to a good spot
	WAIT,  ## stands there with the ball up and watches you
	SHOOT,
	JUMP_SHOT,
	SLAM,  ## jumps up and carries it down through the hoop
	SHOW_OFF,
}

const WALL := 26.0  # from her middle to the wall, at most this near
const SPEED := 190.0 * (1.0 + 2 * 0.4)  # yours with two arms planted (Player.run_speed, grip_speed_bonus)
const GRAVITY := 620.0
const HOP := 413.0  # 138 px, like you (Player.jump_height), but it takes her longer
const REACH := 36.0  # she picks it up this close to her claw. You: 110
const EASY_REACH := 24.0  # what she counts on when she thinks ahead
const HANDS_FULL := 0.7  # after a lost ball she can't pick it up for a moment
const HANDS_PASS := 0.5  # after one to herself. You: at once
const CLOCK_LOW := 0.2  # with less time than this left she lets her own ball touch the floor first
const ALERT := 1.0  # for this long after she has noticed something, she notices the next thing twice as fast
const EASE := 7.0  # how quickly she gets going, in the water (you: Player.ground_response, 8.5)
const EASE_AIR := 3.8  # like you
const GET_GOING := 0.17  # seconds she loses with that
const GET_GOING_AIR := 0.27
const CLAW := Vector2(30, -26)
const RAISED := Vector2(6, -66)
const WARNING := Color(1.6, 1.25, 0.9)

const STROLL := 0.4  # share of her speed when there's no hurry
const MOOD_LASTS := Vector2(0.4, 1.3)
const MOOD := Vector2(0.6, 1.0)

const THINK_AGAIN := 0.1  # seconds between two looks at where the ball's going
const CHOOSE_AGAIN := 0.05  # and at what to do with it
const AHEAD := 130  # she thinks this many frames ahead
const PASS_AHEAD := 100  # with her own passes
const YOUR_SPEED := 215.0  # what she expects of you
const YOUR_ARMS := 105.0
const YOUR_NERVES := 0.22
const YOUR_LANDING := 0.3  # you've jumped: that much later you're there
const TOO_CLOSE := 150.0  # you could soon take it from her
const READY := 270.0  # you could jump up in front of her from here

const SPOT := 150.0  # her favourite distance from the hoop, on either side
const WOUND_UP := 0.25  # with you near she runs for so long before she throws, unless your arm's coming
const LATE := 0.13  # with less time than this left she lets go of it
const TIMES: Array[float] = [0.6, 0.7, 0.8, 0.9, 1.0, 1.1, 1.2, 1.35, 1.5, 1.7]  # a throw at the hoop flies this long: flat or high
const STEEP := 170.0  # and comes down at least this fast
const JUMP_SHOT_AFTER := 0.42  # seconds after the jump
const JUMP_SHOT_UP := 115.0  # that high she is by then
const SLAM_FROM := 60.0  # from the hoop
const SLAM_TAKES := 0.62  # seconds in the air
const SLAM_DOWN := 0.42  # then she brings it down
const UNDER_IT := 90.0  # from this near below the hoop a throw would only hit it from underneath
const NOBODY_NEAR := 260.0
const PASS_LANDS: Array[float] = [-200.0, 90.0, 170.0, 250.0, 330.0]  # that far ahead
const PASS_TIMES: Array[float] = [0.65, 1.0, 1.4]  # low or high
const DRIBBLES: Array[float] = [0.4, 0.75, 1.15]  # down onto the floor, this steep
const DARES := Vector2(1.0, 4.0)  # after so many seconds with the ball she starts to dare more, and by then the most
const NO_GAIN := 60.0  # px: this near to her spot, a pass gets her nowhere
const IN_BETWEEN := 120.0  # px: near enough to jump in between when you're about to catch it
const YOUR_DRIBBLE := 200.0  # px: and to go for the ball while you dribble
const SAFE := 420.0  # how much it counts that you can't get it, next to px gained

## One for each game you've won so far, and the last one from then on. Her speed, her jump and
## her arms never change.
##   react    seconds until she sees what you or the ball are doing
##   misjudge how far off she is about where the ball goes, in px
##   spread   how far off her throws are, in px (the hoop lets about 20 through)
##   snatch   seconds her claw has to be at your ball to take it
##   distance how far from you she waits when you'll have the ball first, in px
##   keeps    how often she goes after your throw all the way up to the hoop
##   patience seconds she waits for you to jump first
##   cunning  how often she picks the best of what she could do, instead of just something
##   slams    how often she slams it when nobody's near
##   shows    how often she shows off when there's time
const SKILLS: Array[Dictionary] = [
	{"react": 0.3, "misjudge": 22.0, "spread": 86.0, "snatch": 0.4, "distance": 60.0, "keeps": 0.35, "patience": 0.4, "cunning": 0.5, "slams": 0.1, "shows": 0.15},
	{"react": 0.22, "misjudge": 15.0, "spread": 68.0, "snatch": 0.3, "distance": 45.0, "keeps": 0.55, "patience": 0.8, "cunning": 0.8, "slams": 0.3, "shows": 0.3},
	{"react": 0.11, "misjudge": 4.0, "spread": 60.0, "snatch": 0.1, "distance": 5.0, "keeps": 0.97, "patience": 1.2, "cunning": 1.0, "slams": 0.9, "shows": 0.4},
]

var doing := Doing.WAITING
var skill := SKILLS[0]
var ball: Ball
var her_basket: Basket  ## where she throws
var your_basket: Basket  ## what she guards
var field := Vector2(64, 1216)  ## from wall to wall
var far_line := 320.0  ## three points from this far away
var floor_y := 0.0
var plan := Plan.CARRY
var _speed := Vector2.ZERO
var _looks := -1.0
var _charge_t := 0.0  # winding up since she caught it, like you
var _in_plan_t := 0.0
var _choose_t := 0.0
var _waited := 0.0  # with this ball
var _mine_t := 0.0  # how long it has been hers, passes to herself included
var _spot_x := 0.0
var _shot := {}  # the throw she has picked, see _best_shot
var _no_look := false
var _slams := false  # would she, with this ball?
var _shows := false  # would she show off before she throws?
var _fancy := false  # or while she does?
var _hands_t := 0.0
var _quick := 0.0  # how fast she wants to go right now
var _mood := 1.0
var _mood_t := 0.0
var _think_t := 0.0
var _catch_x := 0.0  # where she'll get the ball
var _catch_in := 0.0  # and in how many seconds
var _hop_in := INF  # when she has to jump for that
var _keeps := true  # goes after this throw as high as she can jump
var _off := 0.0  # how wrong she is about it this time
var _notice_t := 0.0  # until she's seen what just happened
var _snatch_t := 0.0  # her claw has been at your ball for so long
var _had_it: Node2D  # who had the ball last frame
var _film: Array[Dictionary] = []  # you, frame by frame: she sees it a bit late
var _step_t := 0.0
var _spin_t := 0.0
var _pat_t := 0.0

@onready var _claw: Node2D = $Visual/Body/Claw
@onready var _legs: Node2D = $Visual/Body/Legs


func _ready() -> void:
	super()
	floor_y = position.y


## The game's on. `wins`: how many you've won against her.
func play(wins: int) -> void:
	skill = SKILLS[mini(wins, SKILLS.size() - 1)]
	doing = Doing.PLAYING
	on = false
	_film.clear()
	ready_up()


func stop() -> void:
	doing = Doing.WAITING
	on = true
	ready_up()


## Forgets what she was up to (after a basket, say).
func ready_up() -> void:
	plan = Plan.CARRY
	_think_t = 0.0
	_notice_t = 0.0
	_snatch_t = 0.0
	_hop_in = INF
	_keeps = true
	_catch_x = position.x
	_catch_in = 0.0


## Whoever has just lost the ball can't have it back at once.
func fumble() -> void:
	_hands_t = HANDS_FULL


func on_floor() -> bool:
	return position.y >= floor_y


## How fast she's going, to the right.
func going() -> float:
	return _speed.x


func _physics_process(delta: float) -> void:
	super(delta)
	_hands_t -= delta
	_notice_t -= delta
	_in_the_mood(delta)
	var to_x := position.x
	if doing == Doing.PLAYING:
		_watch_you()
		_see_who_has_it()
		_mine_t = 0.0 if ball.holder is Player or ball.dead else _mine_t + delta
		if ball.holder == self:
			to_x = _attack(delta)
		elif ball.holder != null:
			to_x = _defend(delta)
		else:
			to_x = _chase(delta)
		_hop_in -= delta
		if _hop_in <= 0.0:
			_hop()
	else:
		to_x = clampf(position.x, field.x + 340.0, field.y - 340.0)  # back to where you can talk
		_hurry(to_x, 1.0)
	_move(to_x, delta)
	if ball != null and ball.holder == self:
		ball.hold_point = global_position + (Vector2(_looks, 1) * (RAISED if _is_lifted() else CLAW))


func _move(to_x: float, delta: float) -> void:
	var way := clampf(to_x, field.x + WALL, field.y - WALL) - position.x
	var want := clampf(way * 8.0, -_quick, _quick)
	_speed.x = Water.ease_to(_speed.x, want, EASE if on_floor() else EASE_AIR, delta)
	if absf(_speed.x) < 1.0 and absf(way) < 1.0:
		_speed.x = 0.0
	_speed.y += GRAVITY * delta
	position += _speed * delta
	if position.y >= floor_y:
		position.y = floor_y
		_speed.y = 0.0


func _hop(height := HOP * HOP / (2.0 * GRAVITY)) -> void:
	_hop_in = INF
	if on_floor():
		_speed.y = -sqrt(2.0 * GRAVITY * height)
		position.y -= 0.1


func _is_lifted() -> bool:
	if not on_floor() and absf(position.x - your_basket.global_position.x) < SLAM_FROM + 20.0:
		return true
	return plan in [Plan.WAIT, Plan.SHOOT, Plan.JUMP_SHOT] or (plan == Plan.SLAM and _in_plan_t < SLAM_DOWN)


# ---------------------------------------------------------------- how fast she goes

func _in_the_mood(delta: float) -> void:
	_mood_t -= delta
	if _mood_t <= 0.0:
		_mood_t = randf_range(MOOD_LASTS.x, MOOD_LASTS.y)
		_mood = randf_range(MOOD.x, MOOD.y)


## Fast enough to be there in `time` seconds, but no slower than a stroll, and only as fast as
## she feels like. If that's not enough, she sprints.
func _hurry(to_x: float, time: float) -> void:
	var need := absf(to_x - position.x) / maxf(time, 0.05) * 1.15
	_quick = SPEED if need > SPEED * _mood else maxf(need, SPEED * STROLL)


# ---------------------------------------------------------------- what she sees

func _watch_you() -> void:
	var you := get_tree().get_first_node_in_group("player") as Player
	_film.append({"at": you.global_position, "v": you.velocity, "down": you.is_on_floor(), "arm": you._arms.any(func(a: Arm) -> bool: return a.state == Arm.State.EXTEND)})
	if _film.size() > 60:
		_film.pop_front()


## You, a moment ago, and where that puts you now.
func _seen() -> Dictionary:
	var late := roundi(float(skill["react"]) * 60.0)
	var then: Dictionary = _film[maxi(0, _film.size() - 1 - late)]
	return {"at": then["at"] + then["v"] * Vector2(1.0, 0.0 if then["down"] else 0.5) * late / 60.0, "v": then["v"], "down": then["down"], "arm": then["arm"]}


## The ball has changed hands or was thrown: it takes her a moment to see that.
func _see_who_has_it() -> void:
	if ball.holder == _had_it:
		return
	_had_it = ball.holder
	_think_t = 0.0
	_snatch_t = 0.0
	_hop_in = INF
	if ball.holder == self:
		return
	if ball.holder == null and ball.thrown_by == self:
		_notice_t = 0.0
	elif _notice_t <= 0.0:  # (else she's about to see it anyway)
		_notice_t = float(skill["react"]) * (0.5 if _notice_t > -ALERT else 1.0)
	if ball.holder == null:
		_off = randfn(0.0, float(skill["misjudge"]) * (0.4 if ball.thrown_by == self else 1.0))  # (her own she knows better)
		if ball.thrown_by != self:
			_keeps = randf() < float(skill["keeps"])


## Where the ball will be, frame by frame, bouncing off the floor and the walls.
## `spin`: how fast its edge turns. The floor slows the ball until the two match.
func _flight(at: Vector2, v: Vector2, steps: int, spin := INF) -> PackedVector2Array:
	var out := PackedVector2Array()
	var ground := floor_y - Ball.SIZE
	if spin == INF:
		spin = 12.0 * Ball.SIZE * signf(v.x)  # (see Pebble.throw)
	for i in steps:
		v = Ball.slowed(v)
		at += v / 60.0
		if at.y > ground:
			at.y = ground
			var rub := 0.4 * (1.0 + Ball.BOUNCE) * absf(v.y)
			var push := clampf((spin - v.x) / 3.0, -rub, rub)
			v.x += push
			spin -= push * 2.0
			v.y *= -Ball.BOUNCE
		if at.x < field.x + Ball.SIZE or at.x > field.y - Ball.SIZE:
			at.x = clampf(at.x, field.x + Ball.SIZE, field.y - Ball.SIZE)
			v.x *= -Ball.BOUNCE
		out.append(at)
	return out


# ---------------------------------------------------------------- the ball is loose

func _chase(delta: float) -> float:
	if ball.kept_for is Player:
		var post := your_basket.global_position.x - SPOT * signf(your_basket.global_position.x - (field.x + field.y) * 0.5)
		_hurry(post, 1.5)
		return post
	var off := ball.global_position - (global_position + Vector2(0, CLAW.y))
	if absf(off.x) > 4.0:
		_looks = signf(off.x)
	if _hands_t <= 0.0 and off.length() < REACH and ball.is_free_for(self) and not _must_bounce():
		_take()
		return position.x
	if _notice_t > 0.0:
		return _catch_x  # (hasn't seen it yet: on with whatever she was doing)
	_think_t -= delta
	_catch_in -= delta
	if _think_t <= 0.0:
		_think_t = THINK_AGAIN
		_find_catch()
	_hurry(_catch_x, _catch_in)
	return _catch_x


## Where she goes for it.
func _find_catch() -> void:
	var flight := _flight(ball.global_position, ball.linear_velocity, AHEAD, ball.angular_velocity * Ball.SIZE)
	var got := _first_catch(flight, maxf(_hands_t, _bounces_in(flight) if _must_bounce() else 0.0), _keeps)
	if randf() < float(skill["cunning"]):
		var yours := _your_catch(flight)
		var dribbled := ball.patted and ball.thrown_by is Player and absf(ball.global_position.x - position.x) < YOUR_DRIBBLE
		if yours.y < got.y - 0.1 and not dribbled:  # you'll have it first: then she's better off in your way
			var ring := your_basket.global_position.x
			_catch_x = move_toward(yours.x, ring, float(skill["distance"]))
			_catch_in = yours.y
			_hop_in = INF
			var up := floor_y + CLAW.y - EASY_REACH - flight[mini(int(yours.y * 60.0), flight.size() - 1)].y
			if on_floor() and up > 0.0 and up < HOP * HOP / (2.0 * GRAVITY) and absf(yours.x - position.x) < IN_BETWEEN:
				_catch_x = yours.x
				_hop_in = maxf(0.0, yours.y - (HOP - sqrt(HOP * HOP - 2.0 * GRAVITY * up)) / GRAVITY)
			return
	_catch_x = got.x + _off * clampf(got.y, 0.2, 1.0)
	_catch_in = got.y
	_hop_in = got.z


## Her clock's nearly up: catching it again before it's been on the floor wouldn't help her.
func _must_bounce() -> bool:
	return ball.thrown_by == self and not ball.bounced and ball.time_left < CLOCK_LOW


## Seconds until it's on the floor for the first time.
func _bounces_in(flight: PackedVector2Array) -> float:
	for i in flight.size():
		if flight[i].y >= floor_y - Ball.SIZE - 0.5:
			return i / 60.0 + 0.03
	return flight.size() / 60.0


## Follows the ball through the water in her head to the first spot where she can have it:
## walking there, or jumping up in front of it (`high`: as high as she can). Her hands are full
## for `busy` seconds.
## Returns where (x), in how many seconds (y), and in how many she has to jump for it (z).
func _first_catch(flight: PackedVector2Array, busy: float, high := true) -> Vector3:
	var claw_y := floor_y + CLAW.y
	var lands := 0.0  # she may still be in the air
	if not on_floor():
		lands = (-_speed.y + sqrt(_speed.y * _speed.y + 2.0 * GRAVITY * (floor_y - position.y))) / GRAVITY
	var starts := GET_GOING if on_floor() else GET_GOING_AIR
	var highest := HOP * HOP / (2.0 * GRAVITY) if high else 45.0
	for i in flight.size():
		var time := (i + 1) / 60.0
		if time < busy or absf(flight[i].x - position.x) - EASY_REACH > SPEED * maxf(0.0, time - starts):
			continue
		if time < lands:
			if absf(position.y + CLAW.y + _speed.y * time + 0.5 * GRAVITY * time * time - flight[i].y) < EASY_REACH:
				return Vector3(flight[i].x, time, INF)
			continue
		var up := claw_y - flight[i].y - EASY_REACH  # how far she has to come off the floor
		if up > highest:
			continue
		var rise := 0.0 if up <= 0.0 else (HOP - sqrt(HOP * HOP - 2.0 * GRAVITY * up)) / GRAVITY
		if rise <= time - lands:
			return Vector3(flight[i].x, time, time - rise if up > 0.0 else INF)
	return Vector3(flight[-1].x, flight.size() / 60.0, INF)  # nowhere: then to where it ends up


## Where you'll probably have it (x), and in how many seconds (y).
func _your_catch(flight: PackedVector2Array) -> Vector2:
	var you := _seen()
	var busy := 0.0 if ball.thrown_by is Player else Ball.SLIPS_AFTER_THROW - ball.since_throw
	for i in range(0, flight.size(), 2):
		var time := i / 60.0
		if time >= busy and maxf(0.0, flight[i].distance_to(you["at"] + Vector2(you["v"].x * minf(time, 0.3), 0.0)) - YOUR_ARMS) / YOUR_SPEED + (0.05 if ball.thrown_by is Player else YOUR_NERVES) < time:
			return Vector2(flight[i].x, time)
	return Vector2(flight[-1].x, INF)


# ---------------------------------------------------------------- she has it

func _take() -> void:
	ball.give_to(self)
	ready_up()
	_charge_t = 0.0
	_waited = 0.0
	_choose_t = 0.0
	_in_plan_t = 0.0
	_no_look = false
	_slams = randf() < float(skill["slams"])
	_shows = randf() < float(skill["shows"])
	_fancy = randf() < float(skill["shows"])
	_spot_x = _best_spot()


## On the side of the hoop where you aren't, unless that's a long way.
func _best_spot() -> float:
	var ring := her_basket.global_position.x
	var you: float = _seen()["at"].x
	var best := ring + SPOT
	var most := -INF
	for x: float in [ring - SPOT, ring + SPOT]:
		var good := minf(absf(x - you), 350.0) - absf(x - position.x) * 0.7
		if good > most and x > field.x + WALL and x < field.y - WALL:
			most = good
			best = x
	return best


## 0 to 1: the longer she has had the ball, the more she risks. Else you could just stand in front
## of the hoop, and she'd pass it to herself forever.
func _boldness() -> float:
	return clampf((_mine_t - DARES.x) / (DARES.y - DARES.x), 0.0, 1.0)


## How fast it can fly by now: she winds up like you (see Carrying).
func _strength() -> float:
	var clicks := mini(ThrowCharge.CLICKS, floori(_charge_t / ball.throw_charge_time() * ThrowCharge.CLICKS + 0.01))
	return (get_tree().get_first_node_in_group("player") as Player).throw_speed * ball.throw_speed_mult() * ThrowCharge.POWER[clicks]


func _can_throw(v: Vector2) -> bool:
	return (v - Vector2(0, -60)).length() <= _strength()


func _attack(delta: float) -> float:
	ball.is_open = ball.held_for > Ball.GRIP
	_charge_t += delta
	_in_plan_t += delta
	_choose_t -= delta
	if _choose_t <= 0.0 and plan in [Plan.CARRY, Plan.WAIT]:
		_choose_t = CHOOSE_AGAIN
		_choose()
		if ball.holder != self:
			return _catch_x
	var ring := her_basket.global_position
	_looks = signf(ring.x - position.x) * (-1.0 if _no_look else 1.0)
	_quick = SPEED
	match plan:
		Plan.CARRY:
			_looks = signf(_spot_x - position.x) if absf(_spot_x - position.x) > 20.0 else _looks
			return _spot_x
		Plan.WAIT:
			_waited += delta
		Plan.SHOOT:
			if _in_plan_t >= (0.22 if _no_look else 0.0):
				_shoot()
		Plan.JUMP_SHOT:
			if _in_plan_t >= JUMP_SHOT_AFTER or ball.time_left < 0.04:
				_shoot()
		Plan.SLAM:
			if on_floor() and _in_plan_t > 0.3:
				_go_with(Plan.CARRY)
			return ring.x - RAISED.x * _looks if _in_plan_t < SLAM_DOWN else ring.x - CLAW.x * _looks
		Plan.SHOW_OFF:
			if _strength() * 0.8 >= 400.0:
				_keeps = false
				_let_go(Vector2(0, -470.0), HANDS_PASS)
				_spin_t = 0.6
				did.emit("show_off")
	return position.x


func _go_with(what: Plan) -> void:
	plan = what
	_in_plan_t = 0.0


## What to do with it.
func _choose() -> void:
	var ring := her_basket.global_position
	var you := _seen()
	var away: float = you["at"].distance_to(ball.global_position)
	var gap := absf(ring.x - position.x)
	var alone := away > NOBODY_NEAR and absf(you["at"].x - ring.x) > NOBODY_NEAR
	var out_of_time := ball.time_left < LATE
	if not on_floor():  # caught it in the air
		var yours := your_basket.global_position
		if absf(ball.global_position.x - yours.x) < SLAM_FROM and ball.global_position.y < yours.y + Ball.SIZE:
			_spot_x = yours.x + 120.0 * (signf(ball.global_position.x - yours.x) if absf(_speed.x) < 60.0 else signf(_speed.x))
			if out_of_time or you["arm"]:
				_pass_on(you)
			return  # (away from there first, or she'd carry it down through your hoop herself)
		if gap < SLAM_FROM * 1.4 and ball.global_position.y < ring.y - Ball.SIZE and ball.time_left > 0.2:
			_go_with(Plan.SLAM)
			_in_plan_t = SLAM_DOWN - 0.12
			did.emit("slam")
			return
		_shot = _best_shot(ball.global_position, 0.0)
		if _shot["good"] > 0.6:
			_go_with(Plan.SHOOT)
		elif out_of_time:
			_pass_on(you)
		return
	if _shows and alone and _charge_t < 0.3:
		_shows = false
		_go_with(Plan.SHOW_OFF)
		return
	if _slams and away > TOO_CLOSE + 40.0 and ball.time_left > SLAM_TAKES:
		if gap < SLAM_FROM:
			_go_with(Plan.SLAM)
			_hop()
			did.emit("slam")
			return
		if gap < 260.0 and alone:
			_spot_x = ring.x + 20.0 * signf(position.x - ring.x)
	_shot = _best_shot(ball.global_position, 0.0)
	var ready: bool = you["down"] and away < READY  # to jump up in front of her
	var wants := lerpf(0.72, 0.3, clampf(_waited / float(skill["patience"]), 0.0, 1.0)) if randf() < float(skill["cunning"]) else 0.1
	wants = minf(wants, lerpf(0.2, 0.72, clampf((ball.time_left - LATE) / 0.4, 0.0, 1.0)))  # (better any throw than no time left)
	wants *= lerpf(1.0, 0.4, _boldness())
	var threat := away < TOO_CLOSE
	if _shot["good"] >= wants:
		if not you["down"] and away < READY:
			did.emit("past_you")
		elif _fancy and away > NOBODY_NEAR * 0.7:
			_fancy = false
			_no_look = randf() < 0.5 and (ball.time_left > 0.35 or absf(_speed.x) < 5.0)
			if not _no_look:
				_shot = _best_shot(ball.global_position, 0.0, true)
			did.emit("no_look" if _no_look else "sky")
		_go_with(Plan.SHOOT)
		return
	if not threat and not out_of_time and ball.time_left > JUMP_SHOT_AFTER + 0.05 and gap < 420.0 and (gap > far_line or ready) and _charge_t > 0.1:
		var higher := _best_shot(ball.global_position - Vector2(0, JUMP_SHOT_UP), JUMP_SHOT_AFTER)
		if higher["good"] >= wants + 0.05:
			_go_with(Plan.JUMP_SHOT)
			_hop()
			return
	if threat and not you["arm"] and _charge_t < WOUND_UP and not out_of_time:
		plan = Plan.CARRY
		if (_spot_x - position.x) * (you["at"].x - position.x) > 0.0 and absf(_spot_x - position.x) < 200.0:
			_spot_x = 2.0 * ring.x - _spot_x
	elif threat or out_of_time or not you["down"] and away < READY and absf(_spot_x - position.x) > NO_GAIN:
		_pass_on(you)
	elif absf(_spot_x - position.x) > 30.0:
		plan = Plan.CARRY
	elif _waited > float(skill["patience"]) * 1.5:
		_waited = 0.0
		_spot_x = 2.0 * ring.x - _spot_x if randf() < 0.6 else _best_spot()  # around the hoop, then
		_pass_on(you)
	elif plan != Plan.WAIT:
		_go_with(Plan.WAIT)


## The throw at the hoop from there that you're least likely to get to. `after`: it leaves her
## claw in so many seconds. `highest`: just the highest one.
## good: how likely it is to go in, compared to one from her favourite spot with nobody around, and
## more if it's worth three.
func _best_shot(from: Vector2, after: float, highest := false) -> Dictionary:
	var ring := her_basket.global_position
	var best := {"good": 0.0, "time": 1.0}
	var gap := absf(ring.x - from.x)
	if gap < UNDER_IT and from.y > ring.y - 20.0:
		return best
	var in_it := minf(1.0, tanh(17.0 / _spread(gap)) / tanh(17.0 / _spread(SPOT)))
	for time in TIMES:
		var way := Ball.launch(from, ring, time)
		var left := exp(-Ball._slowing() * time)
		if (way - Vector2(0, -60)).length() > (_strength() if after <= 0.0 else 612.0) or way.y * left + Ball._pull() / Ball._slowing() * (1.0 - left) < STEEP:
			continue
		var good := in_it * (1.0 - _risk(_flight(from, way, int(time * 60.0)), after) * (1.0 - 0.8 * _boldness())) * (1.25 if gap > far_line else 1.0)
		if good > best["good"] or (highest and good > 0.2):
			best = {"good": good, "time": time}
	return best


func _spread(gap: float) -> float:
	return float(skill["spread"]) * clampf(gap / 260.0, 0.45, 1.3)


## How likely it is that you get a ball that flies like this, from 0 to 1, as far as she can tell.
func _risk(flight: PackedVector2Array, after := 0.0) -> float:
	var you := _seen()
	var least := INF
	for i in range(int(Ball.SLIPS_AFTER_THROW * 60.0), flight.size(), 3):
		var time := i / 60.0 + after
		var at: Vector2 = you["at"] + Vector2(you["v"].x * minf(time, 0.3), 0.0)
		var need := maxf(0.0, flight[i].distance_to(at) - YOUR_ARMS) / YOUR_SPEED + YOUR_NERVES
		if not you["down"]:
			need += YOUR_LANDING
		least = minf(least, need - time)
	return clampf(0.5 - least * 2.5, 0.0, 1.0)


func _shoot() -> void:
	var ring := her_basket.global_position
	var from := ball.global_position
	var aim := ring + Vector2(randfn(0.0, _spread(absf(ring.x - from.x)) * (1.25 if _no_look else 1.0)), 0)
	var takes: float = _shot["time"]
	for time: float in [takes] + TIMES:  # (from up here another one may be needed)
		if _can_throw(Ball.launch(from, aim, time)):
			takes = time
			break
	var way := Ball.launch(from, aim, takes)
	_keeps = true
	_let_go(way, takes + 0.08)  # (it can go in first)


## Off it goes, never harder than you could throw it by now.
func _let_go(way: Vector2, busy: float) -> void:
	var lift := Vector2(0, -60)
	ball.throw((way - lift).limit_length(_strength()) + lift)
	_hands_t = busy
	_no_look = false
	plan = Plan.CARRY


## To herself, towards where she wants to be, so that she has it before you do: a dribble along
## the floor, past you, or so high that she catches it in a jump.
func _pass_on(you: Dictionary) -> void:
	var from := ball.global_position
	var side := signf(_spot_x - position.x) if absf(_spot_x - position.x) > 10.0 else _looks
	var ways: Array[Vector2] = []
	for far in PASS_LANDS:
		var x := clampf(position.x + side * far, field.x + 40.0, field.y - 40.0)
		for time in PASS_TIMES:
			ways.append(Ball.launch(from, Vector2(x, floor_y + CLAW.y), time))
	var hard := _strength()
	for steep in DRIBBLES:
		for way: float in [side, -side]:
			for share: float in [0.6, 1.0]:
				ways.append(Vector2(cos(steep) * way, sin(steep)) * hard * share + Vector2(0, -60))
	var best := Vector2(side * 120.0, -300.0)
	var most := -INF
	for way in ways:
		if not _can_throw(way):
			continue
		var flight := _flight(from, way, PASS_AHEAD)
		var bounce := _bounces_in(flight)
		if _own_goal(flight):
			continue
		var luck := randf() * lerpf(300.0, 30.0, float(skill["cunning"]))
		for high: bool in [false, true]:
			var hers := _first_catch(flight, maxf(HANDS_PASS, bounce if ball.time_left < CLOCK_LOW else 0.0), high)
			var good := absf(_spot_x - position.x) - absf(_spot_x - hers.x) - SAFE * _risk(flight.slice(0, int(hers.y * 60.0))) - 90.0 * hers.y + luck
			if high:
				good -= 60.0  # (in the air she can't do much with it)
			if hers.y > bounce:
				good += 250.0 * (1.0 - ball.time_left / Court.HOLD_TIME)  # (and all the time in the world again)
			if good > most:
				most = good
				best = way
				_keeps = high
	if not you["down"] and best.x * (you["at"].x - position.x) > 0.0 and absf(you["at"].x - position.x) < READY:
		did.emit("past_you")
	_pat_t = 0.18
	_let_go(best, HANDS_PASS)


func _own_goal(flight: PackedVector2Array) -> bool:
	var ring := your_basket.global_position
	for i in range(1, flight.size()):
		if flight[i - 1].y <= ring.y and flight[i].y > ring.y and absf(flight[i].x - ring.x) < SLAM_FROM * 0.75:
			return true
	return false


# ---------------------------------------------------------------- you have it

## To the ball, from the side of your hoop, and into its way if you hold it up high.
func _defend(delta: float) -> float:
	var at := ball.global_position
	if _notice_t > 0.0:
		return _catch_x
	var off := at - (global_position + Vector2(0, CLAW.y))
	if absf(off.x) > 4.0:
		_looks = signf(off.x)
	if off.length() < REACH and ball.held_for > Ball.GRIP and _hands_t <= 0.0:
		_snatch_t += delta
		if _snatch_t >= float(skill["snatch"]):
			_take()
			did.emit("took_it")
			return position.x
	else:
		_snatch_t = maxf(0.0, _snatch_t - delta)
	if on_floor() and off.y < -REACH * 0.8 and absf(off.x) < REACH and ball.held_for > float(skill["react"]):
		if off.y > -REACH * 2.0:
			_hop(-off.y - REACH * 0.6)
		elif randf() > float(skill["cunning"]):
			_hop()  # (falls for it: better to wait on the floor for the throw)
	var spot := at.x + 14.0 * signf(your_basket.global_position.x - at.x)
	_hurry(spot, 0.3)
	_catch_x = spot
	return spot


# ---------------------------------------------------------------- looks

func _process(delta: float) -> void:
	super(delta)
	_step_t += absf(_speed.x) * delta * 0.1  # her legs go as fast as she does
	_legs.position.y = -2.0 * absf(sin(_step_t)) if absf(_speed.x) > 20.0 else 0.0
	if doing == Doing.WAITING:
		_claw.rotation = 0.0
		_claw.modulate = Color.WHITE
		return
	_spin_t -= delta
	_pat_t -= delta
	_visual.scale.x = _looks if _spin_t <= 0.0 else cos(_spin_t * TAU / 0.3) * _looks
	var has_it := ball != null and ball.holder == self
	var turn := 0.0
	if _pat_t > 0.0:
		turn = 0.9  # pats it down
	elif not on_floor() or (has_it and _is_lifted()):
		turn = -1.2
	_claw.rotation = lerp_angle(_claw.rotation, turn, minf(1.0, 22.0 * delta))
	_claw.modulate = WARNING if (has_it and _is_lifted()) or _snatch_t > 0.0 else Color.WHITE
