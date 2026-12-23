@tool
class_name Pickup
extends Item
## An ability or a tool lying around. Set `gives` to the name of what's inside (see
## Abilities and Tools). It's there whenever you don't have that: take it away again in the
## debug panel, and the pickup is back.

const COLOR := Color(1.0, 0.75, 0.92)

@export var gives := &""  ## the ability or tool inside

var _t := 0.0

@onready var _visual: Node2D = $Visual
@onready var _icon: Sprite2D = $Visual/Icon


func _ready() -> void:
	if Engine.is_editor_hint():
		set_process(false)
		set_physics_process(false)
		return
	if not Unlocks.exists(gives):
		push_error("%s gives \"%s\", which isn't an ability or a tool (see Unlocks)" % [name, gives])
		queue_free()
		return
	super()
	if icon == null and Unlocks.fits_arm(gives):
		icon = Tools.icon(gives)
	_icon.texture = icon
	if icon != null:
		_icon.scale = Vector2.ONE * 26.0 / maxf(icon.get_width(), icon.get_height())
	Game.unlocks_changed.connect(_refresh)


func _process(delta: float) -> void:
	_t += delta
	_visual.position.y = sin(_t * 2.0) * 4.0
	_visual.scale = Vector2.ONE * (1.0 + 0.06 * sin(_t * 3.1))


func was_taken() -> bool:
	return Game.has(gives)


func _remember() -> void:
	Game.unlock(gives)  # (which also says what it is, see Hud)


func _take(by: Player) -> void:
	Puff.pop(by.get_parent(), by.global_position, COLOR, 24, Vector2(10, 10))
	by.shake(3.0)


## It only hides (see above).
func _leave() -> void:
	_refresh()


# ---------------------------------------------------------------- in the editor

## `gives` is a list to choose from.
func _validate_property(property: Dictionary) -> void:
	if property["name"] == "gives":
		property["hint"] = PROPERTY_HINT_ENUM
		property["hint_string"] = ",".join(Unlocks.all())


## The yellow triangle in the Scene panel.
func _get_configuration_warnings() -> PackedStringArray:
	return [] if Unlocks.exists(gives) else ["It's empty: choose what it gives."]
