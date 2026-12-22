class_name Snack
extends StaticBody2D
## A little background critter (plankton cluster). Harmless and not solid:
## snatch it with the tentacle (a tap is enough) and eat it for a bit of ink.
## Grows back after a while. Place snack.tscn in a level (the script alone has
## no shape or visuals).
## Dead enemies drop some too (pop_out): those sink to the floor, are picked up by
## just touching them, and don't grow back.

const PICKUP_DELAY := 0.35  # so you see them pop out first
const PICKUP_RADIUS := 30.0
const MAGNET_RADIUS := 70.0
const DROP_LIFETIME := 15.0

@export var icon: Texture2D  ## shown in the hotbar when grabbed; empty = drawn from its shapes
@export var ink_value := 15.0
@export var heal_value := 0
@export var respawn_time := 12.0

var hold_point := Vector2.ZERO
var _held := false
var _home := Vector2.ZERO
var _bob := 0.0
var _dropped := false
var _drop_velocity := Vector2.ZERO
var _age := 0.0

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	collision_layer = Player.LAYER_SNACKS
	collision_mask = Player.LAYER_WORLD | Player.LAYER_ONEWAY | Player.LAYER_SLICK if _dropped else 0
	_home = position
	_bob = randf() * TAU


func _physics_process(delta: float) -> void:
	if _held:
		global_position = global_position.move_toward(hold_point, 700.0 * delta)
	else:
		if _dropped:
			_update_dropped(delta)
		_bob += delta * 2.0
		_visual.position.y = sin(_bob) * 2.0


## Call before adding it to the level: fly out of a dead enemy at this speed.
func pop_out(velocity: Vector2) -> void:
	_dropped = true
	_drop_velocity = velocity


func _update_dropped(delta: float) -> void:
	_age += delta
	if _age > DROP_LIFETIME:
		queue_free()
		return
	visible = _age < DROP_LIFETIME - 3.0 or fmod(_age, 0.25) < 0.15  # blinks before it's gone
	var player := get_tree().get_first_node_in_group("player") as Player
	if player != null and _age > PICKUP_DELAY:
		var distance := global_position.distance_to(player.global_position)
		if distance < PICKUP_RADIUS:
			player.swallow(self)
			return
		if distance < MAGNET_RADIUS:
			global_position = global_position.move_toward(player.global_position, 220.0 * delta)
			return
	_drop_velocity.x = move_toward(_drop_velocity.x, 0.0, 120.0 * delta)
	_drop_velocity.y = minf(_drop_velocity.y + 320.0 * delta, 110.0)
	var hit := move_and_collide(_drop_velocity * delta)
	if hit != null:
		_drop_velocity = _drop_velocity.slide(hit.get_normal()) * 0.8


func grab() -> void:
	_held = true
	hold_point = global_position


func release_hold() -> void:
	_held = false
	if not _dropped:
		position = _home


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
