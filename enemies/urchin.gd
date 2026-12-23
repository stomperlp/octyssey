class_name Urchin
extends Creature
## Rolls around, and at you once it sees you: it bristles for a moment, then comes, faster and
## faster. It can't turn quickly, so jump over it. Every part of it is spines: touching it
## hurts, and so does a tentacle on it. It can't be held or eaten.
## Slashes knock it back. Dead, it snaps open, and what's inside is a meal.

const HALF_COLOR := Color(0.36, 0.22, 0.45)
const OPEN_TIME := 6.0  # how long the shell lies around

@export var roll_speed := 185.0
@export var pick_up := 170.0  ## how fast it gets up to speed, and turns around
@export var notice := Vector2(300, 60)  ## how far it sees you (sideways, up/down)
@export var bristle_time := 0.45  ## before it comes at you
@export var meat_hearts := 1
@export var meat_ink := 40.0

var _hunting := false
var _bristle_t := 0.0
var _turned := 0.0

@onready var _spines: Polygon2D = $Visual/Spines


func _walk_speed() -> float:
	var saw := _hunting
	_hunting = _player_within(notice)
	if _hunting and not saw:
		_bristle_t = bristle_time
	_bristle_t -= get_physics_process_delta_time()
	if _hunting and _bristle_t > 0.0:
		return 0.0
	if _hunting:
		_dir = _player_side()
	if is_on_floor() and _rolling_into_trouble():
		if not _hunting:
			_dir = -_dir
		velocity.x *= -0.4  # bounces off, or catches itself at the edge
		return 0.0
	return roll_speed if _hunting else speed


## It has momentum, so it looks where it's going and not where it wants to go.
func _rolling_into_trouble() -> bool:
	var wanted := _dir
	_dir = int(signf(velocity.x)) if absf(velocity.x) > 5.0 else _dir
	var trouble := _blocked_ahead()
	_dir = wanted
	return trouble


func _walk(speed_now: float, delta: float) -> void:
	velocity.x = move_toward(velocity.x, speed_now, pick_up * (2.0 if speed_now == 0.0 else 1.0) * delta)


## A tentacle got hold of it. Ouch.
func prick(player: Player) -> void:
	_flash_t = 0.08
	Puff.pop(get_parent(), global_position, HALF_COLOR, 6, _half)
	player.take_damage(contact_damage, global_position, self)


func _animate(delta: float) -> void:
	_turned += velocity.x * delta / _half.y
	visual.rotation = _turned
	var bristling := _hunting and _bristle_t > 0.0
	var size := 1.25 + 0.06 * sin(_bristle_t * 60.0) if bristling else 1.0
	_spines.scale = _spines.scale.lerp(Vector2.ONE * size, 1.0 - exp(-18.0 * delta))
	_spines.self_modulate = Color(1.7, 1.3, 1.5) if bristling else Color.WHITE


## Snaps open: two halves, and the soft part in between.
func _drop_snacks() -> void:
	var room := get_parent()
	for side: float in [-1.0, 1.0]:
		var half := Polygon2D.new()
		half.color = HALF_COLOR
		var outline := PackedVector2Array()
		for i in 9:
			outline.append(Vector2.from_angle(PI * 0.5 + side * PI * i / 8.0) * -_half.y)
		half.polygon = outline
		half.position = position
		half.z_index = -1
		room.add_child.call_deferred(half)
		var fall := half.create_tween()
		fall.tween_property(half, "rotation", side * 1.45, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		fall.parallel().tween_property(half, "position", position + Vector2(side * _half.x * 0.9, _half.y * 0.75), 0.3).set_trans(Tween.TRANS_SINE)
		fall.tween_interval(OPEN_TIME)
		fall.tween_property(half, "modulate:a", 0.0, 1.0)
		fall.tween_callback(half.queue_free)
	var meat := (load(SNACK_PATH) as PackedScene).instantiate() as Snack
	meat.heal_value = meat_hearts
	meat.ink_value = meat_ink
	meat.position = position
	meat.pop_out(Vector2(0, -60))
	var looks := meat.get_node("Visual") as Node2D
	looks.scale = Vector2(1.9, 1.5)
	looks.modulate = Color(1.0, 0.72, 0.35)
	room.add_child.call_deferred(meat)
