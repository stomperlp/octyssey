class_name Basket
extends Node2D
## What you throw the ball into (see Court). It has to come from above. You can also jump and
## carry it down through the ring. It floats, so you can throw from both sides, and nothing helps
## the ball in. Its origin is the middle of the ring.

## Somebody scored. `carried`: jumped up and brought it down through the ring.
signal scored(carried: bool)

const OPENING := 30.0  # from the middle to the rim; matches basket.tscn
const TOO_FAR := 60.0  # more than it can move in one frame
const SWISH_TIME := 0.5

@export var ring_color := Color(0.95, 0.42, 0.3)

var ball: Ball
var _was := Vector2.INF  # where the ball was, as seen from the ring
var _from_below := false  # it came up through the net: that doesn't count
var _swish := 0.0

@onready var _net: Node2D = $Net


func _ready() -> void:
	($Ring as Line2D).default_color = ring_color
	($Rims as StaticBody2D).collision_layer = Player.LAYER_COURT
	($Rims as StaticBody2D).collision_mask = 0


func _physics_process(delta: float) -> void:
	_swish = move_toward(_swish, 0.0, delta / SWISH_TIME)
	_net.scale = Vector2(1.0 - 0.25 * sin(_swish * PI), 1.0 + 0.35 * sin(_swish * PI))
	if ball == null:
		return
	var now := ball.global_position - global_position
	if absf(now.x) > OPENING + Ball.SIZE or _was.distance_to(now) > TOO_FAR:
		_from_below = false  # (or it was put somewhere else)
	elif _was.y > 0.0 and now.y <= 0.0:
		_from_below = true
	elif _was.y <= 0.0 and now.y > 0.0 and absf(now.x) < OPENING:
		if not _from_below:
			_swish = 1.0
			Puff.pop(get_parent(), global_position + Vector2(0, 16), Color(1.0, 0.85, 0.5), 12, Vector2(14, 6))
			scored.emit(ball.holder != null)
	_was = now
