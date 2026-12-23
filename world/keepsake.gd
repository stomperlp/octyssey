class_name Keepsake
extends Item
## A keepsake lying around. `gives` says which one (see Keepsakes).

const TINT := Color(0.8, 0.3, 0.4)

@export var gives := Keepsakes.RADULAS_TENTACLE  ## which keepsake, see Keepsakes

var _t := 0.0

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	if not Keepsakes.INFO.has(gives):
		push_error("%s gives \"%s\", which isn't a keepsake (see Keepsakes)" % [name, gives])
		queue_free()
		return
	super()


## It twitches.
func _process(delta: float) -> void:
	_t += delta
	_visual.rotation = 0.12 * sin(_t * 9.0) * maxf(0.0, sin(_t * 1.7))


func was_taken() -> bool:
	return Keepsakes.has(gives)


func _remember() -> void:
	Keepsakes.find(gives)


func _take(by: Player) -> void:
	Puff.pop(by.get_parent(), by.global_position, TINT, 16, Vector2(10, 8))
	by.shake(2.0)
	_announce(Keepsakes.INFO[gives])
