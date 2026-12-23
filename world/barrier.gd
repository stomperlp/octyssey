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

@export var id := &""
@export var starts_open := false

var open := false
var _lit := 0
var _all := 0

@onready var _visual: Node2D = $Visual
@onready var _dots: Node2D = $Dots


func _ready() -> void:
	add_to_group("barriers")
	collision_layer = Player.LAYER_WORLD
	collision_mask = 0
	_dots.draw.connect(_draw_dots)
	if starts_open:
		open = true
		_visual.scale.y = 0.0
		_dots.modulate.a = 0.0
		($CollisionShape2D as CollisionShape2D).disabled = true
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


func open_up() -> void:
	if open:
		return
	open = true
	($CollisionShape2D as CollisionShape2D).set_deferred("disabled", true)
	Puff.pop(get_parent(), global_position + Vector2(0, -8), Color(0.6, 0.55, 0.65), 20, Vector2(14, 6))
	var tween := create_tween().set_parallel()
	tween.tween_property(_visual, "scale:y", 0.0, OPEN_TIME).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(_dots, "modulate:a", 0.0, OPEN_TIME)


## Comes up out of the floor again.
func close() -> void:
	if not open:
		return
	open = false
	($CollisionShape2D as CollisionShape2D).set_deferred("disabled", false)
	create_tween().tween_property(_visual, "scale:y", 1.0, OPEN_TIME * 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func _draw_dots() -> void:
	for i in _all:
		_dots.draw_circle(Vector2(0.0, (i - (_all - 1) * 0.5) * 16.0), 5.0, DOT_LIT if i < _lit else DOT_DIM)
