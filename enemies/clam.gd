class_name Clam
extends Creature
## Giant clam with pearls inside. Opens and shuts, always in the same rhythm. Before it shuts
## it trembles; whoever's in there then gets pinched. Shut, nothing gets through its shell.
## Open, you can hit it, or be quick and pull the pearls out with a tentacle.

@export var open_time := 2.0
@export var shut_time := 1.5
@export var tremble_time := 0.45
@export var snap_time := 0.12  ## the only moment it hurts

const PEARLS_OUT := 24.0  # how far from its shell they land

var is_open := false
var has_pearls := true
var _phase_t := 0.0
var _snap_t := 0.0
var _gape := 0.0

@onready var _lid: Node2D = $Visual/Lid
@onready var _treasure: Node2D = $Visual/Treasure


func _think(delta: float) -> void:
	_snap_t -= delta
	_phase_t += delta
	if is_open and _phase_t >= open_time:
		_snap()
	elif not is_open and _phase_t >= shut_time:
		is_open = true
		_phase_t = 0.0


func _snap() -> void:
	is_open = false
	_phase_t = 0.0
	_snap_t = snap_time


func _walk_speed() -> float:
	return 0.0


func _touch_hurts() -> bool:
	return _snap_t > 0.0


func take_hit(damage: int, dir: Vector2) -> void:
	if not is_open:
		Puff.pop(get_parent(), global_position, Color(0.8, 0.85, 0.9), 5, _half * 0.5)
		return
	super(damage, dir)
	velocity.x = 0.0


## There's nothing to hold on to but the pearls.
func is_slippery() -> bool:
	return not is_open or not has_pearls


## A tentacle reached in. The pearls come out on that side, not back into the clam.
func prick(by: Player) -> void:
	if is_open and has_pearls:
		has_pearls = false
		var side := signf(by.global_position.x - global_position.x)
		Pearls.drop(get_parent(), position + Vector2((_half.x + PEARLS_OUT) * (side if side != 0.0 else 1.0), -_half.y), randi_range(pearls.x, pearls.y))
		pearls = Vector2i.ZERO
		_snap()


func _animate(delta: float) -> void:
	_gape = lerpf(_gape, 1.0 if is_open else 0.0, 1.0 - exp(-(9.0 if is_open else 40.0) * delta))
	var trembling := is_open and _phase_t > open_time - tremble_time
	_lid.rotation = -0.95 * _gape + (sin(_phase_t * 60.0) * 0.06 if trembling else 0.0)
	_treasure.visible = has_pearls and _gape > 0.2
