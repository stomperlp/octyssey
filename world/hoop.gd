@tool
class_name Hoop
extends Area2D
## A ring to throw pebbles and rocks through. It lights up when one goes through, from
## either side; carrying one through doesn't count.
##   - To open the way: when all hoops with the same `opens` are lit, every Barrier of
##     that name opens.
##   - For a game: connect to `scored`, `timed_out` and wake() them when it's their turn
##     (see HoopRoom).
## Unturned, you throw through it sideways. Turn it for diagonal and upward throws.
## To give it a look, put a texture on the Art node: the plain ring disappears.

signal scored(rock: Pebble)
signal timed_out

## Special ones, for a game (see HoopRoom).
enum Kind { PLAIN, GREEN, RED }

const OPENING := 28.0  # from the middle to the rim, at size 1; matches hoop.tscn
const DIM := Color(0.75, 0.65, 0.85)
const LIT := Color(1.5, 1.2, 0.6)
const LAST_MOMENTS := 1.0  # it flickers this long before it goes out
const FADE_TIME := 0.25
const CLOCK_COLOR := Color(0.6, 0.85, 1.0, 0.55)
const CLOCK_LATE := Color(1.0, 0.45, 0.4, 0.9)
const CLOCK_MORE := Color(0.6, 1.0, 0.6, 0.9)
const LOOKS := {Kind.PLAIN: DIM, Kind.GREEN: Color(0.4, 1.4, 0.55), Kind.RED: Color(1.6, 0.38, 0.38)}
const SIZES := {Kind.PLAIN: 1.0, Kind.GREEN: 0.7, Kind.RED: 1.5}  # next to a plain one

@export var size := 1.0:
	set(value):
		size = value
		if Engine.is_editor_hint() and is_node_ready():
			_visual.scale = Vector2.ONE * size
@export var time_limit := 0.0  ## it closes this many seconds after waking up; 0: never
@export var awake := true  ## asleep it isn't there, until wake()

@export_group("Movement")
@export var move_by := Vector2.ZERO  ## drifts this far from where it's placed, and back
@export var circle := 0.0  ## goes round in a circle with this radius
@export var move_time := 2.0  ## seconds one way, or half around
@export var turn_speed := 0.0  ## degrees per second

@export_group("Opening the way")
@export var opens := &""  ## name of the Barrier
@export var lit_time := 0.0  ## goes out again after this many seconds; 0: stays lit

var kind := Kind.PLAIN
var number := 0  # the how-many-th of a game it is; 0: doesn't count
var lit := false
var time_left := 0.0
var way := {}  # one throw that gets it, if HoopMaker made it: from, aim and lift
var _lit_t := 0.0
var _move_t := 0.0
var _flash := 0.0
var _scare := 0.0  # the clock turns red for a moment
var _cheer := 0.0  # or green
var _seen := {}  # rock near us -> where it was a moment ago
var _fade: Tween

@onready var _home := position
@onready var _start_rotation := rotation
@onready var _visual: Node2D = $Visual


func _ready() -> void:
	if Engine.is_editor_hint():
		size = size  # (so you see how big it is)
		set_process(false)
		set_physics_process(false)
		return
	add_to_group("hoops")
	collision_layer = 0
	collision_mask = Player.LAYER_PROPS
	scale = Vector2.ONE * size
	body_exited.connect(func(body: Node2D) -> void: _seen.erase(body))
	if ($Visual/Art as Sprite2D).texture != null:
		$Visual/Back.visible = false
		$Visual/Front.visible = false
	_visual.modulate = LOOKS[kind]
	visible = awake
	time_left = time_limit


## Its turn: it appears and the clock starts.
func wake() -> void:
	awake = true
	lit = false
	time_left = time_limit
	_move_t = 0.0
	position = _home
	rotation = _start_rotation
	_seen.clear()
	_flash = 1.0
	_visual.modulate = LOOKS[kind]
	visible = true
	_fade_to(1.0)


## A miss: the clock jumps ahead.
func lose_time(seconds: float) -> void:
	time_left -= seconds
	_scare = 1.0


## The clock goes back, at most to the start.
func gain_time(seconds: float) -> void:
	time_left = minf(time_left + seconds, time_limit)
	_cheer = 1.0


## Done with it: it fades away.
func sleep() -> void:
	awake = false
	_fade_to(0.0)


func _fade_to(alpha: float) -> void:
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	if alpha > 0.0:
		modulate.a = 0.0
	_fade.tween_property(self, "modulate:a", alpha, FADE_TIME)
	if alpha == 0.0:
		_fade.tween_callback(hide)


func _physics_process(delta: float) -> void:
	if not awake:
		return
	_move_t += delta
	position = _home + drift(_move_t)
	rotation = _start_rotation + deg_to_rad(turn_speed) * _move_t
	if lit and lit_time > 0.0:
		_lit_t -= delta
		if _lit_t <= 0.0:
			lit = false
			get_tree().call_group("barriers", "look_at_hoops")
	for body in get_overlapping_bodies():
		if body is Pebble:
			_watch(body as Pebble)
	if awake and time_limit > 0.0:
		time_left -= delta
		queue_redraw()
		if time_left <= 0.0:
			sleep()
			timed_out.emit()


## Where it's placed. It moves around from there.
func home() -> Vector2:
	return _home


## How far it is from where it's placed, this many seconds after it woke up.
func drift(seconds: float) -> Vector2:
	var phase := PI * seconds / move_time
	return move_by * (0.5 - 0.5 * cos(phase)) + Vector2(cos(phase) - 1.0, sin(phase)) * circle


## From one point to another, both as seen from a hoop: is that through the ring, inside
## the rim?
static func goes_through(before: Vector2, now: Vector2) -> bool:
	return (before.x < 0.0) != (now.x < 0.0) and absf(before.lerp(now, before.x / (before.x - now.x)).y) < OPENING


func _process(delta: float) -> void:
	_flash = move_toward(_flash, 0.0, delta * 3.0)
	_scare = move_toward(_scare, 0.0, delta * 2.0)
	_cheer = move_toward(_cheer, 0.0, delta * 2.0)
	_visual.scale = Vector2.ONE * (1.0 + 0.25 * _flash)
	var going_out := lit and lit_time > 0.0 and _lit_t < LAST_MOMENTS and fmod(_lit_t, 0.2) < 0.1
	_visual.modulate = _visual.modulate.lerp(LIT if lit and not going_out else LOOKS[kind], minf(1.0, 14.0 * delta))


## How much time is left.
func _draw() -> void:
	if time_limit > 0.0:
		var share := clampf(time_left / time_limit, 0.0, 1.0)
		draw_set_transform(Vector2.ZERO, -rotation)
		draw_arc(Vector2.ZERO, OPENING + 16.0, -PI * 0.5, -PI * 0.5 + TAU * share, 40, CLOCK_COLOR.lerp(CLOCK_LATE, 1.0 if share < 0.3 else _scare).lerp(CLOCK_MORE, _cheer), 3.0 + 4.0 * maxf(_scare, _cheer))


## Did it go through since last time?
func _watch(rock: Pebble) -> void:
	var now := to_local(rock.global_position)
	var before: Vector2 = _seen.get(rock, now)
	_seen[rock] = now
	if awake and not rock.is_held() and goes_through(before, now):
		_light_up(rock)


func _light_up(rock: Pebble) -> void:
	_flash = 1.0
	_lit_t = lit_time
	Puff.pop(get_parent(), global_position, LIT, 14, Vector2(10, 10))
	if not lit:
		lit = true
		get_tree().call_group("barriers", "look_at_hoops")
	scored.emit(rock)


## The way is open: no going out any more.
func stay_lit() -> void:
	lit_time = 0.0


# ---------------------------------------------------------------- in the editor

## The yellow triangle in the Scene panel. (One that's asleep belongs to a game, like in HoopRoom.)
func _get_configuration_warnings() -> PackedStringArray:
	if opens == &"":
		return ["Nothing happens when it lights up: set `opens` to the id of a Barrier."] if awake else []
	if owner == null or owner.find_children("*", "Barrier").any(func(b: Node) -> bool: return b.get("id") == opens):
		return []
	return ["There's no Barrier with the id \"%s\" in this room." % opens]
