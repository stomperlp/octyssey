class_name Court
extends Level
## Pebble ball against Pia: two baskets, one ball. Yours is the right one. Two points, or
## three from behind the line on your half. Whoever gets to POINTS first wins. You can't keep
## the ball for longer than HOLD_TIME. After a basket it goes to whoever it was scored against.
## The way out is closed and Pia won't talk until it's over.
## Playing costs nothing. Winning pays once. Every time you win, Pia plays better the next
## time (see Pia.SKILLS).

const POINTS := 11
const PRIZE := 33  # pearls, the first time you win
const HOLD_TIME := 8.0
const HURRY_AT := 3.0  # seconds left: from here on they're counted down
const FAR := 360.0  # three points from this far away
const BREAK_TIME := 1.6  # after a basket
const KEPT_TIME := 2.5  # then the ball is only for one side, for this long
const DROP_HEIGHT := 230.0
const ARC_STEPS := 44  # you see this many frames of a throw in advance
const OUT_OF_REACH := 60.0  # a ball lying still this far up gets a push
const YOU := "You"
const MET := &"pia_met"
const WINS := &"pia_wins"
const HER_WINS := &"pia_lost"

const PLACEHOLDER_LINES := {
	"hello": ["[Placeholder] You're a long way from the hoops. You throw, though. I can see it in your arms.",
		"Pebble ball. Your basket is the one on the right, mine's on the left. It has to go in from above.",
		"Two points. Three if you throw from behind the line. First to %d wins." % POINTS,
		"I hold on tight. If you want the ball, get it when I lift it."],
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
	"too_long": ["Too long! My ball."],
	"won": ["Good game. Good GAME!", "You can throw, small one."],
	"lost": ["Good game! Again?", "You'll get there."],
}

var playing := false
var yours := 0
var hers := 0
var _ball: Ball
var _next_t := 0.0  # until the ball comes back in
var _for_whom: Node2D  # and who gets it
var _kept_t := 0.0
var _held_t := 0.0
var _still_t := 0.0
var _counter := Label.new()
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
	your_basket.scored.connect(_on_scored.bind(true))
	her_basket.scored.connect(_on_scored.bind(false))
	_drawing.draw.connect(_draw_arc)
	_add_counter()
	_show_score()


func _talk() -> void:
	var wins: int = Game.recall(WINS, 0)
	var what := "hello" if not Game.recall(MET, false) else "again"
	if wins > 0:
		what = "won" if wins == 1 else "won_twice"
	Game.remember(MET, true)
	if await Dialog.say(self, pia.npc_name, PLACEHOLDER_LINES[what], ["Play", "Not now"]) == 0:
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
	_ball.picked_up.connect(func(_who: Node2D) -> void: _held_t = 0.0)
	your_basket.ball = _ball
	her_basket.ball = _ball


## On the floor, halfway between the baskets.
func _middle() -> Vector2:
	return Vector2((your_basket.position.x + her_basket.position.x) * 0.5, pia.floor_y)


func _physics_process(delta: float) -> void:
	if not playing:
		return
	if _next_t > 0.0:
		_next_t -= delta
		if _next_t <= 0.0:
			_bring_in()
	else:
		_watch_ball(delta)
	_look_ahead()
	_update_counter()


func _watch_ball(delta: float) -> void:
	if _ball.kept_for != null:
		_kept_t -= delta
		if _kept_t <= 0.0:
			_ball.kept_for = null
	if _ball.holder == player:
		_held_t += delta
		if _held_t > HOLD_TIME:
			pia.bark_any(PLACEHOLDER_BARKS["too_long"])
			_give_ball(pia)
	elif _ball.holder == null and _ball.linear_velocity.length() < 12.0 and _ball.position.y < _middle().y - OUT_OF_REACH:
		_still_t += delta  # it came to rest on top of something
		if _still_t > 1.0:
			_ball.knock_loose(Vector2(signf(_middle().x - _ball.position.x) * 200.0, -120.0))
	else:
		_still_t = 0.0


## `for_you`: in your basket, whoever threw it.
func _on_scored(carried: bool, for_you: bool) -> void:
	if not playing or _next_t > 0.0:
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
	pia.fumble()


func _bring_in() -> void:
	_ball.knock_loose(Vector2.ZERO)
	_ball.teleport(_middle() + Vector2(110.0 if _for_whom == pia else -110.0, -DROP_HEIGHT))
	_ball.kept_for = _for_whom
	_kept_t = KEPT_TIME
	_held_t = 0.0
	pia.ready_up()
	Puff.bubbles(self, _ball.position, 8, Vector2(8, 8))


func _finish(won: bool) -> void:
	playing = false
	pia.stop()
	_lock(false)
	_ball.knock_loose(Vector2(0, -80))
	_ball.queue_free()
	_ball = null
	your_basket.ball = null
	her_basket.ball = null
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
	_update_counter()


# ---------------------------------------------------------------- what you see

func _show_score() -> void:
	board.show_scores({YOU: yours, pia.npc_name: hers}, YOU, false)


func _add_counter() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	GuiScale.add(layer, Vector2(640, 0))
	_counter.position = Vector2(440, 22)
	_counter.size = Vector2(400, 60)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.add_theme_font_size_override("font_size", 20)
	_counter.add_theme_constant_override("outline_size", 5)
	_counter.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(_counter)
	_update_counter()


func _update_counter() -> void:
	var left := HOLD_TIME - _held_t
	_counter.visible = playing and _next_t <= 0.0 and _ball.holder == player and left < HURRY_AT
	_counter.text = "Throw! %d" % ceili(left)


## Where the ball would go if you threw it now: the first part of it.
func _look_ahead() -> void:
	_arc.clear()
	if playing and _ball.holder == player:
		var launch := player.carrying.throw_velocity(_ball)
		_arc = Ball.path(_ball.global_position, launch, ARC_STEPS)
	_drawing.queue_redraw()


func _draw_arc() -> void:
	for i in range(3, _arc.size(), 4):
		_drawing.draw_circle(_arc[i], 2.5, Color(1.0, 0.95, 0.8, 0.75 * (1.0 - float(i) / _arc.size())))
