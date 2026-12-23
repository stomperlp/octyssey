class_name PebbleNest
extends Node2D
## Keeps pebbles coming, for rooms where you throw them out of reach. There are always
## `ready_pebbles` lying around it. Past `most_pebbles` of its own, the one that has been
## around longest and isn't needed goes.
## The origin is on the floor.

const PEBBLE := preload("res://world/pebble.tscn")
const NEAR := 110.0  # pebbles this close are still here for the taking

@export var ready_pebbles := 2  ## how many always lie around it
@export var most_pebbles := 6  ## more of its own than this, and old ones go
@export var grow_time := 0.9  ## seconds until the next one

var _grown: Array[Pebble] = []
var _t := 0.0


func _ready() -> void:
	_t = grow_time


func _physics_process(delta: float) -> void:
	_grown.assign(_grown.filter(func(p: Variant) -> bool: return is_instance_valid(p)))
	var about := _grown.filter(func(p: Pebble) -> bool: return not p.is_held() and p.global_position.distance_to(global_position) < NEAR)
	if about.size() >= ready_pebbles:
		_t = 0.0
		return
	_t += delta
	if _t >= grow_time:
		_t = 0.0 if about.size() + 1 >= ready_pebbles else grow_time * 0.7
		_grow()
		_tidy(about)


func _grow() -> void:
	var pebble := PEBBLE.instantiate() as Pebble
	pebble.position = position + Vector2(0.0, -14.0)
	get_parent().add_child(pebble)
	pebble.linear_velocity = Vector2(randf_range(-40.0, 40.0), -150.0)
	_grown.append(pebble)
	Puff.pop(get_parent(), global_position + Vector2(0.0, -12.0), Color(0.75, 0.85, 0.9, 0.7), 8, Vector2(6, 3))


func _tidy(keep: Array) -> void:
	for pebble in _grown.duplicate():
		if _grown.size() <= most_pebbles:
			return
		if pebble not in keep and not pebble.is_held() and not pebble.is_flying():
			_grown.erase(pebble)
			Puff.pop(get_parent(), pebble.global_position, Color(0.62, 0.6, 0.56), 6)
			pebble.queue_free()
