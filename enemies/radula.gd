class_name Radula
extends AnimatableBody2D
## Clara-Marie's sister, at the mouth of the cave. A bigger octopus with all eight arms. She
## holds on to whatever is around with them (see OctoArm), and gets around the edge of the
## room like that: along the floor, up the walls, across the ceiling, or in one leap to the
## other side. What she's up to is her Mood; the room decides that (see CaveMouth):
##   WAITING  stands in the way
##   TEST     the fight to show her you're strong enough
##            GRAB   throws two arms at you. Caught, you're hurt and stuck until you slash
##                   yourself loose. Too slow, and she slams you against a wall
##            SLAP   up close: sweeps a wide area on one side of her with four arms
##            TOSS   a rock thrown at her while she isn't attacking, she catches and throws back
##            She's careful: keeps her distance and takes her time. Below half health she's
##            the opposite: comes after you, and slaps twice.
##   CALM     walks around the same way, but does nothing and doesn't hurt. Hit her
##            (`provoked`) and it's on again:
##   FURY     you only get this one once, so she eases into it: first the grab and the slap
##            you know, then each new attack once, slower than later (SHOW). After that
##            it's all of them in any order:
##            WHIRL  rolls along the floor and up the walls. Jump over her
##            WEB    hangs in the middle of the room and shoots all eight arms out
##            INK    spits a fan of ink, twice
##            POUND  comes down on you from the ceiling, and it shakes the floor
##   BEATEN   lies there. The next hit kills her
## After every attack she needs a moment (RECOVER): that's your opening, touching her does
## nothing then. The numbers for all of this are in the Inspector.

signal health_changed(current: int, maximum: int)
signal enraged
signal beaten  ## no health left in TEST or FURY
signal provoked  ## hit while she's CALM
signal killed

enum Mood { WAITING, TEST, CALM, FURY, BEATEN, AWAY }
enum State { ROAM, LEAP, WINDUP, STRIKE, HOLDING, RECOVER, ROAR }
enum Attack { NONE, GRAB, SLAP, TOSS, WHIRL, WEB, INK, POUND }

## What became of her (Game.fate). STAYED: you agreed to stay inside. LET_GO: you won, and
## she let you out. THROWN_OUT: you hit her after that, and lost. HURT: and won, she lies
## there. GRUDGE: and you left her like that; for later, she's against you now.
## (These numbers are in people's saves: only add to the end.)
enum Fate { UNMET, STAYED, LET_GO, THROWN_OUT, HURT, GRUDGE, DEAD }

const RADULA := &"radula"
const NAME := "Radula"
const INSET := 46.0  # her middle stays this far from the walls
const HALF := Vector2(19, 26)  # for touching her
const SKIN := Color(0.72, 0.2, 0.3)
const ARM_COLOR := Color(0.6, 0.15, 0.27)
const GLINT := Color(1.0, 0.85, 0.6)
const ANGRY_TINT := Color(1.35, 0.75, 0.7)
const HIT_GAP := 0.12
const GRACE := 1.6  # after a fight: hits that were already on their way don't count
const HEAD_START := 1.2  # touching her doesn't hurt yet when a fight begins
const GRABBERS: Array[int] = [0, 7]
const SLAPPERS: Array[int] = [1, 2, 5, 6]
const CATCHER := 4
const CATCH_RANGE := 105.0
const PERSONAL_SPACE := 88.0
const WEB_ARMS := 8
const SHOW: Array[Attack] = [Attack.GRAB, Attack.SLAP, Attack.WHIRL, Attack.POUND, Attack.WEB, Attack.INK]

@export var test_health := 100
@export var fury_health := 170
@export_range(0.0, 1.0, 0.05) var enrage_at := 0.5

@export_group("Moving")
@export var walk_speed := 235.0  ## you run 190
@export var fierce_speed := 285.0
@export var calm_speed := 110.0
@export var leap_speed := 520.0
@export var careful_distance := 200.0  ## likes to stay this far away from you
@export var fierce_distance := 120.0
@export var too_close := 105.0  ## careful: gets away from you
@export var flee_every := 2.6

@export_group("The test")
@export var rest_careful := Vector2(0.6, 1.0)  ## between two attacks: shortest and longest
@export var rest_fierce := Vector2(0.3, 0.55)
@export var fierce_tempo := 1.2  ## how much faster her attacks are below half health
@export var hits_per_opening := 4  ## then she gets away
@export var grab_range := 330.0
@export var grab_windup := 0.95
@export var grab_lock := 0.22  ## doesn't follow you any more this long before
@export var grab_speed := 800.0
@export var grab_gap := 0.32  ## until the second arm
@export var grab_lag := 0.24  ## the second one goes where you were this long ago...
@export var fierce_lag := 0.13  ## ...below half health
@export var hold_time := 1.0  ## to slash yourself loose
@export var cut_damage := 4
@export var slap_range := 125.0
@export var slap_reach := 135.0
@export var slap_windup := 1.2
@export var slap_time := 0.26
@export var toss_windup := 0.85
@export var toss_speed := 680.0
@export var recover_careful := 1.15
@export var recover_fierce := 0.75

@export_group("Fury")
@export var fury_rest := Vector2(0.15, 0.4)
@export var show_tempo := 0.8  ## while she shows each attack once
@export var show_recover := 1.25  ## and how much longer her breaks are then
@export var fury_tempo := 1.0
@export var frantic_tempo := 1.1  ## below half health
@export var fury_recover := 1.1
@export var whirl_windup := 0.55
@export var whirl_speed := 560.0
@export var whirl_distance := 1700.0
@export var web_windup := 0.8
@export var web_time := 0.3
@export var ink_windup := 0.5
@export var ink_speed := 330.0
@export var ink_spread := 0.42  ## between two blobs (radians): you have to fit through
@export var pound_hang := 0.45
@export var pound_speed := 1200.0
@export var wave_speed := 340.0

var mood := Mood.AWAY
var state := State.ROAM
var attack := Attack.NONE
var health := 100
var most := 100
var angry := false  ## below half health
var area := Rect2()  ## the room she moves around in: right up to its walls
var player: Player

var velocity := Vector2.ZERO  # worked out, for the arms
var _at := 0.0  # where she is on the way around the room, see _on_track
var _goal := 0.0
var _pace := 0.0
var _linger := 0.0
var _normal := Vector2.UP
var _up := Vector2.UP
var _t := 0.0  # time in this state
var _time := 0.0
var _rest_t := 0.0
var _flee_t := 0.0
var _hit_t := 0.0
var _flash_t := 0.0
var _grace_t := 0.0
var _tired_t := 0.0  # just got up: touching her doesn't hurt yet
var _opening_hits := 0
var _last := Attack.NONE
var _side := 1.0
var _aim := Vector2.RIGHT
var _to_show: Array[Attack] = []
var _showing := false  # this attack is one of those
var _again := 0  # follow-ups still to come
var _leap_from := Vector2.ZERO
var _leap_over := Vector2.ZERO
var _leap_to := Vector2.ZERO
var _leap_time := 0.0
var _after_leap := Attack.NONE
var _holding_arm := -1
var _throws: Array[Dictionary] = []  # GRAB: arm, dir, length, back
var _trail := PackedVector2Array()  # where you've been lately
var _rock: Pebble
var _rock_t := 0.0
var _tossed: Pebble
var _whirl_way := 1.0
var _whirl_left := 0.0
var _web_turn := 0.0
var _spin := 0.0
var _recover_share := 1.0  # of the usual time
var _arms: Array[OctoArm] = []
var _ray := PhysicsRayQueryParameters2D.new()

@onready var _visual: Node2D = $Visual
@onready var _signs: Node2D = $Signs  # what's coming: drawn on top


func _ready() -> void:
	collision_layer = Player.LAYER_ENEMIES
	collision_mask = 0
	sync_to_physics = false
	_ray.collision_mask = Player.LAYER_WORLD | Player.LAYER_ONEWAY
	for i in 8:
		var arm := OctoArm.new((i - 3.5) / 3.5, ARM_COLOR.lightened(0.09 * (i % 3)), 13.0)
		_arms.append(arm)
		add_child(arm.line)
		move_child(arm.line, 0)
	_signs.draw.connect(_draw_signs)


## `room`: from wall to wall and from the ceiling to the floor.
func set_up(room: Rect2, who: Player) -> void:
	area = room
	player = who


# ---------------------------------------------------------------- moods

## Stands on the floor at this x.
func wait_at(x: float) -> void:
	_set_mood(Mood.WAITING)
	_stand(x)


func test() -> void:
	_fight(Mood.TEST, test_health)
	_rest_t = 1.0
	_get_away()  # you may be standing right next to her
	_tired_t = HEAD_START


func fury() -> void:
	_fight(Mood.FURY, fury_health)
	_tired_t = HEAD_START
	_to_show = SHOW.duplicate()
	_showing = true
	_enter(State.ROAR)


func calm() -> void:
	_set_mood(Mood.CALM)
	_land()
	_enter(State.ROAM)


## A break: stands on the floor and does nothing.
func catch_breath() -> void:
	_set_mood(Mood.WAITING)
	_enter(State.ROAM)


func lie_down() -> void:
	_set_mood(Mood.BEATEN)
	_enter(State.ROAM)


func go_away() -> void:
	_set_mood(Mood.AWAY)
	visible = false
	collision_layer = 0


func is_fighting() -> bool:
	return mood in [Mood.TEST, Mood.FURY]


## Where you were so many seconds ago (up to half a second).
func _where_you_were(ago: float) -> Vector2:
	return _trail[maxi(0, _trail.size() - 1 - int(ago * Engine.physics_ticks_per_second))] if not _trail.is_empty() else player.global_position


func _fight(which: Mood, how_healthy: int) -> void:
	_set_mood(which)
	most = how_healthy
	health = how_healthy
	angry = false
	health_changed.emit(health, most)
	_last = Attack.NONE
	_enter(State.ROAM)


func _set_mood(to: Mood) -> void:
	_drop_everything()
	mood = to
	_grace_t = GRACE
	visible = true
	collision_layer = Player.LAYER_ENEMIES


func _stand(x: float) -> void:
	_at = x - area.position.x - INSET
	_goal = _at
	_normal = Vector2.UP
	_up = Vector2.UP
	global_position = _on_track(_at)
	for arm in _arms:
		arm.tip = global_position


## Lets go of whatever she's holding or doing.
func _drop_everything() -> void:
	if player != null and player.is_caught():
		player.let_loose()
	_drop_rock()
	_throws.clear()
	_holding_arm = -1
	attack = Attack.NONE
	_after_leap = Attack.NONE
	_again = 0
	_spin = 0.0
	for arm in _arms:
		arm.busy = false


# ---------------------------------------------------------------- being hit

func take_hit(damage: int, dir: Vector2) -> void:
	if _hit_t > 0.0 or mood in [Mood.WAITING, Mood.AWAY]:
		return
	_hit_t = HIT_GAP
	_flash_t = 0.12
	Puff.pop(get_parent(), global_position - dir * 12.0, SKIN.lightened(0.2), 8, Vector2(8, 10))
	match mood:
		Mood.CALM:
			if _grace_t <= 0.0:
				provoked.emit()
		Mood.BEATEN:
			if _grace_t <= 0.0:
				_die()
		_:
			_lose_health(damage)


func _lose_health(damage: int) -> void:
	health = maxi(health - damage, 0)
	health_changed.emit(health, most)
	if health == 0:
		_drop_everything()
		beaten.emit()
		return
	if not angry and health <= most * enrage_at:
		angry = true
		enraged.emit()
		_drop_everything()
		_enter(State.ROAR)
		return
	if state == State.RECOVER:
		_opening_hits += 1
		if _opening_hits >= hits_per_opening:
			_get_away()


func _die() -> void:
	Puff.pop(get_parent(), global_position, SKIN, 60, Vector2(26, 20))
	Puff.bubbles(get_parent(), global_position, 24, Vector2(26, 20))
	go_away()
	killed.emit()


## One arm less, for good. Says where it came off.
func lose_arm() -> Vector2:
	var arm := _arms[CATCHER]
	arm.gone = true
	Puff.pop(get_parent(), arm.tip, ARM_COLOR, 24, Vector2(10, 10))
	return global_position + (arm.tip - global_position) * 0.6


## You slashed yourself loose (see Player.catch_by).
func cut_loose() -> void:
	if state != State.HOLDING:
		return
	_flash_t = 0.12
	_recover(1.15)
	if is_fighting():
		_lose_health(cut_damage)


## Her hit was stopped by the shield.
func blocked(_at_shield: Vector2) -> void:
	_flash_t = 0.08
	if state == State.STRIKE and attack in [Attack.GRAB, Attack.SLAP]:
		_recover(1.0)


# ---------------------------------------------------------------- every frame

func _physics_process(delta: float) -> void:
	if mood == Mood.AWAY or player == null:
		return
	_time += delta
	_t += delta
	_hit_t -= delta
	_flash_t -= delta
	_grace_t -= delta
	_flee_t -= delta
	_tired_t = 0.45 if state == State.RECOVER else _tired_t - delta
	_trail.append(player.global_position)
	if _trail.size() > 30:
		_trail.remove_at(0)
	var before := global_position
	match mood:
		Mood.WAITING, Mood.BEATEN:
			_sink(delta)
		_:
			_act(delta)
	velocity = (global_position - before) / delta
	_up = _up.slerp(_normal, minf(1.0, 9.0 * delta)) if _up.dot(_normal) > -0.99 else _up.rotated(0.1)
	_watch_rocks(delta)
	if _touch_hurts() and _touches_player(HALF):
		player.take_damage(1, global_position, self)
	_animate(delta)


func _act(delta: float) -> void:
	match state:
		State.ROAM:
			_roam(delta)
		State.LEAP:
			_leap()
		State.WINDUP:
			_wind_up(delta)
		State.STRIKE:
			_strike(delta)
		State.HOLDING:
			_hold()
		State.RECOVER:
			_sink(delta)
			if _t >= _recover_time():
				_end_attack()
		State.ROAR:
			_sink(delta)
			if fmod(_t, 0.1) < delta:
				player.shake(3.0)
			if _t >= 0.9:
				_end_attack()


func _enter(to: State) -> void:
	state = to
	_t = 0.0


func _tempo() -> float:
	if mood == Mood.FURY:
		if _showing:
			return show_tempo
		return frantic_tempo if angry else fury_tempo
	return fierce_tempo if angry else 1.0


func _touch_hurts() -> bool:
	return is_fighting() and _tired_t <= 0.0 and state not in [State.RECOVER, State.HOLDING, State.ROAR]


func _touches_player(half: Vector2) -> bool:
	var gap := (player.global_position - global_position).abs()
	return gap.x < half.x + player.body_size.x * 0.5 and gap.y < half.y + player.body_size.y * 0.5


# ---------------------------------------------------------------- getting around

func _track() -> Rect2:
	return area.grow(-INSET)


func _track_length() -> float:
	return 2.0 * (_track().size.x + _track().size.y)


## The way around the room: along the floor from left to right, up the right wall, back
## across the ceiling and down the left wall.
func _on_track(at: float) -> Vector2:
	var r := _track()
	at = fposmod(at, _track_length())
	if at < r.size.x:
		return Vector2(r.position.x + at, r.end.y)
	at -= r.size.x
	if at < r.size.y:
		return Vector2(r.end.x, r.end.y - at)
	at -= r.size.y
	if at < r.size.x:
		return Vector2(r.end.x - at, r.position.y)
	return Vector2(r.position.x, r.position.y + at - r.size.x)


## Away from the surface there.
func _normal_at(at: float) -> Vector2:
	var r := _track()
	at = fposmod(at, _track_length())
	if at < r.size.x:
		return Vector2.UP
	if at < r.size.x + r.size.y:
		return Vector2.LEFT
	if at < 2.0 * r.size.x + r.size.y:
		return Vector2.DOWN
	return Vector2.RIGHT


## The nearest spot on it.
func _track_at(pos: Vector2) -> float:
	var r := _track()
	var x := clampf(pos.x - r.position.x, 0.0, r.size.x)
	var y := clampf(r.end.y - pos.y, 0.0, r.size.y)
	var best := x
	var gap := absf(pos.y - r.end.y)
	for other: Array in [[absf(pos.x - r.end.x), r.size.x + y], [absf(pos.y - r.position.y), r.size.x + r.size.y + r.size.x - x],
			[absf(pos.x - r.position.x), 2.0 * r.size.x + r.size.y + r.size.y - y]]:
		if other[0] < gap:
			gap = other[0]
			best = other[1]
	return best


## How far along the track, the shorter way around: negative is backwards.
func _way(from: float, to: float) -> float:
	var length := _track_length()
	return fposmod(to - from + length * 0.5, length) - length * 0.5


func _roam(delta: float) -> void:
	var to := player.global_position - global_position
	if mood == Mood.TEST or mood == Mood.FURY:
		_rest_t -= delta
		if _rest_t <= 0.0 and _rock == null and _choose_attack():
			return
		if mood == Mood.TEST and not angry and to.length() < too_close and _flee_t <= 0.0:
			_get_away()
			return
	var left := _way(_at, _goal)
	if absf(left) < 6.0:
		_linger -= delta
		_pace = 0.0
		if _linger <= 0.0:
			_goal = _new_goal()
			_linger = randf_range(0.5, 1.3) if mood == Mood.CALM else randf_range(0.1, 0.5)
		return
	var fastest := calm_speed if mood == Mood.CALM else fierce_speed if angry or mood == Mood.FURY else walk_speed
	# Walking around, she doesn't walk into you: that would be a hit without a warning
	var next := _on_track(_at + signf(left) * 12.0)
	var gap := next.distance_to(player.global_position)
	if gap < PERSONAL_SPACE and gap < to.length():
		_goal = _at - signf(left) * minf(260.0, _track_length() * 0.2)
		_pace = 0.0
		return
	_pace = move_toward(_pace, minf(fastest, 60.0 + absf(left) * 4.0), 900.0 * delta)
	_at += signf(left) * minf(absf(left), _pace * delta)
	global_position = _on_track(_at)
	_normal = _normal_at(_at)


## Somewhere at the distance she likes, not too far to get to.
func _new_goal() -> float:
	var like := fierce_distance if angry or mood == Mood.FURY else careful_distance
	var best := _at
	var best_cost := INF
	for i in 14:
		var at := randf() * _track_length()
		var pos := _on_track(at)
		var cost := absf(pos.distance_to(player.global_position) - like) + absf(_way(_at, at)) * 0.18 + randf() * 90.0
		if _normal_at(at) == Vector2.DOWN:
			cost += 130.0  # where you can't get at her
		if mood == Mood.CALM and pos.distance_to(player.global_position) < 90.0:
			cost += 200.0
		if cost < best_cost:
			best_cost = cost
			best = at
	return best


func _get_away() -> void:
	_drop_everything()
	_flee_t = flee_every
	var r := _track()
	var x := r.position.x + r.size.x * 0.12 if player.global_position.x > r.get_center().x else r.end.x - r.size.x * 0.12
	if absf(x - global_position.x) < 200.0:
		x = r.get_center().x
	if randf() < 0.5:
		_leap_at(Vector2(x, r.end.y))
	else:  # onto the wall over there
		_leap_at(Vector2(r.position.x if x < r.get_center().x else r.end.x, r.end.y - r.size.y * randf_range(0.35, 0.75)))


## Jumps there, and then does `after`.
func _leap_at(to: Vector2, after := Attack.NONE, high := 150.0) -> void:
	_after_leap = after
	_leap_from = global_position
	_leap_to = to
	_leap_over = (_leap_from + to) * 0.5 + Vector2(0, -high)
	_leap_over.y = maxf(_leap_over.y, area.position.y + INSET)
	_leap_time = clampf(_leap_from.distance_to(to) / (leap_speed * _tempo()), 0.35, 0.95)
	_squeeze(Vector2(1.25, 0.7))
	_enter(State.LEAP)


func _leap() -> void:
	var part := minf(1.0, _t / _leap_time)
	global_position = _leap_from.lerp(_leap_over, part).lerp(_leap_over.lerp(_leap_to, part), part)
	_normal = Vector2.UP
	if part < 1.0:
		return
	_squeeze(Vector2(0.75, 1.2))
	if _after_leap != Attack.NONE:
		_begin(_after_leap)
		return
	_land()
	_enter(State.ROAM)


## Back onto the track, wherever that is from here.
func _land() -> void:
	_at = _track_at(global_position)
	_goal = _at
	_normal = _normal_at(_at)
	global_position = _on_track(_at)
	_pace = 0.0


## Exhausted: slides down to the floor.
func _sink(delta: float) -> void:
	var floor_y := area.end.y - (INSET if mood != Mood.BEATEN else 24.0)
	if global_position.y < floor_y - 1.0:
		global_position.y = minf(floor_y, global_position.y + minf(80.0 + _t * 900.0, 520.0) * delta)
	else:
		global_position.y = floor_y
	_normal = Vector2.UP


# ---------------------------------------------------------------- attacks

func _choose_attack() -> bool:
	var far := global_position.distance_to(player.global_position)
	if player.is_hidden() or player.is_caught():
		return false
	if mood == Mood.FURY:
		var picks := _to_show.slice(0, 1) if not _to_show.is_empty() else SHOW.duplicate()
		if picks.size() > 1:
			picks.erase(_last)
		var pick: Attack = picks.pick_random()
		if pick == Attack.GRAB and far > grab_range * 0.9:
			_goal = _track_at(player.global_position)  # comes closer first
			_rest_t = 0.1
			return false
		_showing = not _to_show.is_empty()
		_to_show.erase(pick)
		if pick == Attack.SLAP and far > slap_range:
			_leap_next_to_you(pick)
		else:
			_start(pick)
		return true
	if angry and far > slap_range and far < 420.0 and randf() < 0.45 and _last != Attack.SLAP:
		_leap_next_to_you(Attack.SLAP)
		return true
	if far < slap_range:
		_start(Attack.SLAP)
	elif far < grab_range:
		_start(Attack.GRAB)
	else:
		_goal = _track_at(player.global_position)  # comes closer first
		_rest_t = 0.15
		return false
	return true


func _leap_next_to_you(what: Attack) -> void:
	var beside := player.global_position.x + (-80.0 if global_position.x < player.global_position.x else 80.0)
	_leap_at(Vector2(clampf(beside, _track().position.x, _track().end.x), _track().end.y), what)


func _start(what: Attack) -> void:
	match what:
		Attack.WEB:
			_leap_at(area.get_center() + Vector2(0, 20), what, 60.0)
		Attack.POUND:
			_leap_at(Vector2(_above_player(), _track().position.y), what, 0.0)
		_:
			_begin(what)


func _begin(what: Attack) -> void:
	attack = what
	_last = what
	_after_leap = Attack.NONE
	_opening_hits = 0
	if what not in [Attack.WEB, Attack.POUND]:
		_land()
	_side = 1.0 if player.global_position.x > global_position.x else -1.0
	_aim = (player.global_position - global_position).normalized()
	match what:
		Attack.SLAP:
			_again = 1 if angry and not _showing else 0
			_take_arms(SLAPPERS)
		Attack.GRAB:
			_take_arms(GRABBERS)
		Attack.TOSS:
			_take_arms([CATCHER])
		Attack.INK:
			_again = 0 if _showing else 1
		Attack.WEB:
			_again = 1 if angry and not _showing else 0
			_web_turn = _aim.angle()
			_take_arms(range(WEB_ARMS))
	_enter(State.WINDUP)


func _take_arms(which: Array) -> void:
	for i: int in which:
		_arms[i].busy = true


func _windup_time() -> float:
	var time: float = {Attack.GRAB: grab_windup, Attack.SLAP: slap_windup, Attack.TOSS: toss_windup, Attack.WHIRL: whirl_windup,
		Attack.WEB: web_windup, Attack.INK: ink_windup, Attack.POUND: pound_hang}.get(attack, 1.0)
	return time / _tempo()


func _wind_up(delta: float) -> void:
	var left := _windup_time() - _t
	var part := clampf(_t / _windup_time(), 0.0, 1.0)
	match attack:
		Attack.GRAB, Attack.TOSS:
			if left > grab_lock:
				_aim = (player.global_position - global_position).normalized()
			# Coiled back, away from where they're going
			for k in GRABBERS.size():
				if attack == Attack.GRAB:
					var back := global_position - _aim.rotated(0.6 * (k * 2.0 - 1.0)) * lerpf(30.0, 62.0, part)
					_move_tip(GRABBERS[k], back + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 3.0 * part, delta)
			if attack == Attack.TOSS:
				_move_tip(CATCHER, global_position - _aim * 40.0 + Vector2(0, -44), delta)
		Attack.SLAP:
			for k in SLAPPERS.size():
				var raised := Vector2(-_side, 0.0).rotated(_side * lerpf(0.0, 1.0 + 0.16 * k, part))
				_move_tip(SLAPPERS[k], global_position + raised * lerpf(50.0, 92.0, part), delta)
		Attack.WEB:
			for i in WEB_ARMS:
				_move_tip(i, global_position + _web_dir(i) * lerpf(26.0, 44.0, part), delta)
		Attack.WHIRL:
			_spin += _side * delta * lerpf(4.0, 22.0, part)
		Attack.POUND:
			if left > 0.16:
				global_position.x = move_toward(global_position.x, _above_player(), 420.0 * delta)
			_normal = Vector2.DOWN
	if left <= 0.0:
		_enter(State.STRIKE)
		_launch()


func _launch() -> void:
	match attack:
		Attack.GRAB:
			_throws = [{"arm": GRABBERS[0], "dir": _aim, "length": 0.0, "back": false, "wait": 0.0},
				{"arm": GRABBERS[1], "dir": Vector2.ZERO, "length": 0.0, "back": false, "wait": grab_gap / _tempo()}]
		Attack.WHIRL:
			# Along the track, the way that leads to you
			_whirl_way = signf(_way(_at, _track_at(player.global_position)))
			if _whirl_way == 0.0:
				_whirl_way = 1.0
			_whirl_left = whirl_distance
			player.shake(3.0)
		Attack.TOSS:
			if is_instance_valid(_rock):
				_tossed = _rock
				_rock = null
				_tossed.throw(_aim * toss_speed + Vector2(0, -50))
			_recover(0.6)
		Attack.INK:
			for i in 5:
				var blob := InkBlob.new()
				blob.velocity = _aim.rotated((i - 2) * ink_spread) * ink_speed * _tempo()
				blob.area = area
				blob.position = position + _aim * 30.0
				get_parent().add_child(blob)
			_squeeze(Vector2(0.8, 1.2))


func _strike(delta: float) -> void:
	match attack:
		Attack.GRAB:
			_throw_arms(delta)
		Attack.SLAP:
			var part := clampf(_t / slap_time, 0.0, 1.0)
			for k in SLAPPERS.size():
				var swung := Vector2(-_side, 0.0).rotated(_side * lerpf(1.0 + 0.16 * k, PI + 0.5 - 0.22 * k, part))
				_arms[SLAPPERS[k]].tip = global_position + swung * slap_reach * (1.0 - 0.07 * k)
			if _in_slap(player.global_position):
				player.take_damage(1, global_position, self)
			if state != State.STRIKE:
				return  # (the shield stopped her)
			if part >= 1.0:
				player.shake(5.0)
				if _again > 0:
					_again -= 1
					_side = 1.0 if player.global_position.x > global_position.x else -1.0
					_enter(State.WINDUP)
				else:
					_recover(1.0)
		Attack.WHIRL:
			var step := minf(whirl_speed * _tempo() * delta, _whirl_left)
			_whirl_left -= step
			_at += _whirl_way * step
			global_position = _on_track(_at)
			_normal = _normal_at(_at)
			_spin += _whirl_way * delta * 22.0
			if _touches_player(Vector2(32, 32)):
				player.take_damage(1, global_position, self)
			if _whirl_left <= 0.0:
				_recover(1.2)
		Attack.WEB:
			for i in WEB_ARMS:
				_arms[i].tip = global_position + _web_dir(i) * _to_edge(_web_dir(i)) * minf(1.0, _t / 0.06)
				if absf((player.global_position - global_position).cross(_web_dir(i))) < 17.0 and (player.global_position - global_position).dot(_web_dir(i)) > 0.0:
					player.take_damage(1, global_position, self)
			if _t >= web_time:
				if _again > 0:
					_again -= 1
					_web_turn += PI / WEB_ARMS
					_enter(State.WINDUP)
					_t = _windup_time() * 0.35
				else:
					_recover(1.3)
		Attack.INK:
			if _t >= 0.3 / _tempo():
				if _again > 0:
					_again -= 1
					_aim = (player.global_position - global_position).normalized().rotated(ink_spread * 0.5)
					_enter(State.WINDUP)
					_t = _windup_time() * 0.4
				else:
					_recover(0.9)
		Attack.POUND:
			global_position.y += pound_speed * delta
			_normal = Vector2.UP
			if global_position.y >= _track().end.y:
				_land()
				player.shake(12.0)
				_squeeze(Vector2(1.5, 0.55))
				for way: float in [-1.0, 1.0]:
					var wave := ShockWave.new()
					wave.position = Vector2(position.x + way * 26.0, position.y + INSET)
					wave.speed = way * wave_speed * _tempo()
					wave.left = area.position.x + 8.0
					wave.right = area.end.x - 8.0
					get_parent().add_child(wave)
				_recover(1.3)


## GRAB: both arms shoot out one after the other, and come back.
func _throw_arms(delta: float) -> void:
	var busy := false
	for throw: Dictionary in _throws:
		if _t < throw["wait"]:
			busy = true
			continue
		if throw["dir"] == Vector2.ZERO:
			# The second one goes where you were a moment ago: keep moving, and it misses
			throw["dir"] = (_where_you_were(fierce_lag if angry else grab_lag) - global_position).normalized()
		var length: float = throw["length"]
		length += (-1500.0 if throw["back"] else grab_speed * _tempo()) * delta
		if length >= grab_range:
			throw["back"] = true
		throw["length"] = clampf(length, 0.0, grab_range)
		var dir: Vector2 = throw["dir"]
		_arms[throw["arm"]].tip = global_position + dir * throw["length"]
		if length <= 0.0 and throw["back"]:
			continue
		busy = true
		if not throw["back"] and _on_line(dir, length) and player.catch_by(self, 1):
			_holding_arm = throw["arm"]
			for other in GRABBERS:
				_arms[other].busy = other == _holding_arm
			_enter(State.HOLDING)
			return
		if state != State.STRIKE:
			return  # (the shield stopped her)
	if not busy:
		_recover(1.3)


## Is some part of you on this line?
func _on_line(dir: Vector2, length: float) -> bool:
	var to := player.global_position - global_position
	return absf(to.cross(dir)) < 17.0 and to.dot(dir) > 0.0 and to.dot(dir) < length + 14.0


func _in_slap(pos: Vector2) -> bool:
	var to := pos - global_position
	return to.length() < slap_reach + 8.0 and to.x * _side > -14.0


func _hold() -> void:
	if not player.is_caught():
		if state == State.HOLDING:  # hit the wall, or something else got you out
			_recover(0.7)
		return
	_arms[_holding_arm].tip = player.global_position
	if _t >= hold_time and _t - get_physics_process_delta_time() < hold_time:
		# Too slow. The wall on the other side of you, at your height
		var way := 1.0 if player.global_position.x > global_position.x else -1.0
		var x := area.end.x - 12.0 if way > 0.0 else area.position.x + 12.0
		player.fling_at(Vector2(x, clampf(player.global_position.y, area.position.y + 24.0, area.end.y - 24.0)), 1)


func _recover(share: float) -> void:
	for arm in _arms:
		arm.busy = false
	_throws.clear()
	_holding_arm = -1
	_spin = 0.0
	_opening_hits = 0
	_recover_share = share
	attack = Attack.NONE
	_enter(State.RECOVER)


func _recover_time() -> float:
	return _recover_share * (fury_recover * (show_recover if _showing else 1.0) if mood == Mood.FURY else recover_fierce if angry else recover_careful)


func _end_attack() -> void:
	_land()
	var rest := fury_rest if mood == Mood.FURY else rest_fierce if angry else rest_careful
	_rest_t = randf_range(rest.x, rest.y)
	_linger = 0.0
	attack = Attack.NONE
	_enter(State.ROAM)


func _above_player() -> float:
	return clampf(player.global_position.x, _track().position.x, _track().end.x)


func _web_dir(i: int) -> Vector2:
	return Vector2.from_angle(_web_turn + TAU * i / WEB_ARMS)


## How far it is from her to the wall that way.
func _to_edge(dir: Vector2) -> float:
	var far := INF
	if dir.x != 0.0:
		far = minf(far, ((area.end.x if dir.x > 0.0 else area.position.x) - global_position.x) / dir.x)
	if dir.y != 0.0:
		far = minf(far, ((area.end.y if dir.y > 0.0 else area.position.y) - global_position.y) / dir.y)
	return far


# ---------------------------------------------------------------- rocks

func _watch_rocks(delta: float) -> void:
	if is_instance_valid(_tossed) and _tossed.is_flying():
		if (_tossed.global_position - player.global_position).length() < 26.0 and not player.is_untouchable():
			player.take_damage(1, _tossed.global_position, self)
			_tossed = null
	else:
		_tossed = null
	if is_instance_valid(_rock):
		_rock_t += delta
		_rock.hold_point = _arms[CATCHER].tip
		if state in [State.ROAM, State.LEAP] or mood == Mood.CALM:
			_move_tip(CATCHER, global_position + _up * 48.0 + Vector2(0, -8), delta)
		if state == State.ROAM and _rock_t > 0.35:
			if mood == Mood.TEST:
				_begin(Attack.TOSS)
			elif _rock_t > 0.7:
				_drop_rock()
		return
	_rock = null
	if state not in [State.ROAM, State.LEAP] or mood not in [Mood.TEST, Mood.CALM, Mood.FURY] or _arms[CATCHER].gone:
		return
	for pebble: Pebble in get_tree().get_nodes_in_group("pebbles"):
		var to := global_position - pebble.global_position
		if pebble != _tossed and pebble.is_flying() and to.length() < CATCH_RANGE and pebble.linear_velocity.dot(to) > 0.0:
			_rock = pebble
			_rock_t = 0.0
			_arms[CATCHER].busy = true
			_arms[CATCHER].tip = pebble.global_position
			pebble.grab()
			Puff.bubbles(get_parent(), pebble.global_position, 6)
			return


func _drop_rock() -> void:
	if is_instance_valid(_rock):
		_rock.release_hold()
	_rock = null
	if not _arms.is_empty():
		_arms[CATCHER].busy = false


# ---------------------------------------------------------------- looks

func _move_tip(arm: int, to: Vector2, delta: float) -> void:
	_arms[arm].tip = _arms[arm].tip.lerp(to, minf(1.0, 16.0 * delta))


func _squeeze(shape: Vector2) -> void:
	_visual.scale = shape


func _animate(delta: float) -> void:
	_visual.scale = _visual.scale.lerp(Vector2(1.25, 0.75) if mood == Mood.BEATEN else Vector2.ONE, minf(1.0, 10.0 * delta))
	var lean := _up.angle() + PI * 0.5
	_visual.rotation = lean * 0.75 + _spin
	if mood == Mood.BEATEN:
		_visual.rotation = 0.3 + 0.03 * sin(_time * 2.0)
	var tint := Color.WHITE
	if angry and is_fighting() or mood == Mood.FURY:
		tint = ANGRY_TINT
	if state == State.WINDUP and is_fighting():
		tint = tint.lerp(Color(1.9, 1.6, 1.3), 0.5 + 0.5 * sin(_t * 30.0))
	elif state == State.RECOVER or mood == Mood.BEATEN:
		tint = tint.lerp(Color(0.55, 0.5, 0.65), 0.6)
	_visual.modulate = Color(3, 3, 3) if _flash_t > 0.0 else tint
	var look := (player.global_position - global_position).normalized() * 2.0
	($Visual/Eyes as Node2D).position = look.rotated(-_visual.rotation)
	var stepping := 0
	for arm in _arms:
		stepping += int(arm.is_stepping())
	var space := get_world_2d().direct_space_state
	for i in _arms.size():
		var arm := _arms[i]
		if attack == Attack.WHIRL and state == State.STRIKE:
			arm.busy = true
			arm.tip = global_position + Vector2.from_angle(_spin + TAU * i / 8.0) * 44.0
		arm.update(delta, global_position, -_up, velocity, _ray, space, stepping < 4)
		stepping += int(arm.is_stepping())
		arm.line.modulate = _visual.modulate
	_signs.queue_redraw()


## What she's about to do, for whoever looks closely.
func _draw_signs() -> void:
	if state != State.WINDUP or not is_fighting():
		return
	var part := clampf(_t / _windup_time(), 0.0, 1.0)
	match attack:
		Attack.GRAB, Attack.TOSS:
			var locked := _windup_time() - _t <= grab_lock
			if not angry or locked:
				_signs.draw_dashed_line(_aim * 40.0, _aim * grab_range, Color(GLINT, 0.65 if locked else 0.25 * part), 2.0, 9.0)
			for i: int in GRABBERS if attack == Attack.GRAB else [CATCHER]:
				_signs.draw_circle(_signs.to_local(_arms[i].tip), 5.0 + 3.0 * part, Color(GLINT, part))
		Attack.SLAP:
			var fan := PackedVector2Array([Vector2.ZERO])
			for i in 13:
				fan.append(Vector2(0, -slap_reach).rotated(_side * PI * i / 12.0))
			_signs.draw_colored_polygon(fan, Color(GLINT, 0.1 * part))
		Attack.WEB:
			for i in WEB_ARMS:
				_signs.draw_line(_web_dir(i) * 40.0, _web_dir(i) * _to_edge(_web_dir(i)), Color(GLINT, 0.15 + 0.4 * part), 2.0)
