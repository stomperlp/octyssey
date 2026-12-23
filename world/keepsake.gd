class_name Keepsake
extends Item
## A keepsake to pull in with a bare tentacle, once per saved game. `gives` says which one
## (see Keepsakes). Its origin is in its middle.

@export var gives := Keepsakes.RADULAS_TENTACLE

var _t := 0.0

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	super()
	if not Keepsakes.INFO.has(gives):
		push_error("%s gives \"%s\", which isn't a keepsake (see Keepsakes)" % [name, gives])
	if Keepsakes.has(gives):
		reachable = false
		queue_free()


## It twitches.
func _process(delta: float) -> void:
	_t += delta
	_visual.rotation = 0.12 * sin(_t * 9.0) * maxf(0.0, sin(_t * 1.7))


## Comes flying from somewhere and lands where it's placed.
func fly_from(from: Vector2) -> void:
	var home := position
	reachable = false
	position = from
	var flight := create_tween().set_parallel()
	flight.tween_property(self, "position:x", home.x, 0.7)
	flight.tween_property(self, "position:y", minf(from.y, home.y) - 70.0, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	flight.tween_property(self, "position:y", home.y, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD).set_delay(0.3)
	flight.chain().tween_callback(func() -> void:
		_home = home
		reachable = true)


func _take(by: Player) -> void:
	Keepsakes.find(gives)
	Puff.pop(by.get_parent(), by.global_position, Color(0.8, 0.3, 0.4), 16, Vector2(10, 8))
	by.shake(2.0)
	Game.said.emit(Keepsakes.INFO[gives]["name"])
	queue_free()
