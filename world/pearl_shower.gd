class_name PearlShower
extends Node2D
## You're paid in pearls: they burst out of somewhere and fly to you.
##   PearlShower.pay(player, npc.global_position, 5)
## You have them right away. This is only for show, so nothing's lost if you leave.

const MOST := 24  # more than this don't get a pearl each
const BURST_TIME := 0.45
const COLOR := Color(0.95, 0.92, 1.0)
const SHADE := Color(0.7, 0.66, 0.85)

var _player: Player
var _t := 0.0
var _at: PackedVector2Array = []
var _speed: PackedVector2Array = []


static func pay(player: Player, from: Vector2, amount: int) -> void:
	Game.earn_pearls(amount)
	var shower := PearlShower.new()
	shower._player = player
	for i in mini(amount, MOST):
		shower._at.append(from)
		shower._speed.append(Vector2.from_angle(randf_range(-PI, 0.0)) * randf_range(60.0, 260.0))
	player.get_parent().add_child(shower)


## A pearl to put next to a number.
static func picture() -> Node2D:
	var node := Node2D.new()
	node.draw.connect(func() -> void: _draw_pearl(node, Vector2.ZERO, 6.0))
	return node


func _ready() -> void:
	z_index = 15


func _physics_process(delta: float) -> void:
	_t += delta
	for i in range(_at.size() - 1, -1, -1):
		if _t < BURST_TIME:
			_speed[i] = _speed[i] * (1.0 - 3.0 * delta) + Vector2(0, 200.0 * delta)
		else:
			var to := _player.global_position - _at[i]
			_speed[i] = _speed[i].lerp(to.normalized() * (300.0 + 500.0 * (_t - BURST_TIME)), minf(1.0, 9.0 * delta))
			if to.length() < 18.0 or _t > 4.0:
				_at.remove_at(i)
				_speed.remove_at(i)
				continue
		_at[i] += _speed[i] * delta
	queue_redraw()
	if _at.is_empty():
		queue_free()


func _draw() -> void:
	for at in _at:
		_draw_pearl(self, at, 4.5)


static func _draw_pearl(on: CanvasItem, at: Vector2, radius: float) -> void:
	on.draw_circle(at, radius, SHADE)
	on.draw_circle(at - Vector2(radius, radius) * 0.15, radius * 0.8, COLOR)
