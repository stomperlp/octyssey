class_name Pickup
extends Area2D
## An ability or a tool lying around: touch it and it's yours. Drop pickup.tscn into a
## level and set `gives` to the name of what's inside (see Abilities and Tools). It's
## only there while you don't have that yet.
## A boss can hold on to it until it's beaten: see BossArena.

const COLOR := Color(1.0, 0.75, 0.92)

@export var gives := &""
@export var icon: Texture2D  ## empty: the tool's own icon, or a plain glow

var kept := false:  ## not there yet: something has to give it up first
	set(value):
		kept = value
		_refresh()

var _t := 0.0

@onready var _visual: Node2D = $Visual
@onready var _icon: Sprite2D = $Visual/Icon


func _ready() -> void:
	collision_layer = 0
	collision_mask = Player.LAYER_PLAYER
	if not Unlocks.exists(gives):
		push_error("%s gives \"%s\", which isn't an ability or a tool (see Unlocks)" % [name, gives])
		queue_free()
		return
	if icon == null and Unlocks.fits_arm(gives):
		icon = Tools.icon(gives)
	_icon.texture = icon
	if icon != null:
		_icon.scale = Vector2.ONE * 26.0 / maxf(icon.get_width(), icon.get_height())
	body_entered.connect(_on_body_entered)
	Game.unlocks_changed.connect(_refresh)
	_refresh()


## Comes flying out of `from` to where it was placed in the level.
func give_up(from: Vector2) -> void:
	kept = false
	var home := global_position
	global_position = from
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "global_position", home, 1.0)


func _refresh() -> void:
	visible = not kept and not Game.has(gives)
	set_deferred("monitoring", visible)


func _process(delta: float) -> void:
	_t += delta
	_visual.position.y = sin(_t * 2.0) * 4.0
	_visual.scale = Vector2.ONE * (1.0 + 0.06 * sin(_t * 3.1))


func _on_body_entered(body: Node2D) -> void:
	if body is Player and visible:
		Puff.pop(get_parent(), global_position, COLOR, 24, Vector2(10, 10))
		(body as Player).shake(3.0)
		Game.unlock(gives)
