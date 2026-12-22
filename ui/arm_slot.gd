class_name ArmSlot
extends Control
## One arm in the hotbar: the tool in its slot, its key, and what it has grabbed.
## Layout is in arm_slot.tscn. The Hud makes one per arm and feeds it.

const BUSY := Color(1.3, 1.0, 1.2)
const IDLE := Color(0.65, 0.65, 0.7)
const FRAME_CARRIED := Color(1.0, 0.55, 0.8)
const FRAME_PARTLY := Color(0.55, 0.6, 1.0)

@onready var _slot: TextureRect = $Slot
@onready var _tool: TextureRect = $Tool
@onready var _thing: ThingIcon = $Thing
@onready var _key: Label = $Key


func set_tool(tool: StringName, key: String) -> void:
	_tool.texture = Tools.icon(tool)
	_key.text = key


func set_busy(busy: bool) -> void:
	_tool.modulate = BUSY if busy else IDLE
	_key.modulate = BUSY if busy else IDLE
	if not _thing.visible:
		_slot.modulate = _tool.modulate


## `carried` is false while it takes more arms than are on it: shown faded, in a
## blue frame.
func set_grabbed(thing: Node2D, carried: bool) -> void:
	_tool.visible = thing == null
	if thing == null:
		_thing.hide()
		_slot.modulate = _tool.modulate
		return
	var is_new := not _thing.visible
	_thing.show_thing(thing)
	_thing.modulate.a = 1.0 if carried else 0.55
	_slot.modulate = FRAME_CARRIED if carried else FRAME_PARTLY
	if is_new:
		_thing.scale = Vector2.ONE * 1.4
		create_tween().tween_property(_thing, "scale", Vector2.ONE, 0.15).set_ease(Tween.EASE_OUT)
