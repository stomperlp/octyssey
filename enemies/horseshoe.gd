class_name Horseshoe
extends Creature
## Horseshoe crab: a walking shield. Hits on its shell hardly do anything. When it sees you it
## ducks, lifts its tail, and plows toward you.
## Answer: get it on its back, then hit the soft side. A tentacle flips it, and so does
## a boulder, or running into a wall. It takes two bare arms to pick it up.

const TURNS_OVER := 10  # damage: a hit this hard gets through and flips it (a boulder)
const CLANG := Color(0.75, 0.8, 0.85)

@export var plow_speed := 235.0
@export var plow_time := 1.3
@export var tell_time := 0.65  ## tail up, before it comes
@export var rest_time := 1.3  ## before it does that again
@export var flip_time := 2.6  ## how long it lies on its back
@export var notice := Vector2(260, 60)
@export var shell_damage := 1  ## what a hit on the shell still does

var _tell_t := 0.0
var _plow_t := 0.0
var _rest_t := 0.0
var _flip_t := 0.0
var _look_t := 0.0

@onready var _tail: Node2D = $Visual/Tail
@onready var _legs: Node2D = $Visual/Legs


func is_flipped() -> bool:
	return _flip_t > 0.0


func flip() -> void:
	_tell_t = 0.0
	_plow_t = 0.0
	_rest_t = rest_time
	if not is_flipped() and not _held:
		velocity.y = -130.0
	_flip_t = flip_time


func _think(delta: float) -> void:
	if _held:
		return
	if _flip_t > 0.0:
		_flip_t -= delta
		return
	_rest_t -= delta
	if _knock_t > 0.0 or _thrown:
		_tell_t = 0.0
		_plow_t = 0.0
	elif _tell_t > 0.0:
		_tell_t -= delta
		if _tell_t <= 0.0:
			_plow_t = plow_time
	elif _plow_t > 0.0:
		_plow_t -= delta
		_rest_t = rest_time


func _walk_speed() -> float:
	if is_flipped() or _tell_t > 0.0:
		return 0.0
	if _plow_t > 0.0:
		if _wall_ahead():
			_player.shake(3.0)
			flip()
			return 0.0
		if not _floor_ahead() or _hazard_ahead():
			_plow_t = 0.0
			return 0.0
		return plow_speed
	if is_on_floor() and _rest_t <= 0.0 and _player_within(notice):
		_dir = _player_side()
		_tell_t = tell_time
		return 0.0
	return super()


func take_hit(damage: int, dir: Vector2) -> void:
	if is_flipped() or _held:
		super(damage, dir)
		return
	if damage >= TURNS_OVER:
		super(damage, dir)
		if not is_queued_for_deletion():
			flip()
		return
	var going := velocity
	var knocked := _knock_t
	super(mini(damage, shell_damage), dir)
	if is_queued_for_deletion():
		return
	velocity = going  # it doesn't budge
	_knock_t = knocked
	Puff.pop(get_parent(), global_position - dir * _half.x, CLANG, 5, Vector2(6, 6))


## Any tentacle on it turns it over.
func set_arms(count: int) -> void:
	if count > arms_on:
		flip()
	super(count)


func _touch_hurts() -> bool:
	return super() and not is_flipped()


func _animate(delta: float) -> void:
	_look_t += delta * (26.0 if is_flipped() or _plow_t > 0.0 else 9.0)
	var ease_rate := 1.0 - exp(-16.0 * delta)
	visual.scale.x = _dir
	visual.rotation = lerp_angle(visual.rotation, PI * 0.98 if is_flipped() or _held else 0.0, ease_rate)
	visual.position.y = lerpf(visual.position.y, 4.0 if _tell_t > 0.0 else 0.0, ease_rate)
	_tail.rotation = lerp_angle(_tail.rotation, 1.0 + sin(_tell_t * 50.0) * 0.12 if _tell_t > 0.0 else 0.0, ease_rate)
	var i := 0
	for leg: Node2D in _legs.get_children():
		i += 1
		leg.rotation = sin(_look_t + i * 1.4) * (0.55 if is_flipped() else 0.3)
