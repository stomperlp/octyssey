extends Node
## Tuning aid for pebble ball: simulated players play whole games against Pia, pressing real
## inputs. Use it after changing Pia.SKILLS or how the ball flies. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/court_sim.tscn -- BOT WINS [GAMES] [SEED]
## BOT:
##   new      throws a bit too early or late, slow to react
##   average
##   good     throws when it's right, takes the ball as soon as Pia lifts it
## WINS: how often you've beaten her before, 0 to 2 (she's better every time).

const BOTS := {
	"new": {"react": 0.5, "off": 46.0, "steal": 0.3},
	"average": {"react": 0.32, "off": 30.0, "steal": 0.6},
	"good": {"react": 0.2, "off": 16.0, "steal": 0.9},
}
const KEYS: Array[String] = ["move_left", "move_right", "move_up", "move_down", "jump", "arm_3"]
const TIME_LIMIT := 240.0

var court: Court
var bot: Dictionary
var _lift_seen := 0.0
var _will_steal := false
var _aim_off := 0.0
var _press_wait := 0
var _aiming := 0
var _jump_shot := false


func _ready() -> void:
	SaveFile.pattern = "user://save_sim_%d.cfg"
	var args := OS.get_cmdline_user_args()
	bot = BOTS[args[0]]
	var wins := int(args[1])
	var games := int(args[2]) if args.size() > 2 else 6
	seed(int(args[3]) if args.size() > 3 else 1)
	get_tree().current_scene = null
	var won := 0
	var time := 0.0
	var points := Vector2i.ZERO
	var unfinished := 0
	for i in games:
		court = (load("res://levels/court.tscn") as PackedScene).instantiate() as Court
		get_tree().root.add_child.call_deferred(court)
		await court.ready
		Game.remember(Court.WINS, wins)
		await get_tree().physics_frame
		court.start()
		var t := 0.0
		while court.playing and t < TIME_LIMIT:
			await get_tree().physics_frame
			t += 1.0 / 60.0
			_play(1.0 / 60.0)
		for key in KEYS:
			Input.action_release(key)
		won += int(court.yours >= Court.POINTS)
		unfinished += int(court.playing)
		points += Vector2i(court.yours, court.hers)
		time += t
		court.free()
		await get_tree().physics_frame
	print("%s, %d wins before: won %d of %d, points %.1f : %.1f, %.0f s a game%s" % [args[0], wins, won, games, float(points.x) / games, float(points.y) / games, time / games,
		", %d NOT FINISHED" % unfinished if unfinished > 0 else ""])
	get_tree().quit()


func _hold(key: String, down: bool) -> void:
	if down != Input.is_action_pressed(key):
		if down:
			Input.action_press(key)
		else:
			Input.action_release(key)


func _go(to_x: float, close := 14.0) -> void:
	var way := to_x - court.player.position.x
	_hold("move_right", way > close)
	_hold("move_left", way < -close)


func _press_arm() -> void:
	if _press_wait <= 0:
		_press_wait = 14
		Input.action_press("arm_3")


func _play(delta: float) -> void:
	var ball := court._ball
	if ball == null:
		return
	var me := court.player
	_press_wait -= 1
	if _press_wait < 11:
		_hold("arm_3", false)
	_hold("move_down", false)
	if ball.holder == me:
		_throw_it(ball, me)
		return
	_aiming = 0
	_hold("move_up", false)
	_hold("jump", false)
	if ball.holder == court.pia:
		if ball.is_open:
			if _lift_seen == 0.0:
				_will_steal = randf() < bot["steal"]
			_lift_seen += delta
		else:
			_lift_seen = 0.0
		# Between her and her basket, near enough
		_go(court.pia.position.x - 46.0)
		if _will_steal and _lift_seen > bot["react"]:
			_point_at(ball, me)
			_press_arm()
	else:
		_lift_seen = 0.0
		_go(ball.position.x + ball.linear_velocity.x * 0.3)
		if not ball.is_held() and ball.position.distance_to(me.position) < 95.0:
			_point_at(ball, me)
			_press_arm()


func _point_at(ball: Ball, me: Player) -> void:
	var to := ball.position - me.position
	_hold("move_up", to.y < -absf(to.x) * 0.5)
	if absf(to.x) > absf(to.y) * 0.5:
		_hold("move_right", to.x > 0.0)
		_hold("move_left", to.x < 0.0)


## Walk to about where it goes in from, then jump and throw when the dots look right.
func _throw_it(ball: Ball, me: Player) -> void:
	var ring := court.your_basket.position
	if _aiming == 0:
		_aim_off = randfn(0.0, bot["off"])
		_jump_shot = randf() < 0.4
	var from := ring.x - (400.0 if _jump_shot else 335.0)
	if _aiming == 0 and absf(me.position.x - from) > 24.0:
		_go(from, 20.0)
		return
	if me.position.x > ring.x - 250.0:
		_aiming = 0
		_go(from, 20.0)
		return
	_aiming += 1
	_hold("move_left", false)
	_hold("move_right", true)
	_hold("move_up", true)
	_hold("jump", _jump_shot or _aiming > 25)
	if _aiming < 8:
		return
	var flight := Ball.path(ball.global_position, me.carrying.throw_velocity(ball), 160)
	for i in range(1, flight.size()):
		if flight[i - 1].y < ring.y and flight[i].y >= ring.y:
			if absf(flight[i].x - ring.x - _aim_off) < 12.0:
				_press_arm()
			break
	if _aiming > 80:
		_press_arm()
