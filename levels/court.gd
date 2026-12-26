class_name Court
extends Level
## Pebble ball against Pia: two floating hoops, one ball. Yours is the right one. Two points, or
## three from behind the line. Whoever gets to POINTS first wins. Nobody can walk or jump around
## with the ball for longer than HOLD_TIME: then it flies as far as you've wound up, or slips
## away. Standing still on the floor doesn't count, but then somebody comes and takes it.
## Throwing it up and catching it doesn't help: the clock only starts anew once the ball has been
## on the floor (so dribble), or when the other one gets it. With no time left you can't even
## have it back before that.
## After a basket the ball goes to whoever it was scored against.
## Before the first game Pia makes you throw a few, so you know what the ball's like (WARM_UP).
## The way out is closed and Pia won't talk until it's over.
## Playing costs nothing. Winning pays once. Every time you win, Pia plays better the next
## time (see Pia.SKILLS).

const POINTS := 11
const PRIZE := 33  # pearls, the first time you win
const HOLD_TIME := 0.65
const STILL := 15.0  # slower than this you're standing
const FAR := 320.0  # three points from this far away
const BREAK_TIME := 1.6  # after a basket
const KEPT_TIME := 2.5  # then the ball is only for one side, for this long
const DROP_HEIGHT := 230.0
const ARC_STEPS := 44  # you see this many frames of a throw in advance
const HANDS_OFF := 125.0  # reaching for her ball from this near, you hear about it
const HANDS_OFF_GAP := 2.0  # but not more often than this
const YOU := "You"
const MET := &"pia_met"
const WARMED_UP := &"pia_warmed_up"
const WINS := &"pia_wins"
const HER_WINS := &"pia_lost"

const PLACEHOLDER_LINES := {
	"hello": ["[Placeholder] You're a long way from the hoops. You throw, though. I can see it in your arms.",
		"Pebble ball. Your hoop is the one on the right, mine's on the left. It has to go in from above.",
		"But first you throw me three, on your own. This isn't one of Shelby's pebbles."],
	"warm_up": ["[Placeholder] Before we play: throw me three, on your own. Get a feel for the ball."],
	"rules": ["[Placeholder] That'll do. Now against me.",
		"Two points. Three if you throw from behind the line. First to %d wins." % POINTS,
		"When you move, it slips out of your arms after a moment, until it's been on the floor. So dribble: hold down, and hold the button.",
		"Stand still and you can take your time. But then I come and get it.",
		"And you can take it from me, if you're quick."],
	"again": ["[Placeholder] First to %d. You know how it goes." % POINTS],
	"won": ["[Placeholder] You got me once. Now I'll play properly."],
	"won_twice": ["[Placeholder] All right. No more holding back."],
}
const PLACEHOLDER_BARKS := {
	"go": ["Ball's in!", "Let's go!"],
	"you_score": ["Nice one.", "Lucky!", "Not again!", "Hm!"],
	"you_three": ["From THERE?!", "Three. Fine."],
	"dunk": ["Hey! That's my move!", "Right in my face."],
	"she_scores": ["Swish.", "Too easy!", "Did you see that?"],
	"won": ["Good game. Good GAME!", "You can throw, small one."],
	"lost": ["Good game! Again?", "You'll get there."],
	"my_ball": ["Hey! That's my ball now.", "Mine! You just scored.", "Hands off, it's my ball!", "My ball. Those are the rules."],
	"took_it": ["Mine!", "Thank you!", "You were holding it out for me."],
	"no_look": ["Didn't even look.", "Where's the hoop? Oh, there."],
	"sky": ["Wait for it...", "Up it goes!"],
	"show_off": ["La la la...", "Are you coming?", "Want it?"],
	"past_you": ["Bye!", "Too early!", "Nice jump."],
	"slam": ["SLAM!", "Boom!"],
	"close_enough": ["Close enough."],
}
## What she wants to see before the first game, one after another. After WARM_UP_TRIES throws
## any basket will do.
const WARM_UP: Array[Dictionary] = [
	{"say": "Hold the button to wind up, let go to throw. The dots show you where.", "from": "anywhere"},
	{"say": "Good! Now one from behind the hoop.", "from": "behind"},
	{"say": "And one from far away, behind the line.", "from": "far"},
]
const WARM_UP_AGAIN := {"behind": "In, but not from behind it. Again!", "far": "In, but that was too close. Behind the line!"}
const WARM_UP_TRIES := 6
const WARM_UP_SAY_AGAIN := 8.0  # seconds
const WARM_UP_NEARER := 150.0  # the ball comes in this much nearer to your hoop

var playing := false
var warming_up := false
var yours := 0
var hers := 0
var _ball: Ball
var _next_t := 0.0  # until the ball comes back in
var _for_whom: Node2D  # and who gets it
var _kept_t := 0.0
var _held_t := 0.0
var _clock_of: Node2D  # who had the ball last
var _hands_off_t := 0.0
var _step := 0  # of the warm-up
var _tries := 0
var _say_t := 0.0  # until she says it again
var _arc: PackedVector2Array = []

@onready var pia: Pia = $Pia
@onready var board: ScoreBoard = $ScoreBoard
@onready var your_basket: Basket = $YourBasket
@onready var her_basket: Basket = $HerBasket
@onready var _drawing: Node2D = $Arc


func _ready() -> void:
	super()
	player.camera.zoom = Vector2.ONE  # so you see all of the court
	pia.your_basket = your_basket
	pia.her_basket = her_basket
	pia.far_line = FAR
	pia.talked.connect(_talk)
	pia.did.connect(func(what: String) -> void: pia.bark_any(PLACEHOLDER_BARKS[what]))
	your_basket.scored.connect(_on_scored.bind(true))
	her_basket.scored.connect(_on_scored.bind(false))
	_drawing.draw.connect(_draw_arc)
	_show_score()


func _talk() -> void:
	var wins: int = Game.recall(WINS, 0)
	var what := "hello" if not Game.recall(MET, false) else "again"
	if wins > 0:
		what = "won" if wins == 1 else "won_twice"
	Game.remember(MET, true)
	if not Game.recall(WARMED_UP, false):
		if await Dialog.say(self, pia.npc_name, PLACEHOLDER_LINES["hello" if what == "hello" else "warm_up"], ["Throw a few", "Not now"]) == 0:
			warm_up()
		return
	if await Dialog.say(self, pia.npc_name, PLACEHOLDER_LINES[what], ["Play", "Not now"]) == 0:
		start()


# ---------------------------------------------------------------- the warm-up

func warm_up() -> void:
	warming_up = true
	pia.on = false
	yours = 0
	_step = 0
	_show_score()
	_new_ball()
	_ball.position.x += WARM_UP_NEARER
	_ball.thrown.connect(func(by: Node2D) -> void: _tries += int(by == player and warming_up))
	_next_step()


func _next_step() -> void:
	_tries = 0
	_say_step()


func _say_step() -> void:
	_say_t = WARM_UP_SAY_AGAIN
	pia.bark(WARM_UP[_step]["say"])


func _warm_up_scored(carried: bool) -> void:
	var from: String = WARM_UP[_step]["from"]
	var off := _ball.thrown_from.x - your_basket.position.x
	var good := from == "anywhere" or (not carried and (off > 0.0 if from == "behind" else absf(off) >= FAR))
	_give_ball(player)
	if not good and _tries < WARM_UP_TRIES:
		pia.bark(WARM_UP_AGAIN[from])
		return
	yours += 1
	_show_score()
	_step += 1
	if _step < WARM_UP.size():
		_next_step()
		return
	if not good:
		pia.bark_any(PLACEHOLDER_BARKS["close_enough"])
	_end_warm_up()


func _end_warm_up() -> void:
	Game.remember(WARMED_UP, true)
	await get_tree().create_timer(BREAK_TIME * 0.6, false).timeout
	warming_up = false
	_take_ball_away()
	pia.on = true
	if await Dialog.say(self, pia.npc_name, PLACEHOLDER_LINES["rules"], ["Play", "Not now"]) == 0:
		start()


# ---------------------------------------------------------------- the game

func start() -> void:
	playing = true
	yours = 0
	hers = 0
	_lock(true)
	_new_ball()
	pia.ball = _ball
	pia.play(Game.recall(WINS, 0))
	pia.bark_any(PLACEHOLDER_BARKS["go"])
	_show_score()


func _lock(locked: bool) -> void:
	($GateToHoops as Spot).on = not locked


func _new_ball() -> void:
	_ball = (load("res://world/ball.tscn") as PackedScene).instantiate() as Ball
	_ball.position = _middle() - Vector2(0, DROP_HEIGHT)
	add_child(_ball)
	_ball.picked_up.connect(_on_picked_up)
	_held_t = 0.0
	_clock_of = null
	_ball.spent_by = null
	_next_t = 0.0
	your_basket.ball = _ball
	her_basket.ball = _ball


func _on_picked_up(who: Node2D) -> void:
	_ball.spent_by = null
	if who != _clock_of or _ball.bounced:
		_held_t = 0.0
	_clock_of = who
	_ball.bounced = false
	_ball.time_left = HOLD_TIME - _held_t


func _take_ball_away() -> void:
	_ball.knock_loose(Vector2(0, -80))
	_ball.queue_free()
	_ball = null
	your_basket.ball = null
	her_basket.ball = null


## On the floor, halfway between the baskets.
func _middle() -> Vector2:
	return Vector2((your_basket.position.x + her_basket.position.x) * 0.5, pia.floor_y)


func _physics_process(delta: float) -> void:
	if _ball == null:
		return
	_watch_your_hands(delta)
	if warming_up and _step < WARM_UP.size():
		_say_t -= delta
		if _say_t <= 0.0:
			_say_step()
	if _next_t > 0.0:
		_next_t -= delta
		if _next_t <= 0.0:
			_bring_in()
	else:
		_watch_ball(delta)
	_look_ahead()


func _watch_ball(delta: float) -> void:
	if _ball.kept_for != null:
		_kept_t -= delta
		if _kept_t <= 0.0:
			_ball.kept_for = null
	if _ball.holder != null:
		if _is_moving(_ball.holder):
			_held_t += delta
		_ball.time_left = HOLD_TIME - _held_t
		if _held_t >= HOLD_TIME:
			_ball.spent_by = _ball.holder
			if _ball.holder == player and player.carrying.charging(_ball) != null:
				player.carrying.throw(_ball)
			else:
				_ball.slip_away(float(player.facing) if _ball.holder == player else pia._looks)


## Only standing still on the floor stops the clock, the same for both of you.
func _is_moving(who: Node2D) -> bool:
	if who == player:
		return not player.is_on_floor() or absf(player.velocity.x) > STILL
	return not pia.on_floor() or absf(pia.going()) > STILL


## You've just scored, so it's her ball. If you reach for it anyway, she tells you.
func _watch_your_hands(delta: float) -> void:
	_hands_off_t -= delta
	if _hands_off_t > 0.0 or not playing or _for_whom != pia or not (_ball.dead or _ball.kept_for == pia):
		return
	if player.global_position.distance_to(_ball.global_position) < HANDS_OFF and player._arms.any(func(a: Arm) -> bool: return a.state == Arm.State.EXTEND):
		_hands_off_t = HANDS_OFF_GAP
		pia.bark_any(PLACEHOLDER_BARKS["my_ball"])


## `for_you`: in your basket, whoever threw it.
func _on_scored(carried: bool, for_you: bool) -> void:
	if _ball == null or _next_t > 0.0:
		return
	if warming_up:
		if for_you and _step < WARM_UP.size():
			_warm_up_scored(carried)
		return
	var ring := your_basket if for_you else her_basket
	var points := 3 if not carried and absf(_ball.thrown_from.x - ring.position.x) >= FAR else 2
	if for_you:
		yours += points
	else:
		hers += points
	_show_score()
	if maxi(yours, hers) >= POINTS:
		_finish(for_you)
		return
	pia.bark_any(PLACEHOLDER_BARKS["she_scores" if not for_you else "dunk" if carried else "you_three" if points == 3 else "you_score"])
	_give_ball(pia if for_you else player as Node2D)


## A short break, then it comes in on their side.
func _give_ball(to: Node2D) -> void:
	_for_whom = to
	_next_t = BREAK_TIME
	if _ball.holder != null:
		_ball.knock_loose(Vector2(0, 60))
	_ball.dead = true
	pia.fumble()


func _bring_in() -> void:
	_ball.knock_loose(Vector2.ZERO)
	_ball.teleport(_middle() + Vector2(WARM_UP_NEARER if warming_up else 110.0 if _for_whom == pia else -110.0, -DROP_HEIGHT))
	_ball.dead = false
	_ball.kept_for = _for_whom
	_kept_t = KEPT_TIME
	_held_t = 0.0
	_clock_of = null
	_ball.spent_by = null
	pia.ready_up()
	Puff.bubbles(self, _ball.position, 8, Vector2(8, 8))


func _finish(won: bool) -> void:
	playing = false
	pia.stop()
	_lock(false)
	_take_ball_away()
	pia.ball = null
	var note := "%d : %d" % [yours, hers]
	if won:
		var wins: int = Game.recall(WINS, 0)
		Game.remember(WINS, wins + 1)
		if wins == 0:
			note += "\nYou beat Pia! +%d pearls" % PRIZE
			PearlShower.pay(player, pia.global_position + Vector2(0, -30), PRIZE)
		else:
			note += "\nYou beat Pia again"
	else:
		Game.remember(HER_WINS, Game.recall(HER_WINS, 0) + 1)
	pia.bark_any(PLACEHOLDER_BARKS["won" if won else "lost"])
	Game.said.emit(note)
	_look_ahead()


# ---------------------------------------------------------------- what you see

func _show_score() -> void:
	board.show_scores({YOU: yours, pia.npc_name: hers}, YOU, false)


## Where the ball would go if you threw it now: the first part of it.
func _look_ahead() -> void:
	_arc.clear()
	if _ball != null and _ball.holder == player:
		var launch := player.carrying.throw_velocity(_ball)
		_arc = Ball.path(_ball.global_position, launch, ARC_STEPS)
	_drawing.queue_redraw()


func _draw_arc() -> void:
	if _ball != null and _ball.holder != null:  # how much longer whoever has it can move with it
		var color := Color(1.0, 0.45, 0.35, 0.9) if _is_moving(_ball.holder) else Color(1.0, 0.95, 0.85, 0.5)
		_drawing.draw_arc(_ball.global_position, Ball.SIZE + 4.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(1.0 - _held_t / HOLD_TIME, 0.0, 1.0), 20, color, 2.0)
	for i in range(3, _arc.size(), 4):
		_drawing.draw_circle(_arc[i], 2.5, Color(1.0, 0.95, 0.8, 0.75 * (1.0 - float(i) / _arc.size())))
