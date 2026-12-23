class_name Barrier
extends StaticBody2D
## Blocks the way until every Hoop whose `opens` is this one's `id` is lit. Then it sinks
## away for good (until you come back into the room). The dots on it show how many hoops
## there are and how many are lit.
## Without an `id` it only opens and shuts when told to (open_up, close).
## It fills a doorway three tiles high; its origin is on the floor, in the middle.

const OPEN_TIME := 0.45
const DOT_DIM := Color(0.5, 0.42, 0.55)
const DOT_LIT := Color(1.0, 0.85, 0.45)

@export var id := &""  ## hoops with this name in `opens` open it
@export var starts_open := false  ## only shuts when told to

var open := false
var _lit := 0
var _all := 0
var _moving: Tween

@onready var _visual: Node2D = $Visual
@onready var _dots: Node2D = $Dots


func _ready() -> void:
	add_to_group("barriers")
	collision_layer = Player.LAYER_WORLD
	collision_mask = 0
	add_to_group("shuts")
	_dots.draw.connect(_draw_dots)
	if starts_open:
		open_up(true)
	look_at_hoops.call_deferred()  # once they're all there


## Called whenever a hoop lights up or goes out.
func look_at_hoops() -> void:
	if open or id == &"":
		return
	var hoops := get_tree().get_nodes_in_group("hoops").filter(func(h: Hoop) -> bool: return h.opens == id)
	_all = hoops.size()
	_lit = hoops.filter(func(h: Hoop) -> bool: return h.lit).size()
	_dots.queue_redraw()
	if _all > 0 and _lit == _all:
		for hoop: Hoop in hoops:
			hoop.stay_lit()
		open_up()


## `at_once` when it's been open since before you came in.
func open_up(at_once := false) -> void:
	if open:
		return
	open = true
	($CollisionShape2D as CollisionShape2D).set_deferred("disabled", true)
	if at_once:
		_visual.scale.y = 0.0
		_dots.modulate.a = 0.0
		return
	Puff.pop(get_parent(), global_position + Vector2(0, -8), Color(0.6, 0.55, 0.65), 20, Vector2(14, 6))
	_move(0.0, OPEN_TIME, Tween.EASE_IN)


## Comes up out of the floor again.
func close() -> void:
	if not open:
		return
	open = false
	($CollisionShape2D as CollisionShape2D).set_deferred("disabled", false)
	_move(1.0, OPEN_TIME * 0.5, Tween.EASE_OUT)


## Up (1) or down (0), dots and all.
func _move(to: float, time: float, how: Tween.EaseType) -> void:
	if _moving != null:
		_moving.kill()
	_moving = create_tween().set_parallel()
	_moving.tween_property(_visual, "scale:y", to, time).set_ease(how).set_trans(Tween.TRANS_QUAD)
	_moving.tween_property(_dots, "modulate:a", to, time)


func _draw_dots() -> void:
	for i in _all:
		_dots.draw_circle(Vector2(0.0, (i - (_all - 1) * 0.5) * 16.0), 5.0, DOT_LIT if i < _lit else DOT_DIM)
