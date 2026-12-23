class_name Pickup
extends Item
## An ability or a tool lying around: pull it in with a tentacle and it's yours. Drop pickup.tscn into a
## level and set `gives` to the name of what's inside (see Abilities and Tools). It's
## only there while you don't have that yet.
## A boss can hold on to it until it's beaten: see BossArena.

const COLOR := Color(1.0, 0.75, 0.92)

@export var gives := &""

var kept := false:  ## not there yet: something has to give it up first
	set(value):
		kept = value
		_refresh()

var _t := 0.0
var _flight: Tween

@onready var _visual: Node2D = $Visual
@onready var _icon: Sprite2D = $Visual/Icon


func _ready() -> void:
	super()
	if not Unlocks.exists(gives):
		push_error("%s gives \"%s\", which isn't an ability or a tool (see Unlocks)" % [name, gives])
		reachable = false
		queue_free()
		return
	if icon == null and Unlocks.fits_arm(gives):
		icon = Tools.icon(gives)
	_icon.texture = icon
	if icon != null:
		_icon.scale = Vector2.ONE * 26.0 / maxf(icon.get_width(), icon.get_height())
	Game.unlocks_changed.connect(_refresh)
	_refresh()


## Comes flying out of `from` to where it was placed in the level.
func give_up(from: Vector2) -> void:
	kept = false
	global_position = from
	_flight = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_flight.tween_property(self, "position", _home, 1.0)


func grab() -> void:
	super()
	if _flight != null:
		_flight.kill()


func _refresh() -> void:
	visible = not kept and not Game.has(gives)
	reachable = visible


func _process(delta: float) -> void:
	_t += delta
	_visual.position.y = sin(_t * 2.0) * 4.0
	_visual.scale = Vector2.ONE * (1.0 + 0.06 * sin(_t * 3.1))


func _take(by: Player) -> void:
	Puff.pop(by.get_parent(), by.global_position, COLOR, 24, Vector2(10, 10))
	by.shake(3.0)
	Game.unlock(gives)
