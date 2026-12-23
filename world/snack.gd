class_name Snack
extends StaticBody2D
## A little background critter (plankton cluster). Harmless and not solid:
## snatch it with the tentacle (a tap is enough) and eat it for a bit of ink.
## Grows back after a while. Place snack.tscn in a level (the script alone has
## no shape or visuals).
## Dead enemies drop some too (pop_out): those sink to the floor and don't
## grow back.

const DROP_LIFETIME := 15.0
const SWAY := 45.0

@export var icon: Texture2D  ## shown in the hotbar when grabbed; empty = drawn from its shapes
@export var ink_value := 15.0  ## how much ink it gives
@export var heal_value := 0  ## how many hearts it gives back
@export var respawn_time := 12.0  ## seconds until there's a new one

var hold_point := Vector2.ZERO
var _held := false
var _home := Vector2.ZERO
var _bob := 0.0
var _dropped := false
var _held_t := 0.0
var _drift := Vector2.ZERO  # its speed when nobody holds it
var _age := 0.0

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	collision_layer = Player.LAYER_SNACKS
	collision_mask = Player.LAYER_WORLD | Player.LAYER_ONEWAY | Player.LAYER_SLICK if _dropped else 0
	add_to_group(Water.ADRIFT)
	_home = position
	_bob = randf() * TAU


func _physics_process(delta: float) -> void:
	if _held:
		_held_t += delta
		global_position += Water.reel(hold_point - global_position, _held_t, delta)
	else:
		_drift += Current.at(global_position) * Water.DRIFT_DRAG * delta
		if _dropped:
			_update_dropped(delta)
		elif _drift != Vector2.ZERO or position != _home:
			_drift_home(delta)
		_bob += delta * 2.0
		_visual.position.y = sin(_bob) * 2.0


## Call before adding it to the level: fly out of a dead enemy at this speed.
func pop_out(velocity: Vector2) -> void:
	_dropped = true
	_drift = velocity


func _update_dropped(delta: float) -> void:
	_age += delta
	if _age > DROP_LIFETIME:
		queue_free()
		return
	visible = _age < DROP_LIFETIME - 3.0 or fmod(_age, 0.25) < 0.15  # blinks before it's gone
	# Sinks slowly, swaying from side to side
	_drift.x = Water.ease_to(_drift.x, 0.0, Water.DRIFT_DRAG, delta) + sin(_bob * 1.4) * SWAY * delta
	_drift.y = Water.sink(_drift.y, Water.SNACK_SINK, 260.0, delta)
	var hit := move_and_collide(_drift * delta)
	if hit != null:
		_drift = _drift.slide(hit.get_normal()) * 0.8


## Let go, or pushed away: back to where it lives.
func _drift_home(delta: float) -> void:
	_drift = Water.home_in(_drift, _home - position, delta)
	position += _drift * delta
	if _drift.length() < 1.0 and position.distance_to(_home) < 1.0:
		position = _home
		_drift = Vector2.ZERO


## Something stirred the water, see Water.stir.
func nudge(push: Vector2) -> void:
	if visible and not _held:
		_drift += push


func grab() -> void:
	_held = true
	_held_t = 0.0
	_drift = Vector2.ZERO
	hold_point = global_position


func release_hold() -> void:
	_held = false
	_drift = (hold_point - global_position).limit_length(40.0)


func is_held() -> bool:
	return _held


func can_be_eaten() -> bool:
	return true


## Returns masks healed (none); the player reads ink_value. Hides until it grows back.
func get_eaten() -> int:
	if _dropped:
		queue_free()
		return heal_value
	_held = false
	_drift = Vector2.ZERO
	position = _home
	visible = false
	collision_layer = 0  # immediately undetectable, so it can't be eaten twice in one frame
	set_physics_process(false)
	get_tree().create_timer(respawn_time, false).timeout.connect(_respawn)
	return heal_value


func _respawn() -> void:
	visible = true
	collision_layer = Player.LAYER_SNACKS
	set_physics_process(true)
