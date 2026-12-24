class_name Pia
extends Npc
## Pia, the hermit crab with a basketball shirt for a shell. Off the court she's somebody to
## talk to. On it (see Court) she plays against you:
##   - The ball is loose: she runs to where it comes down, and hops for it if she's good.
##   - She has it: she walks to a spot she likes and lifts it to throw. Only then you can take
##     it from her (see Ball).
##   - You have it: she gets between you and your basket. Close enough, she raises her claw,
##     and a moment later she knocks the ball out of your arms, if it's still there.
## How good she is goes up with every game you win (see SKILLS).

enum Doing { WAITING, PLAYING }

const FLOOR_ROOM := 40.0  # stays this far from the walls
const GRAVITY := 620.0
const HOP := 330.0
const REACH := 36.0  # she picks it up this close to her claw
const HOP_REACH := Vector2(50, 130)  # hops for a ball this far to the side or up
const SNAP_REACH := 74.0  # tries to knock it out of your arms from this close...
const SNAP_HITS := 60.0  # ...and gets it if it's still this close when the claw comes down
const SNAP_WINDUP := 0.42
const SNAP_TIME := 0.18
const HANDS_FULL := 0.7  # after a throw or a lost ball she can't pick it up for a moment
const TIRED_OF_WALKING := 4.0  # throws from wherever she is after that
const EASE := 7.0  # how quickly she gets going, in the water
const CLAW := Vector2(30, -26)
const RAISED := Vector2(6, -66)
const WARNING := Color(1.6, 1.25, 0.9)

## One for each game you've won so far, and the last one from then on.
##   speed    you run at 190
##   windup   seconds she holds the ball up before she throws
##   spread   how far off her throws are, in px (the ring lets about 25 through)
##   snap     seconds between two tries to get the ball
##   far      how often she goes for three points
##   hops     does she jump for balls that fly over her
const SKILLS: Array[Dictionary] = [
	{"speed": 120.0, "windup": 0.95, "spread": 42.0, "snap": 2.4, "far": 0.1, "hops": false},
	{"speed": 145.0, "windup": 0.8, "spread": 32.0, "snap": 1.8, "far": 0.25, "hops": true},
	{"speed": 168.0, "windup": 0.65, "spread": 24.0, "snap": 1.3, "far": 0.4, "hops": true},
]

var doing := Doing.WAITING
var skill := SKILLS[0]
var ball: Ball
var her_basket: Basket  ## where she throws
var your_basket: Basket  ## what she guards
var field := Vector2(100, 1180)  ## from where to where the court goes
var far_line := 360.0  ## three points from this far away
var floor_y := 0.0
var _speed := Vector2.ZERO
var _looks := -1.0
var _spot := 0.0  # where she wants to throw from
var _walk_t := 0.0
var _lift_t := 0.0  # holding the ball up
var _hands_t := 0.0
var _snap_cd := 0.0
var _snap_t := 0.0  # claw raised, coming down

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
	ready_up()


func stop() -> void:
	doing = Doing.WAITING
	on = true
	ready_up()


## Forgets what she was up to (after a basket, say).
func ready_up() -> void:
	_lift_t = 0.0
	_snap_t = 0.0
	_snap_cd = 0.8
	_walk_t = 0.0
	_pick_spot()


## Whoever has just lost the ball can't have it back at once.
func fumble() -> void:
	_hands_t = HANDS_FULL


func _physics_process(delta: float) -> void:
	super(delta)
	_hands_t -= delta
	_snap_cd -= delta
	var to_x := position.x
	if doing == Doing.PLAYING:
		if ball.holder == self:
			to_x = _attack(delta)
		elif ball.holder != null:
			to_x = _defend(delta)
		else:
			_snap_t = 0.0
			to_x = _chase()
	else:
		to_x = clampf(position.x, field.x + 160.0, field.y - 160.0)  # back to where you can talk
	_move(to_x, delta)
	if ball != null and ball.holder == self:
		ball.hold_point = global_position + Vector2(_looks, 1) * (RAISED if _lift_t > 0.0 else CLAW + Vector2(0, 5.0 * absf(sin(_t * 9.0))))


func _move(to_x: float, delta: float) -> void:
	var way := clampf(to_x, field.x + FLOOR_ROOM, field.y - FLOOR_ROOM) - position.x
	var want := clampf(way * 8.0, -1.0 * float(skill["speed"]), skill["speed"])
	_speed.x = Water.ease_to(_speed.x, want, EASE, delta)
	_speed.y += GRAVITY * delta
	position += _speed * delta
	if position.y >= floor_y:
		position.y = floor_y
		_speed.y = 0.0


func _on_floor() -> bool:
	return position.y >= floor_y


# ---------------------------------------------------------------- the ball is loose

func _chase() -> float:
	if ball.kept_for is Player:
		return your_basket.global_position.x - 260.0 * signf(your_basket.global_position.x - field.x)
	var at := ball.global_position
	_looks = signf(at.x - position.x) if absf(at.x - position.x) > 4.0 else _looks
	var off := at - (global_position + Vector2(0, CLAW.y))
	if _hands_t <= 0.0 and off.length() < REACH and ball.is_free_for(self):
		ball.give_to(self)
		ready_up()
	elif skill["hops"] and _on_floor() and _hands_t <= 0.0 and absf(off.x) < HOP_REACH.x and off.y < -REACH and off.y > -HOP_REACH.y and ball.since_throw > 0.2:
		_speed.y = -HOP
	# Where it's going to be, not where it is
	return at.x + clampf(ball.linear_velocity.x * 0.45, -160.0, 160.0)


# ---------------------------------------------------------------- she has it

func _attack(delta: float) -> float:
	var ring := her_basket.global_position
	_walk_t += delta
	if _lift_t > 0.0:
		_lift_t -= delta
		_looks = signf(ring.x - position.x)
		if _lift_t <= 0.0:
			_throw(ring)
		return position.x
	_looks = signf(_spot - position.x) if absf(_spot - position.x) > 20.0 else signf(ring.x - position.x)
	if absf(_spot - position.x) < 12.0 or _walk_t > TIRED_OF_WALKING:
		_lift_t = skill["windup"]
		ball.is_open = true
	return _spot


func _throw(ring: Vector2) -> void:
	var aim := ring + Vector2(randfn(0.0, skill["spread"]), 0)
	ball.throw(Ball.lob(ball.global_position, aim))
	_hands_t = HANDS_FULL
	_pick_spot()


## Somewhere she can throw from: near enough for two points, or behind the line.
func _pick_spot() -> void:
	if her_basket == null:
		return
	var away := randf_range(far_line + 20.0, far_line + 90.0) if randf() < skill["far"] else randf_range(130.0, far_line - 40.0)
	_spot = her_basket.global_position.x + away * signf((field.x + field.y) * 0.5 - her_basket.global_position.x)


# ---------------------------------------------------------------- you have it

func _defend(delta: float) -> float:
	var you := ball.holder.global_position
	_looks = signf(ball.global_position.x - position.x)
	if _snap_t > 0.0:
		_snap_t -= delta
		if _snap_t <= SNAP_TIME and _snap_t + delta > SNAP_TIME and _from_claw() < SNAP_HITS:
			ball.knock_loose(Vector2(-_looks * 260.0, -300.0))
			Puff.pop(get_parent(), ball.global_position, WARNING, 10)
		return position.x
	if _snap_cd <= 0.0 and _from_claw() < SNAP_REACH:
		_snap_t = SNAP_WINDUP + SNAP_TIME
		_snap_cd = float(skill["snap"]) + _snap_t
	return you.x + 58.0 * signf(your_basket.global_position.x - you.x)


func _from_claw() -> float:
	return ball.global_position.distance_to(global_position + Vector2(CLAW.x * _looks, CLAW.y - 14.0))


# ---------------------------------------------------------------- looks

func _process(delta: float) -> void:
	super(delta)
	_legs.position.y = -2.0 * absf(sin(_t * 14.0)) if absf(_speed.x) > 20.0 else 0.0
	if doing == Doing.WAITING:
		_claw.rotation = 0.0
		_claw.modulate = Color.WHITE
		return
	_visual.scale.x = _looks
	var lifted := _lift_t > 0.0 or _snap_t > SNAP_TIME
	_claw.rotation = lerp_angle(_claw.rotation, -1.2 if lifted else 0.5 if _snap_t > 0.0 else 0.0, minf(1.0, 22.0 * delta))
	_claw.modulate = WARNING if _snap_t > SNAP_TIME else Color.WHITE
