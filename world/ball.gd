class_name Ball
extends Pebble
## The ball for pebble ball (see Court): a pebble that's wrapped up so well that it bounces,
## and never breaks or hurts anybody. You throw it like anything heavy: hold the button for
## more. Keep holding it as you catch the ball, and you're winding up already. It knows who has
## it, and from where it was thrown.
## You can take it from Pia, and she from you, once whoever has it had it for a moment (GRIP).

signal picked_up(by: Node2D)
signal thrown(by: Node2D)

const GROUP := &"balls"
const SIZE := 9.0  # matches the circle in ball.tscn
const THROW := 0.85  # how fast it flies at most, as a share of what a pebble would without its boost
const LIGHT := 0.5  # sinks a bit faster than a pebble...
const SMOOTH := 1.0  # ...and the water slows it less, so it flies in a nice arc
const BOUNCE := 0.7
const GRIP := 0.1  # seconds nobody can take it from you, right after you caught it
const SLIPS_AFTER_THROW := 0.15  # seconds: you can't pluck a throw right out of the other one's hands. Your own you can have back at once, and a dribble anybody can
const ARM_SPEED := 3.0  # your arms are this much faster when they go for a loose ball
const PAT := 320.0  # a dribble: this fast down onto the floor, so it comes back up to your hands
const PAT_AHEAD := 1.12  # and so much faster than you're going, because the floor slows it
const BACK_UP := 100.0  # it's slower than this on its way up again: time to catch it
const SLIPS_AFTER_KNOCK := 0.5  # nobody can have it right after it was knocked loose
const OPEN_COLOR := Color(1.7, 1.5, 1.1)
const SPENT_COLOR := Color(0.6, 0.6, 0.65)  # your time was up: not before it has been on the floor

var holder: Node2D  ## who has it: the octopus, Pia, or nobody
var is_open := false  ## Pia has it, but you could take it
var held_for := 0.0  ## seconds, moving or not
var time_left := 0.0  ## until whoever has it loses it (see Court.HOLD_TIME)
var bounced := false  ## it has been on the floor since somebody last had it
var patted := false  ## somebody is dribbling
var dead := false  ## somebody has just scored: nobody can have it
var spent_by: Node2D  ## their time was up: they can't have it before it has been on the floor
var kept_for: Node2D  ## only they may pick it up right now
var thrown_from := Vector2.ZERO
var thrown_by: Node2D
var since_throw := 0.0
var _slips_t := 0.0  # nobody can pick it up yet

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	super()
	add_to_group(GROUP)
	gravity_scale = LIGHT
	linear_damp = SMOOTH
	collision_mask |= Player.LAYER_COURT
	physics_material_override.bounce = BOUNCE
	physics_material_override.friction = 0.4


func _physics_process(delta: float) -> void:
	super(delta)
	since_throw += delta
	held_for += delta
	_slips_t -= delta
	_visual.modulate = OPEN_COLOR if is_open else SPENT_COLOR if spent_by is Player else Color.WHITE


# ---------------------------------------------------------------- who has it

## Out of reach for your tentacles?
func is_held() -> bool:
	return (_held and not is_open) or not is_free_for(get_tree().get_first_node_in_group("player") as Player)


## May they pick it up, as far as the rules go?
func is_free_for(who: Node2D) -> bool:
	return not dead and _slips_t <= 0.0 and who != spent_by and kept_for in [null, who] and (who == thrown_by or patted or since_throw >= SLIPS_AFTER_THROW)


## Your tentacle has it.
func grab() -> void:
	super()
	_held_t = Water.TUG_TIME  # (no tug first: it comes right along)
	_now_with(get_tree().get_first_node_in_group("player") as Player)


## Somebody else has it, out of whoever's arms it was in.
func give_to(who: Node2D) -> void:
	_out_of_your_arms()
	super.grab()
	_now_with(who)


func _now_with(who: Node2D) -> void:
	holder = who
	is_open = false
	held_for = 0.0
	kept_for = null
	picked_up.emit(who)


## Knocked out of whoever's arms it's in.
func knock_loose(velocity: Vector2) -> void:
	_out_of_your_arms()
	_leave(velocity)
	_slips_t = SLIPS_AFTER_KNOCK


func _out_of_your_arms() -> void:
	var player := holder as Player
	if player != null:
		for arm in player.carrying.arms_on(self):
			player.carrying.free_arm(arm)


## You let go of it.
func release_hold() -> void:
	super()
	holder = null
	bounced = false


func throw(velocity: Vector2, by: Node2D = null) -> void:
	thrown_from = holder.global_position if holder != null else global_position
	thrown_by = holder
	since_throw = 0.0
	_leave(velocity, by)
	thrown.emit(thrown_by)


func _leave(velocity: Vector2, by: Node2D = null) -> void:
	holder = null
	is_open = false
	bounced = false
	patted = false
	super.throw(velocity, by)


## Your slash. As long as Pia holds on tight, that does nothing.
func slash_hit(launch_velocity: Vector2) -> void:
	if not is_held():
		thrown_from = global_position
		thrown_by = get_tree().get_first_node_in_group("player") as Player
		since_throw = 0.0
		_leave(launch_velocity)


# ---------------------------------------------------------------- not like other pebbles

func shatter() -> void:
	pass


func hitboxes() -> Array[Hitbox]:
	return []


func half_size() -> Vector2:
	return Vector2(SIZE, SIZE)


func drawn_rect(_side := 0) -> Rect2:
	return Rect2(-SIZE, -SIZE, SIZE * 2.0, SIZE * 2.0)


func throw_speed_mult() -> float:
	return THROW


func throw_charge_time() -> float:
	return 0.36


## There's no time to press again (see Court.HOLD_TIME).
func charges_when_caught() -> bool:
	return true


## Nobody has it: then your arm finds it wherever it is around you, and quickly. Taking it from
## Pia needs aiming, like everything else.
func is_loose() -> bool:
	return holder == null


func arm_speed_mult() -> float:
	return ARM_SPEED if is_loose() else 1.0


## Dribbles: down onto the floor. Until it's back in their arms, the other one can get it.
func pat_down(velocity: Vector2) -> void:
	throw(velocity)
	patted = true


## Down onto the floor and up again, for somebody who's going this fast.
static func pat(going: float, way: float) -> Vector2:
	return Vector2(going * PAT_AHEAD + way * 20.0, PAT)


## It has been down and is up again.
func is_back_up() -> bool:
	return holder == null and bounced and linear_velocity.y > -BACK_UP


func _integrate_forces(body: PhysicsDirectBodyState2D) -> void:
	for i in body.get_contact_count():
		var floor_there := body.get_contact_collider_object(i) as CollisionObject2D
		if body.get_contact_local_normal(i).y < -0.7 and (floor_there == null or floor_there.collision_layer & Player.LAYER_COURT == 0):
			if holder == null:
				bounced = true
				spent_by = null


## Held for too long: it slips away, a little up and to the front.
func slip_away(way: float) -> void:
	knock_loose(Vector2(way * 70.0, -170.0))


# ---------------------------------------------------------------- how it flies

static func _pull() -> float:
	return ProjectSettings.get_setting("physics/2d/default_gravity") * LIGHT


static func _slowing() -> float:
	return ProjectSettings.get_setting("physics/2d/default_linear_damp") + SMOOTH


## How fast it flies a frame later.
static func slowed(velocity: Vector2) -> Vector2:
	return velocity * (1.0 - _slowing() / 60.0) + Vector2(0, _pull() / 60.0)


## Where it goes, frame by frame, if nothing's in the way.
static func path(from: Vector2, velocity: Vector2, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var step := 1.0 / 60.0
	for i in steps:
		velocity = slowed(velocity)
		from += velocity * step
		out.append(from)
	return out


## How to throw it so that it's there after so many seconds.
static func launch(from: Vector2, to: Vector2, time: float) -> Vector2:
	var pull := Vector2(0, _pull())
	var slowing := _slowing()
	return (to - from - pull * time / slowing) * slowing / (1.0 - exp(-slowing * time)) + pull / slowing


## How to throw it so that it drops in there from above.
static func lob(from: Vector2, to: Vector2) -> Vector2:
	var out := Vector2.ZERO
	for i in range(30, 150):
		var time := i / 60.0
		var left := exp(-_slowing() * time)  # share of its speed it still has by then
		out = launch(from, to, time)
		if out.y * left + _pull() / _slowing() * (1.0 - left) > 170.0:
			break
	return out
