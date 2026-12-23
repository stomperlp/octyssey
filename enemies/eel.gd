class_name Eel
extends Node2D
## First boss: Kresnek the Devourer, a moray eel. The head swims, and everything behind it follows the
## exact path it took. It doesn't wander: it STALKS you, circling at a distance, and
## waits for a moment when you're busy or can't dodge (Player.is_exposed) - or until
## it runs out of patience. It holds back while your shield is in the way. Then:
##   DASH    from a distance: coils up, aims a little ahead of you, locks when it
##           glints, and shoots off. It still bends towards you a bit on the way.
##           Running into a wall doesn't stop it for long: it glances off.
##   SNAP    up close: opens its jaws, then bites with a short lunge.
## After `attacks_per_round` of those, hit or miss, it leaves through a hole (see
## Hole). From in there it bites (POKE) out of holes you stand too close to, with
## hardly any warning. Then eyes light up in one of the holes near you, and it comes
## out, biting if it can reach you (AMBUSH).
## At half health it gets angry: everything is faster, it's less patient, follows a
## dash that missed with another one, no longer shows where it's aiming, and starts
## each round with a SLAP against a wall that brings rocks down from the ceiling.
##
## Fish: while it's hurt it goes after the ones swimming around (FEED) and heals itself
## with them, unless you eat them first. While it chews it's an easy target.
## The holes are its home: an octopus sitting in one gets dragged out by its teeth.
## Beaten, it doesn't die but flees into a hole. You can follow it to its cave (see
## EelCave) and decide what becomes of it (Fate). Challenged again, it fights for its
## life (make_desperate): angry from the start, even faster below half health, and this
## time it doesn't flee.
##
## Touching it hurts: keep out of its way, or jump over it. Not while it's worn out
## (RECOVER) or slapping: those are your openings. After `hits_per_opening` hits it
## thrashes loose. (`guard` can make it tougher outside of openings.)
## Tentacles: see EelSegment. The shield stops its bites. It kicks rocks around.
## It needs a Terrain and some Hole nodes in the level. It sleeps until wake().
## Everything the eel does scales with tempo(), so that's the one to change for
## "faster".

signal health_changed(current: int, maximum: int)
signal enraged
signal defeated(hole: Hole)  ## it has fled into this one
signal died

enum State { ASLEEP, HIDDEN, LURK, POKE, EMERGING, STALK, FEED, WINDUP, STRIKE, RECOVER, RETREAT, TO_WALL, SLAP, FLEEING, DYING, GONE, RESTING }
enum Attack { NONE, DASH, SNAP, POKE, AMBUSH, SLAP }

## What became of it (Game.fate). REMATCH: you challenged it again. ESCAPED: and lost.
## (These numbers are in people's saves: only add to the end.)
enum Fate { WILD, BEATEN, SPARED, ROBBED, REMATCH, DEAD, ESCAPED }

const KRESNEK := &"kresnek"
const NAME := "Kresnek the Devourer"
const ROCK_SCENE := preload("res://world/falling_rock.tscn")
const GLINT_COLOR := Color(1.0, 0.95, 0.6)
const LINE_COLOR := Color(0.8, 1.0, 0.75, 0.2)
const LOCKED_COLOR := Color(1.0, 0.9, 0.5, 0.6)
const ANGRY_TINT := Color(1.35, 0.72, 0.62)
const RADIUS := 17.0  # how close the head's middle gets to walls
const HEAD_ON := 0.45  # hitting a surface at a flatter angle than this it slides along
const HIT_GAP := 0.15  # one slash can touch several pieces: it only counts once
const STIR_TIME := 0.3  # the warning that an opening is about to end
const FED_COLOR := Color(0.85, 1.4, 0.9)
const FLEE_SHOCK := 0.7  # beaten: thrashes this long before it takes off
const NOTICE_TIME := 0.12  # you have to be exposed this long before it pounces

@export var max_health := 184
@export_range(0.0, 1.0, 0.05) var enrage_at := 0.5  ## share of its health
@export var enraged_tempo := 1.3  ## how much faster it is once angry

@export_group("Fighting for its life")
@export var desperate_health := 240
@export var desperate_tempo := 1.5  ## below half health; above it's enraged_tempo
@export var desperate_follow_ups := 2  ## extra dashes after a miss, below half health
@export var desperate_feed_every := 7.0

@export_group("Moving")
@export var spacing := 44.0  ## between the middles of two pieces
@export var stalk_speed := 165.0
@export var stalk_distance := 260.0  ## how far away from you it circles
@export var retreat_speed := 230.0  ## on its way to a hole
@export var turn_speed := 6.5  ## radians per second

@export_group("Touching it")
@export var touch_damage := 1
@export var touch_grace := 0.6  ## harmless this long after an opening ends, so you can get clear
@export var hits_per_opening := 4  ## then it gets going again early
@export_range(0.1, 1.0, 0.05) var guard := 1.0  ## share of the damage it takes outside of openings: 1 all of it

@export_group("Attacks")
@export var attack_damage := 1
@export var dash_damage := 1
@export var attacks_per_round := 3  ## then it hides
@export var rest_min := 1.1  ## leaves you alone at least this long between attacks...
@export var rest_max := 1.6  ## ...and at most this long
@export var patience := 2.6  ## after that it waits this long for a good moment, then attacks anyway
@export var angry_patience := 1.0
@export var dash_range := 180.0  ## rather not from closer than this: there'd be no time to dodge
@export var dash_windup := 1.1
@export var dash_lock := 0.5  ## the aim is locked this long before it goes
@export var dash_speed := 490.0
@export var dash_distance := 480.0
@export var dash_lead := 0.25  ## aims ahead of where you are going: 0 not at all, 1 fully
@export var dash_seek := 0.3  ## bends towards you while it flies, in radians per second
@export var dash_follow_ups := 1  ## extra dashes after one that missed, once it's angry
@export var follow_up_windup := 0.6
@export var dash_recover := 0.9
@export var snap_range := 105.0  ## closer than this it snaps instead of dashing
@export var snap_windup := 0.85
@export var snap_lock := 0.2
@export var snap_time := 0.14
@export var snap_speed := 400.0
@export var snap_recover := 0.9
@export var blocked_stun := 0.3  ## after biting the player's shield

@export_group("Feeding")
@export var feed_every := 9.0  ## goes for a fish this often, if it's hurt and there are any
@export var feed_speed := 185.0
@export var feed_heal := 10  ## health it gets back from each one
@export var chew_time := 1.0  ## busy with it for this long: an opening
@export var feed_give_up := 4.0  ## it stops chasing one after this long

@export_group("Hiding")
@export var poke_wait := 0.55  ## how long it's quiet before each bite out of a hole, and before it comes out
@export var pokes := 1  ## bites out of holes each time it hides
@export var angry_pokes := 2
@export var poke_warning := 0.42
@export var poke_reach := 60.0  ## how far its head comes out
@export var poke_range := 105.0  ## standing closer to a hole than this is asking for it
@export var hole_warning := 0.8  ## eyes in the hole before it comes out
@export var hole_choices := 3  ## comes out of one of this many holes nearest to you
@export var ambush_range := 190.0  ## comes out biting if you're this close to the hole
@export var ambush_speed := 370.0
@export var ambush_distance := 125.0  ## how far out of the hole that bite goes
@export var ambush_recover := 1.0

@export_group("Slap")
@export var slap_windup := 0.8
@export var slap_recover := 0.8
@export var rock_count := 7
@export var rock_spread := 1.3  ## the rocks start falling over this many seconds
@export var most_rocks := 5  ## that can lie around; more than that shatter
@export var kick_power := 1.15  ## how fast it sends rocks flying, compared to how fast it swims

var state := State.ASLEEP
var attack := Attack.NONE
var health := 0
var angry := false
var desperate := false  # the rematch
var attacks_done := 0  # this round
var attacks_started := 0  # ever; for tests and tuning
var hole: Hole  # the one it's in, going to or coming out of

var _t := 0.0  # in this state
var _length := 0.0  # how long this state lasts
var _rest_t := 0.0
var _heading := 0.0
var _travelled := 0.0
var _crashed := false
var _biting := false
var _slap_due := false
var _slap_side := Vector2.ZERO  # away from the wall it's about to slap
var _slap_lift := 0.0
var _pull := 0.0  # drawn back, coiled up: 0-1
var _jaw := 0.0  # 0-1
var _hit_t := 0.0
var _grace_t := 0.0
var _hits_taken := 0  # in this opening
var _flash_t := 0.0
var _wiggle := 0.0
var _around := 1  # which way round you it's circling
var _spot_t := 0.0  # until it picks a new place to swim to
var _patience_t := 0.0
var _exposed_t := 0.0  # how long you've been exposed
var _follow_ups := 0
var _pokes_left := 0
var _poke_dir := Vector2.ZERO
var _sunk := 0.0  # how much of it has gone into a hole
var _frantic := false  # the rematch, below half health
var _pieces_left := 0
var _prey: Fish
var _hunger_t := 0.0
var _fed_t := 0.0
var _trail: PackedVector2Array  # where the head has been, newest first
var _path: PackedVector2Array
var _grid := AStarGrid2D.new()
var _corners: PackedVector2Array  # of the room
var _holes: Array[Hole] = []
var _player: Player
var _parts: Array[EelSegment] = []
var _ray := PhysicsRayQueryParameters2D.new()
var _bite_query := PhysicsShapeQueryParameters2D.new()
var _touch_query := PhysicsShapeQueryParameters2D.new()
var _kick_query := PhysicsShapeQueryParameters2D.new()

@onready var head: EelSegment = $Head
@onready var tail: EelSegment = $Tail
@onready var bite: CollisionShape2D = $Head/Bite/CollisionShape2D
@onready var _jaw_top: Node2D = $Head/Visual/JawTop
@onready var _jaw_bottom: Node2D = $Head/Visual/JawBottom
@onready var _glint: Polygon2D = $Glint
@onready var _line: Line2D = $AimLine
@onready var _skin: Line2D = $Skin


func _ready() -> void:
	health = max_health
	_parts = [head, $Body1, $Body2, $Body3, $Tail]
	_ray.collision_mask = Player.LAYER_WORLD | Player.LAYER_SLICK
	_bite_query.shape = bite.shape
	_bite_query.collision_mask = Player.LAYER_PLAYER
	_touch_query.collision_mask = Player.LAYER_PLAYER
	_kick_query.collision_mask = Player.LAYER_PROPS
	_glint.color = GLINT_COLOR
	_set_out(false)
	_place(0.0)


## The level is ready: look around, and wait inside a hole.
func set_up(terrain: Terrain, player: Player) -> void:
	_player = player
	_holes.assign(get_tree().get_nodes_in_group("holes").filter(func(h: Node) -> bool: return terrain.get_parent().is_ancestor_of(h)))
	_build_grid(terrain)


func wake() -> void:
	if state == State.ASLEEP:
		_hide()
		_hunger_t = feed_every
		_pokes_left = 0
		_length = 0.0  # straight to the eyes lighting up


## The rematch. Call before wake().
func make_desperate() -> void:
	desperate = true
	angry = true
	max_health = desperate_health
	health = max_health
	feed_every = desperate_feed_every
	show_scar()


func show_scar() -> void:
	($Head/Visual/JawTop/Scar as Node2D).visible = true


## Lies there quietly instead of fighting, stretched out along `body` from head to tail.
func rest_along(body: PackedVector2Array) -> void:
	_trail = body
	_heading = (body[0] - body[1]).angle()
	_enter(State.RESTING)
	visible = true


## Had enough of you: disappears into a hole.
func slip_away() -> void:
	_enter(State.FLEEING)
	_t = FLEE_SHOCK
	hole = _nearest_hole()
	_route(hole.mouth())


## How fast everything goes: 1 at first, more once it's angry.
func tempo() -> float:
	if _frantic:
		return desperate_tempo
	return enraged_tempo if angry else 1.0


func is_attacking() -> bool:
	return state in [State.WINDUP, State.STRIKE, State.POKE] or (state == State.EMERGING and attack == Attack.AMBUSH)


## It won't follow you any more: time to get out of the way.
func is_locked() -> bool:
	if state == State.WINDUP:
		return _length - _t <= _lock_time()
	return is_attacking()


## (Not any shorter when it's angry: that's your time to react.)
func _lock_time() -> float:
	return dash_lock if attack == Attack.DASH else snap_lock


func is_out() -> bool:
	return state not in [State.ASLEEP, State.HIDDEN, State.LURK, State.FLEEING, State.DYING, State.GONE, State.RESTING]


func is_fighting() -> bool:
	return state not in [State.ASLEEP, State.GONE]


func is_beaten() -> bool:
	return state in [State.FLEEING, State.DYING, State.GONE]


## Worn out, stunned or busy slapping: hits do full damage and touching it is safe.
func is_open() -> bool:
	return state in [State.RECOVER, State.SLAP]


## Is it dangerous to touch right now?
func touch_hurts() -> bool:
	return is_out() and not is_open() and _grace_t <= 0.0 and not _ridden()


## Which way it's looking (and biting).
func aim() -> Vector2:
	return Vector2.from_angle(_heading)


func parts() -> Array[EelSegment]:
	return _parts


# ---------------------------------------------------------------- states

func _physics_process(delta: float) -> void:
	_t += delta
	_hit_t -= delta
	_grace_t -= delta
	_flash_t -= delta
	_fed_t -= delta
	_hunger_t -= delta
	_biting = false
	match state:
		State.HIDDEN:
			if _t >= _length:
				_lurk()
		State.LURK:
			if _t >= _length:
				_poke_out() if attack == Attack.POKE else _emerge()
		State.POKE:
			_poke()
		State.EMERGING:
			_come_out(delta)
		State.STALK:
			_stalk(delta)
		State.FEED:
			_feed(delta)
		State.WINDUP:
			if not is_locked():
				_turn(_aim_point() - head.global_position, turn_speed * tempo() * delta)
			if _t >= _length:
				_enter(State.STRIKE, snap_time if attack == Attack.SNAP else 9.0)
		State.STRIKE:
			_strike(delta)
		State.RECOVER:
			if _t >= _length:
				_next()
		State.RETREAT:
			if _leave(retreat_speed * tempo() * delta):
				_hide()
		State.TO_WALL:
			if _follow(retreat_speed * tempo() * delta) or _t > 4.0:
				_enter(State.SLAP, (slap_windup + slap_recover) / tempo())
				attacks_started += 1
				attacks_done += 1
				attack = Attack.SLAP
				_slap_due = false
				_travelled = 0.0
		State.SLAP:
			_slap()
		State.FLEEING:
			_flee(delta)
		State.DYING:
			_fall_apart()
	_place(delta)
	if _biting:
		_bite()
	if touch_hurts():
		_touch()
	_kick_rocks()
	_animate(delta)


func _enter(new_state: State, length := 0.0) -> void:
	state = new_state
	_t = 0.0
	_length = length


## Done with that: hide, slap or go back to stalking.
func _next() -> void:
	_grace_t = touch_grace
	attack = Attack.NONE
	_crashed = false
	if _slap_due:
		_go_slap()
	elif attacks_done >= attacks_per_round:
		_enter(State.RETREAT)
		hole = _nearest_hole()
		_route(hole.mouth())
	else:
		_start_stalk()


func _start_stalk() -> void:
	_enter(State.STALK)
	_rest_t = randf_range(rest_min, rest_max) / tempo()
	_patience_t = angry_patience if angry else patience
	_exposed_t = 0.0
	_spot_t = 0.0


## Circles you, and waits for the moment.
func _stalk(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	_spot_t -= delta
	if _follow(stalk_speed * tempo() * delta) or _spot_t <= 0.0:
		_pick_spot()
	_rest_t -= delta
	_exposed_t = _exposed_t + delta if _player.is_exposed() else 0.0
	if _hunger_t <= 0.0 and health < max_health and not _ridden() and _find_prey():
		return
	if _rest_t > 0.0 or _ridden() or _player.is_untouchable() or _player.is_hidden():
		return
	_patience_t -= delta
	var at := _player.global_position
	var distance := head.global_position.distance_to(at)
	if not _sees(at):
		return
	if _player.is_guarding(head.global_position) and _patience_t > -1.5:
		return  # no use biting a shell: carry on round to the other side
	if distance <= snap_range:
		_attack(Attack.SNAP, snap_windup / tempo())
	elif not _fits_through(at):
		return  # it'd get stuck on the corner of a block
	elif distance >= dash_range:
		if _exposed_t >= NOTICE_TIME or _patience_t <= 0.0:
			_attack(Attack.DASH, dash_windup / tempo())
	elif _patience_t < -0.6:  # too far to bite, too close to dash fairly; but enough is enough
		_attack(Attack.DASH, dash_windup / tempo())


## Hurt and hungry: off to the nearest fish. That's your moment to eat it first.
func _find_prey() -> bool:
	_hunger_t = feed_every / tempo()
	_prey = null
	for fish: Fish in get_tree().get_nodes_in_group("fish"):
		if fish.is_about() and fish.get_parent() == get_parent() and (_prey == null
				or fish.global_position.distance_to(head.global_position) < _prey.global_position.distance_to(head.global_position)):
			_prey = fish
	if _prey == null:
		return false
	_prey.hunted = true
	_spot_t = 0.0
	_enter(State.FEED)
	return true


func _feed(delta: float) -> void:
	if not is_instance_valid(_prey) or not _prey.is_about() or _ridden() or _t > feed_give_up:
		_stop_feeding()
		return
	var to := _prey.global_position - head.global_position
	if to.length() < 30.0:
		_prey.get_eaten()
		_jaw = 0.0
		_fed_t = 0.4
		health = mini(health + feed_heal, max_health)
		health_changed.emit(health, max_health)
		Puff.pop(get_parent(), _prey.global_position, FED_COLOR, 14)
		_prey = null
		_rest(chew_time)
		return
	_spot_t -= delta
	if _spot_t <= 0.0:
		_spot_t = 0.25
		_route(_prey.global_position)
	var step := feed_speed * tempo() * delta
	if to.length() < 70.0:  # nearly there: straight at it
		_turn(to, turn_speed * 1.6 * tempo() * delta)
		_advance(minf(step, to.length()))
	else:
		_follow(step)


func _stop_feeding() -> void:
	if is_instance_valid(_prey):
		_prey.hunted = false
	_prey = null
	_start_stalk()


func _attack(what: Attack, windup: float) -> void:
	attack = what
	attacks_started += 1
	attacks_done += 1
	_follow_ups = (desperate_follow_ups if _frantic else dash_follow_ups) if angry and what == Attack.DASH else 0
	_enter(State.WINDUP, windup)


## Somewhere further along the circle around you, from where it can see you. With
## you on its tail, it just tries to get as far as it can.
func _pick_spot() -> void:
	_spot_t = 0.5
	var from := head.global_position
	if _ridden():
		_spot_t = 1.2
		var far := _corners[0]
		for corner in _corners:
			if corner.distance_to(from) > far.distance_to(from):
				far = corner
		_route(far)
		return
	var at := _player.global_position
	var now := (from - at).angle()
	var best := INF
	var spot := from
	for way: int in [_around, -_around]:
		for turn: float in [0.5, 0.8, 1.1]:
			for reach: float in [1.0, 0.8, 1.25]:
				var there := at + Vector2.from_angle(now + way * turn) * stalk_distance * reach
				var cell := _cell_at(there)
				var pos := _grid.get_point_position(cell)
				var cost := pos.distance_to(there) + absf(pos.distance_to(at) - stalk_distance) * 0.6 \
					+ (0.0 if way == _around else 70.0) + 25.0 * absf(aim().angle_to(pos - from)) \
					+ (80.0 if pos.distance_to(from) < 60.0 else 0.0)
				if not _clear(pos, at):
					cost += 220.0
				if cost < best:
					best = cost
					spot = pos
	var turned := (from - at).angle_to(spot - at)
	if absf(turned) > 0.1:
		_around = 1 if turned > 0.0 else -1
	_route(spot)


## Where it aims: for a dash, a bit ahead of you.
func _aim_point() -> Vector2:
	var at := _player.global_position
	if attack != Attack.DASH:
		return at
	var time := maxf(0.0, _length - _t) + head.global_position.distance_to(at) / (dash_speed * tempo())
	var lead := (_player.velocity * time * dash_lead).limit_length(130.0)
	var ahead := at + lead
	return ahead.clamp(_corners[0], _corners[2])  # (nobody falls through the floor)


func _strike(delta: float) -> void:
	_biting = true
	var speed := (snap_speed if attack == Attack.SNAP else dash_speed) * tempo()
	if attack == Attack.DASH and is_instance_valid(_player):
		var to := _player.global_position - head.global_position
		if absf(aim().angle_to(to)) < 1.0:  # not once it's past you
			_turn(to, dash_seek * tempo() * delta)
	var hit := _wall_ahead(speed * delta)
	if not hit.is_empty():
		if attack == Attack.SNAP:
			speed = 0.0
		else:
			var head_on := (hit["normal"] as Vector2).dot(aim()) < -HEAD_ON
			_glance_off(hit["normal"])
			if head_on or not _wall_ahead(speed * delta).is_empty():
				_shake(6.0)
				_dash_over(0.0)
				return
	_advance(speed * delta)
	_travelled += speed * delta
	if attack == Attack.SNAP:
		if _t >= _length:
			_rest(snap_recover)
	elif _travelled >= dash_distance:
		_dash_over(dash_recover)


## Turns along the surface it ran into (towards you, if it could go either way).
func _glance_off(normal: Vector2) -> void:
	var along := aim().slide(normal)
	if along.length() < 0.2:
		along = normal.orthogonal()
		if along.dot(_player.global_position - head.global_position) < 0.0:
			along = -along
	_heading = along.angle()


## Another one right away if it's angry and missed; otherwise a breather, if it's
## that kind of dash (0: it ran into something and just swims on).
func _dash_over(breather: float) -> void:
	_travelled = 0.0
	var at := _player.global_position
	if _follow_ups > 0 and not _player.is_untouchable() and _sees(at) and head.global_position.distance_to(at) > snap_range:
		_follow_ups -= 1
		_enter(State.WINDUP, follow_up_windup)
	elif breather > 0.0:
		_rest(breather)
	else:
		_next()


func _rest(length: float) -> void:
	_travelled = 0.0
	_hits_taken = 0
	_enter(State.RECOVER, length / tempo())


## A tentacle that grabbed the head pulled you right into its mouth.
func bite_grabber(player: Player) -> void:
	_flash_t = 0.05
	_jaw = 1.0
	player.take_damage(attack_damage, head.global_position)
	player.let_go()  # (if a shield stopped it)


## A tentacle slid off its body.
func squirm() -> void:
	_wiggle += 1.5


## Are you hanging on to its tail?
func _ridden() -> bool:
	return is_instance_valid(_player) and _player.is_riding(tail)


## The player's shield stopped the bite.
func blocked(_shield_pos: Vector2) -> void:
	_flash_t = 0.08
	_biting = false
	_rest(blocked_stun)
	_crashed = true


# ---------------------------------------------------------------- holes

func _hide() -> void:
	_enter(State.HIDDEN, poke_wait / tempo())
	_set_out(false)
	_sunk = 0.0
	attack = Attack.NONE
	attacks_done = 0
	_slap_due = angry
	_pokes_left = angry_pokes if angry else pokes


## Eyes light up: it's about to bite out of a hole, or to come out.
func _lurk() -> void:
	if _pokes_left > 0 or _player.is_hidden():
		_pokes_left -= 1
		attack = Attack.POKE
		hole = _poke_hole()
		_enter(State.LURK, poke_warning)  # (short enough: not any faster when angry)
	else:
		attack = Attack.NONE
		hole = _exit_hole()
		_enter(State.LURK, hole_warning / tempo())
	hole.warn(true)


## The one you're sitting in, any you're standing too close to, or else just any hole.
func _poke_hole() -> Hole:
	if _player.hole() in _holes:
		return _player.hole()
	var near := _holes.filter(func(h: Hole) -> bool: return h.global_position.distance_to(_player.global_position) <= poke_range)
	return near.pick_random() if not near.is_empty() else _holes.pick_random()


## One of the few nearest to you, more likely one behind your back. Never the one it
## was in last.
func _exit_hole() -> Hole:
	var at := _player.global_position
	var others := _holes.filter(func(h: Hole) -> bool: return h != hole)
	others.sort_custom(func(a: Hole, b: Hole) -> bool:
		return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	var choices := []
	for h: Hole in others.slice(0, hole_choices):
		choices.append(h)
		if (h.global_position.x - at.x) * _player.facing < 0.0:
			choices.append_array([h, h])
	return choices.pick_random()


func _poke_out() -> void:
	hole.warn(false)
	_poke_dir = hole.way_to(_player.global_position)
	_heading = _poke_dir.angle()
	_trail = PackedVector2Array([hole.global_position, hole.global_position])
	visible = true
	_enter(State.POKE, 0.55)
	if _player.hole() == hole:
		_player.drag_out(attack_damage, hole.global_position)


## Its head shoots out, snaps and slides back in.
func _poke() -> void:
	var reach := smoothstep(0.0, 0.1, _t) if _t < 0.2 else 1.0 - smoothstep(0.2, _length, _t)
	_biting = _t < 0.2
	_trail[0] = hole.global_position + _poke_dir * poke_reach * reach
	if _t >= _length:
		_enter(State.HIDDEN, poke_wait / tempo())
		_set_out(false)
		attack = Attack.NONE


func _emerge() -> void:
	hole.warn(false)
	var at := _player.global_position
	_heading = hole.way_to(at).angle()
	_trail = PackedVector2Array([hole.global_position, hole.global_position])
	visible = true
	_travelled = 0.0
	if at.distance_to(hole.global_position) <= ambush_range:
		attack = Attack.AMBUSH
		attacks_started += 1
	_enter(State.EMERGING)


func _come_out(delta: float) -> void:
	var lunging := attack == Attack.AMBUSH
	var speed := (ambush_speed if lunging else retreat_speed) * tempo()
	_biting = lunging
	if lunging and _travelled > 30.0:
		_turn(_player.global_position - head.global_position, 2.0 * delta)
	if _travelled > 45.0 and not _wall_ahead(speed * delta).is_empty():
		if lunging:
			_rest(ambush_recover)
		else:
			_next()
		return
	_advance(speed * delta)
	_travelled += speed * delta
	if _travelled >= (ambush_distance if lunging else 60.0):
		if lunging:
			_rest(ambush_recover)
		else:
			_next()


## Off to `hole` and into it. True once all of it is inside.
func _leave(step: float) -> bool:
	if _length == 0.0:  # still on the way to the hole
		if _follow(step) or _t > 8.0:
			_length = 1.0
			_sunk = 0.0
	elif _trail[0] != hole.global_position:
		_heading = (hole.global_position - _trail[0]).angle()
		_trail.insert(0, _trail[0].move_toward(hole.global_position, step))
	else:
		_sunk += step
		return _sunk > spacing * (_parts.size() - 0.5)
	return false


func _nearest_hole() -> Hole:
	return nearest_hole_to(head.global_position)


func nearest_hole_to(at: Vector2) -> Hole:
	var best: Hole = null
	for h in _holes:
		if best == null or h.global_position.distance_to(at) < best.global_position.distance_to(at):
			best = h
	return best


# ---------------------------------------------------------------- the slap

## Lies down along the nearest side wall.
func _go_slap() -> void:
	attack = Attack.NONE
	_enter(State.TO_WALL)
	var room := Rect2(_corners[0], _corners[2] - _corners[0])
	var at := head.global_position
	var left := at.x < room.get_center().x
	_slap_side = Vector2.RIGHT if left else Vector2.LEFT
	var x := room.position.x if left else room.end.x
	var length := spacing * _parts.size()
	var way := -1.0 if at.y > room.get_center().y else 1.0
	var y := clampf(at.y, room.position.y, room.end.y)
	_route(Vector2(x, y))
	_path.append(Vector2(x, clampf(y + way * length, room.position.y, room.end.y)))


## Lifts its body off the wall and slams it back.
func _slap() -> void:
	var windup := slap_windup / tempo()
	var before := _slap_lift
	if _t < windup:
		_slap_lift = ease(_t / windup, 0.5) * 46.0
	else:
		_slap_lift = move_toward(_slap_lift, 0.0, 700.0 * get_physics_process_delta_time())
	if before > 0.0 and _slap_lift <= 0.0:
		_shake(12.0)
		_drop_rocks()
	if _t >= _length:
		_slap_lift = 0.0
		_next()


## One right above you, the others spread over the room with room between them.
func _drop_rocks() -> void:
	var from := _corners[0].x
	var width := _corners[2].x - from
	var player_x := clampf(_player.global_position.x, from, from + width)
	var spots: Array[float] = [player_x]
	for i in rock_count - 1:
		var x := from + width * (i + randf_range(0.15, 0.85)) / (rock_count - 1)
		if absf(x - player_x) > 80.0:
			spots.append(x)
	for i in spots.size():
		var rock := ROCK_SCENE.instantiate() as FallingRock
		rock.position = Vector2(spots[i], _corners[0].y - 16.0)
		rock.wait = 0.0 if i == 0 else randf_range(0.0, rock_spread)
		rock.most_rocks = most_rocks
		get_parent().add_child(rock)


# ---------------------------------------------------------------- being hit

func take_damage(damage: int) -> void:
	if not is_out() or _hit_t > 0.0:
		return
	_hit_t = HIT_GAP
	_flash_t = 0.08
	if not is_open():
		damage = maxi(1, roundi(damage * guard))
	health = maxi(0, health - damage)
	health_changed.emit(health, max_health)
	if health <= 0:
		if desperate:
			_die()
		else:
			_give_up()
	elif desperate and not _frantic and health <= max_health * enrage_at:
		_frantic = true
		enraged.emit()
		_shake(8.0)
	elif not angry and health <= max_health * enrage_at:
		angry = true
		_slap_due = true
		attacks_done = 0
		enraged.emit()
		_shake(8.0)
		if state in [State.STALK, State.FEED, State.RECOVER, State.RETREAT] and not _in_wall():
			_go_slap()
	elif state == State.RECOVER:
		_hits_taken += 1
		if _hits_taken >= hits_per_opening:
			_length = minf(_length, _t + STIR_TIME * 0.5)


func _in_wall() -> bool:
	return state in [State.EMERGING, State.POKE] or (state == State.RETREAT and _length > 0.0)


## Beaten. If it's halfway out of a hole it goes back in there, otherwise into the
## nearest one.
func _give_up() -> void:
	var inside := _in_wall()
	if is_instance_valid(_prey):
		_prey.hunted = false
	_enter(State.FLEEING)
	attack = Attack.NONE
	_player.let_go()
	if not inside:
		hole = _nearest_hole()
		_route(hole.mouth())
	_length = 1.0 if inside else 0.0  # (see _leave)
	_shake(10.0)
	_drop_snacks()


## The end, after the rematch: goes to pieces from the tail to the head.
func _die() -> void:
	if is_instance_valid(_prey):
		_prey.hunted = false
	_enter(State.DYING)
	attack = Attack.NONE
	_pieces_left = _parts.size()
	_player.let_go()
	_shake(10.0)
	_drop_snacks()


func _fall_apart() -> void:
	if _t < FLEE_SHOCK + (_parts.size() - _pieces_left) * 0.25:
		return
	if _pieces_left == 0:
		_enter(State.GONE)
		_set_out(false)
		died.emit()
		return
	_pieces_left -= 1
	var part := _parts[_pieces_left]
	Puff.pop(get_parent(), part.global_position, _skin.default_color, 24 if _pieces_left == 0 else 14, Vector2(12, 12))
	_shake(4.0)


func _flee(delta: float) -> void:
	_slap_lift = move_toward(_slap_lift, 0.0, 300.0 * delta)
	if _t < FLEE_SHOCK:
		_wiggle += delta * 40.0
		return
	if _leave(retreat_speed * 1.5 * delta):
		_enter(State.GONE)
		_set_out(false)
		Puff.pop(get_parent(), hole.global_position, _skin.default_color, 26, Vector2(14, 14))
		defeated.emit(hole)


func _drop_snacks() -> void:
	for i in 6:
		var snack := (load(Crawler.SNACK_PATH) as PackedScene).instantiate() as Snack
		snack.ink_value = Crawler.DROPPED_SNACK_INK
		snack.position = head.global_position
		snack.pop_out(Vector2(lerpf(-140.0, 140.0, i / 5.0), randf_range(-150.0, -90.0)))
		get_parent().add_child.call_deferred(snack)


func _bite() -> void:
	_bite_query.transform = bite.global_transform
	for hit in get_world_2d().direct_space_state.intersect_shape(_bite_query, 2):
		if hit["collider"] is Player:
			(hit["collider"] as Player).take_damage(dash_damage if attack == Attack.DASH else attack_damage, head.global_position, self)


## What hurts right now, see Hitbox.
func hitboxes() -> Array[Hitbox]:
	var live: Array[Hitbox] = []
	if _biting:
		live.append(Hitbox.of(bite))
	if touch_hurts():
		for part in _parts:
			if part.out:
				live.append(Hitbox.new(part.shape.shape, _touch_place(part)))
	return live


## Touching it hurts a little further in than it looks.
func _touch_place(part: EelSegment) -> Transform2D:
	return part.shape.global_transform.scaled_local(Vector2(0.85, 0.75))


## Bumping into any part of it. (No attacker: a shield stops it, but doesn't daze it.)
func _touch() -> void:
	for part in _parts:
		if not part.out:
			continue
		_touch_query.shape = part.shape.shape
		_touch_query.transform = _touch_place(part)
		if not get_world_2d().direct_space_state.intersect_shape(_touch_query, 1).is_empty():
			_player.take_damage(touch_damage, part.global_position)
			return


## Sends rocks flying that it swims into.
func _kick_rocks() -> void:
	if not is_out() or state in [State.RECOVER, State.WINDUP]:
		return
	for part in _parts:
		if not part.out or part.velocity.length() < 60.0:
			continue
		_kick_query.shape = part.shape.shape
		_kick_query.transform = part.shape.global_transform
		for hit in get_world_2d().direct_space_state.intersect_shape(_kick_query, 4):
			if hit["collider"] is Rock:
				var rock := hit["collider"] as Rock
				var away := (rock.global_position - part.global_position).normalized()
				var push := part.velocity.lerp(away * part.velocity.length(), 0.35) * kick_power
				rock.kick(push.limit_length(520.0) + Vector2(0.0, -110.0))


# ---------------------------------------------------------------- moving

## Which cells it can swim through. Ones next to a surface are a little cheaper, so
## it likes to follow walls, floors and blocks.
func _build_grid(terrain: Terrain) -> void:
	var tile := Vector2(terrain.tile_set.tile_size)
	var cells := terrain.get_used_rect()
	_grid.region = cells
	_grid.cell_size = tile
	_grid.offset = tile * 0.5 + terrain.global_position
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for cell in terrain.get_used_cells():
		var data := terrain.get_cell_tile_data(cell)
		if data != null and data.get_custom_data(Terrain.KIND_DATA) in ["solid", "slick"]:
			_grid.set_point_solid(cell)
	var room := Rect2i()
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			var cell := Vector2i(x, y)
			if _grid.is_point_solid(cell):
				continue
			room = Rect2i(cell, Vector2i.ONE) if not room.has_area() else room.merge(Rect2i(cell, Vector2i.ONE))
			var hugging := false
			for side: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				hugging = hugging or not cells.has_point(cell + side) or _grid.is_point_solid(cell + side)
			_grid.set_point_weight_scale(cell, 1.0 if hugging else 1.3)
	var last := room.end - Vector2i.ONE
	for cell: Vector2i in [room.position, Vector2i(last.x, room.position.y), last, Vector2i(room.position.x, last.y)]:
		_corners.append(_grid.get_point_position(cell))


func _cell_at(pos: Vector2) -> Vector2i:
	var cell := Vector2i(((pos - _grid.offset) / _grid.cell_size).round())
	var last := _grid.region.end - Vector2i.ONE
	cell = cell.clamp(_grid.region.position, last)
	if not _grid.is_point_solid(cell):
		return cell
	for reach in range(1, 6):
		var best := cell
		var closest := INF
		for y in range(-reach, reach + 1):
			for x in range(-reach, reach + 1):
				var near := (cell + Vector2i(x, y)).clamp(_grid.region.position, last)
				var d := _grid.get_point_position(near).distance_to(pos)
				if not _grid.is_point_solid(near) and d < closest:
					closest = d
					best = near
		if closest < INF:
			return best
	return cell


func _route(to: Vector2) -> void:
	_path = _grid.get_point_path(_cell_at(head.global_position), _cell_at(to))
	if _path.size() > 1:
		_path.remove_at(0)  # that's where it is already


## Swims along its path. True once it's there.
func _follow(step: float) -> bool:
	while not _path.is_empty() and head.global_position.distance_to(_path[0]) < 20.0:
		_path.remove_at(0)
	if _path.is_empty():
		return true
	var to := _path[0] - head.global_position
	_turn(to, turn_speed * tempo() * get_physics_process_delta_time())
	# Slows down in tight turns, so it doesn't circle around where it's going
	_advance(step * lerpf(0.35, 1.0, clampf(cos(aim().angle_to(to)), 0.0, 1.0)))
	return false


func _turn(to: Vector2, most: float) -> void:
	_heading += clampf(aim().angle_to(to), -most, most)


func _advance(step: float) -> void:
	_trail.insert(0, _trail[0] + aim() * step)
	# Forget what's further back than the tail
	var length := 0.0
	for i in range(1, _trail.size()):
		length += _trail[i].distance_to(_trail[i - 1])
		if length > spacing * _parts.size() + 40.0:
			_trail.resize(i + 1)
			break


## The surface the head would bump into within `step`, if any. Checks its whole
## width, so it doesn't cut through the corner of a block.
func _wall_ahead(step: float) -> Dictionary:
	for side: float in [0.0, -0.75, 0.75]:
		_ray.from = _trail[0]
		_ray.to = _trail[0] + aim() * (RADIUS + step) + aim().orthogonal() * RADIUS * side
		var hit := get_world_2d().direct_space_state.intersect_ray(_ray)
		# (off to the side only counts if we're heading into it, not along it)
		if not hit.is_empty() and (side == 0.0 or (hit["normal"] as Vector2).dot(aim()) < -HEAD_ON):
			return hit
	return {}


func _sees(pos: Vector2) -> bool:
	return _clear(head.global_position, pos)


## Room for its whole width on the way there?
func _fits_through(to: Vector2) -> bool:
	var from := head.global_position
	var side := (to - from).normalized().orthogonal() * RADIUS
	var near := to - (to - from).normalized() * RADIUS  # (you may well stand against something)
	return _clear(from + side, near + side * 0.6) and _clear(from - side, near - side * 0.6)


func _clear(from: Vector2, to: Vector2) -> bool:
	_ray.from = from
	_ray.to = to
	return get_world_2d().direct_space_state.intersect_ray(_ray).is_empty()


## The point `distance` back along the path the head took.
func _on_trail(distance: float) -> Vector2:
	for i in range(1, _trail.size()):
		var step := _trail[i].distance_to(_trail[i - 1])
		if distance <= step and step > 0.0:
			return _trail[i - 1].lerp(_trail[i], distance / step)
		distance -= step
	return _trail[-1]


func _place(delta: float) -> void:
	if _trail.is_empty() or state in [State.ASLEEP, State.HIDDEN, State.LURK, State.GONE]:
		return
	var length := 0.0  # what isn't still inside the hole it's coming out of
	for i in range(1, _trail.size()):
		length += _trail[i].distance_to(_trail[i - 1])
	var coiled := 0.0
	if state == State.WINDUP:
		coiled = ease(minf(_t / (_length * 0.6), 1.0), 0.4) * (1.0 if attack == Attack.DASH else 0.6)
	_pull = lerpf(_pull, coiled, minf(1.0, (40.0 if state == State.STRIKE else 14.0) * delta))
	for i in _parts.size():
		var part := _parts[i]
		var back := i * spacing * (1.0 - 0.24 * _pull) + _pull * 18.0
		var at := _on_trail(maxf(0.0, back - _sunk))
		if i > 0:
			at += _slap_side * _slap_lift * i / (_parts.size() - 1.0)
		var inside := back < _sunk or back > length + 1.0 or (state == State.DYING and i >= _pieces_left)
		if part.out == inside:
			part.set_out(not inside)
			part.velocity = Vector2.ZERO
		elif delta > 0.0:
			part.velocity = (at - part.global_position) / delta
		if state in [State.FLEEING, State.DYING, State.RESTING]:
			part.set_solid(false)  # leave it alone
		# Grows as it comes out of the dark
		part.visual.scale.x = clampf(minf(back - _sunk, length - back) / 22.0 + 0.55, 0.55, 1.0) if back > 0.0 else 1.0
		part.global_position = at
	head.global_rotation = _heading
	for i in range(1, _parts.size()):
		_parts[i].global_rotation = (_parts[i - 1].global_position - _parts[i].global_position).angle()


func _set_out(out: bool) -> void:
	visible = out
	for part in _parts:
		part.set_out(out)


func _shake(amount: float) -> void:
	if is_instance_valid(_player):
		_player.shake(amount)


# ---------------------------------------------------------------- looks

func _animate(delta: float) -> void:
	var left := _length - _t
	var telling := state == State.WINDUP and is_locked()
	# Jaws: open wide in the windup, slam shut on the bite
	var open := 0.12 + 0.08 * sin(_wiggle * 0.5)
	if state == State.WINDUP:
		open = lerpf(0.2, 1.0, minf(_t / (_length * 0.5), 1.0)) if attack == Attack.SNAP else 0.35
	elif _biting:
		open = 0.8 if attack not in [Attack.SNAP, Attack.POKE] or _t < 0.09 else 0.0
	elif state == State.POKE or (state == State.EMERGING and attack == Attack.AMBUSH):
		open = 1.0
	elif state == State.FEED:
		open = 0.75
	elif state == State.RECOVER and _fed_t > -chew_time and attack == Attack.NONE:
		open = 0.35 + 0.35 * sin(_t * 22.0)  # chewing
	elif _crashed or state in [State.FLEEING, State.DYING]:
		open = 0.5
	_jaw = lerpf(_jaw, open, minf(1.0, 25.0 * delta))
	_jaw_top.rotation = -_jaw * 0.6
	_jaw_bottom.rotation = _jaw * 0.75
	bite.disabled = not _biting

	# About to get going again after an opening: shakes itself awake
	var stirring := state == State.RECOVER and left < STIR_TIME
	_wiggle += delta * (30.0 if stirring else 9.0 if state in [State.STALK, State.FEED, State.RETREAT, State.TO_WALL] else 3.0) * tempo()
	var tint := ANGRY_TINT if angry else Color.WHITE
	if state == State.RECOVER and not stirring:
		tint = tint * Color(0.65, 0.65, 1.3)  # worn out, safe to touch
	if state == State.FLEEING:
		tint = Color(0.8, 0.8, 0.9)
	if _fed_t > 0.0:
		tint = FED_COLOR
	if _flash_t > 0.0 or ((state == State.DYING or state == State.FLEEING and _t < FLEE_SHOCK) and fmod(_t, 0.16) < 0.08):
		tint = Color(3, 3, 3)
	var points := PackedVector2Array()
	for i in _parts.size():
		var visual := _parts[i].visual
		visual.position.y = sin(_wiggle - i * 1.3) * 3.0 if i > 0 else 0.0
		if _crashed and i == 0:
			visual.position = Vector2(sin(_t * 30.0) * 2.0, 0.0)
		visual.modulate = tint
		visual.scale.y = -1.0 if cos(_parts[i].global_rotation) < -0.05 else 1.0  # never upside down
		if _parts[i].visible:
			points.append(_skin.to_local(visual.global_position))
	if not _trail.is_empty() and not points.is_empty() and state != State.DYING and not (head.out and tail.out):
		# The rest is inside the hole
		if head.out:
			points.append(_skin.to_local(_trail[-1]))
		else:
			points.insert(0, _skin.to_local(_trail[0]))
	if points.size() > 1:
		points[0] = points[0] + aim() * (4.0 if head.out else 0.0)
	_skin.points = points
	_skin.modulate = tint

	_glint.visible = telling
	if telling:
		var t := 1.0 - left / _lock_time()
		_glint.global_position = head.global_position + aim() * 30.0
		_glint.rotation = t * 1.2
		_glint.scale = Vector2.ONE * sin(minf(t * 1.3, 1.0) * PI * 0.75) * 1.3
	_line.visible = state == State.WINDUP and attack == Attack.DASH and not angry
	if _line.visible:
		_ray.from = head.global_position
		_ray.to = head.global_position + aim() * dash_distance
		var wall := get_world_2d().direct_space_state.intersect_ray(_ray)
		_line.points = PackedVector2Array([head.global_position + aim() * 39.0, wall["position"] if not wall.is_empty() else _ray.to])
		_line.default_color = LOCKED_COLOR if telling else LINE_COLOR
		_line.width = 3.0 if telling else 2.0
