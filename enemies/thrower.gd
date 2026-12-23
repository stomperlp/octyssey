class_name Thrower
extends Attacker
## Hermit crab that keeps its distance and throws pebbles at you. While it digs one out and
## lifts it over its head it's aiming. Once the pebble glints, the throw is decided: move.
## Answer: slash the pebble back at it, catch it with a tentacle and throw it yourself, or
## get close. It's slow on its feet, and up close all it does is back away.

const PEBBLE := preload("res://world/pebble.tscn")
const MOST_PEBBLES := 3  # of its own lying around
const RETURNED_DAMAGE := 5  # its pebbles hurt more than others if you get one back to it

@export var throw_power := 760.0

var _aim := Vector2.ZERO  # where the pebble will come down
var _thrown_ones: Array[Pebble] = []

@onready var _stone: Polygon2D = $Visual/Weapon/Stone


## Nothing about it hurts, only what it throws.
func _enter(new_phase: Phase, length: float) -> void:
	super(new_phase, length)
	hitbox.disabled = true


func _strike_hits() -> void:
	pass


func _think(delta: float) -> void:
	super(delta)
	if phase == Phase.WINDUP and _phase_len - _phase_t > tell_time and is_instance_valid(_player):
		_aim = _player.global_position
		_dir = _player_side()


func _on_strike() -> void:
	var pebble := PEBBLE.instantiate() as Pebble
	pebble.throw_damage = RETURNED_DAMAGE
	pebble.position = get_parent().to_local(weapon_tip.global_position)
	get_parent().add_child(pebble)
	pebble.throw(Pebble.aim(weapon_tip.global_position, _aim, throw_power), self)
	_thrown_ones.assign(_thrown_ones.filter(func(p: Variant) -> bool: return is_instance_valid(p)))
	_thrown_ones.append(pebble)
	if _thrown_ones.size() > MOST_PEBBLES and not _thrown_ones[0].is_held():
		_thrown_ones[0].shatter()


## Digs, lifts the pebble up behind its shell, and flings it over.
func _pose(delta: float) -> void:
	visual.scale.x = _dir
	var arm := 0.5
	var crouch := 0.0
	match phase:
		Phase.WINDUP:
			arm = lerpf(0.9, -1.9, smoothstep(0.15, 0.6, _progress()))
			crouch = sin(_progress() * PI) * 3.0
		Phase.STRIKE:
			arm = lerpf(-1.9, 0.6, _progress())
		Phase.RECOVER:
			arm = 0.6
	_stone.visible = phase == Phase.WINDUP and _progress() > 0.15
	weapon.rotation = lerp_angle(weapon.rotation, arm, 1.0 - exp(-24.0 * delta))
	var walking := sin(Time.get_ticks_msec() * 0.018) * 1.5 if absf(velocity.x) > 5.0 and not _held else 0.0
	visual.position.y = crouch + walking
