class_name Ball
extends Pebble
## The ball for pebble ball (see Court): a pebble that's wrapped up so well that it bounces,
## and never breaks or hurts anybody. You carry and throw it like any other. It knows who has
## it, and from where it was thrown.
## While Pia carries it, your tentacles slip off. Only when she lifts it to throw is it open.

signal picked_up(by: Node2D)

const SIZE := 9.0  # matches the circle in ball.tscn
const LIGHT := 0.5  # sinks a bit faster than a pebble...
const SMOOTH := 1.0  # ...and the water slows it less, so it flies in a nice arc
const SLIPS_AFTER_THROW := 0.35  # seconds: you can't pluck Pia's throw out of the air right in front of her
const SLIPS_AFTER_KNOCK := 0.5  # nobody can have it right after it was knocked loose
const OPEN_COLOR := Color(1.7, 1.5, 1.1)

var holder: Node2D  ## who has it: the octopus, Pia, or nobody
var is_open := false  ## Pia has it, but you could take it
var kept_for: Node2D  ## only they may pick it up right now
var thrown_from := Vector2.ZERO
var thrown_by: Node2D
var since_throw := 0.0
var _slips_t := 0.0  # nobody can pick it up yet

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	super()
	gravity_scale = LIGHT
	linear_damp = SMOOTH
	collision_mask |= Player.LAYER_COURT
	physics_material_override.bounce = 0.7
	physics_material_override.friction = 0.4


func _physics_process(delta: float) -> void:
	super(delta)
	since_throw += delta
	_slips_t -= delta
	_visual.modulate = OPEN_COLOR if is_open else Color.WHITE


# ---------------------------------------------------------------- who has it

## Out of reach for your tentacles?
func is_held() -> bool:
	return (_held and not is_open) or not is_free_for(get_tree().get_first_node_in_group("player") as Player)


## May they pick it up, as far as the rules go?
func is_free_for(who: Node2D) -> bool:
	return _slips_t <= 0.0 and kept_for in [null, who]


## Your tentacle has it.
func grab() -> void:
	super()
	_now_with(get_tree().get_first_node_in_group("player") as Player)


## Somebody else has it, out of whoever's arms it was in.
func give_to(who: Node2D) -> void:
	_out_of_your_arms()
	super.grab()
	_now_with(who)


func _now_with(who: Node2D) -> void:
	holder = who
	is_open = false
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


func throw(velocity: Vector2, by: Node2D = null) -> void:
	thrown_from = holder.global_position if holder != null else global_position
	thrown_by = holder
	since_throw = 0.0
	if thrown_by is not Player:
		_slips_t = SLIPS_AFTER_THROW
	_leave(velocity, by)


func _leave(velocity: Vector2, by: Node2D = null) -> void:
	holder = null
	is_open = false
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
	return 0.95


# ---------------------------------------------------------------- how it flies

static func _pull() -> float:
	return ProjectSettings.get_setting("physics/2d/default_gravity") * LIGHT


static func _slowing() -> float:
	return ProjectSettings.get_setting("physics/2d/default_linear_damp") + SMOOTH


## Where it goes, frame by frame, if nothing's in the way.
static func path(from: Vector2, velocity: Vector2, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var step := 1.0 / 60.0
	for i in steps:
		velocity = velocity * (1.0 - _slowing() * step) + Vector2(0, _pull() * step)
		from += velocity * step
		out.append(from)
	return out


## How to throw it so that it drops in there from above.
static func lob(from: Vector2, to: Vector2) -> Vector2:
	var pull := Vector2(0, _pull())
	var slowing := _slowing()
	var launch := Vector2.ZERO
	for i in range(30, 150):
		var time := i / 60.0
		var left := exp(-slowing * time)  # share of its speed it still has by then
		launch = (to - from - pull * time / slowing) * slowing / (1.0 - left) + pull / slowing
		if launch.y * left + pull.y / slowing * (1.0 - left) > 170.0:
			break
	return launch
