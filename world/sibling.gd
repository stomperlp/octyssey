class_name Sibling
extends Npc
## Another octopus that just hatched. Placeholder: they all look the same and say what's in
## `lines`. Trembles while it's `scared`. Can be sent along a path (go): it walks on the
## ground and climbs where the path goes straight up. With `leave` it's gone at the end.
## (The big crowd is a Swarm.)

signal got_out

const WALK_SPEED := 180.0
const CLIMB_SPEED := 100.0

@export var lines: Array[String] = ["[Placeholder] ..."]
@export var goodbye := ""  ## said when it sets off
@export var tint := Color(0.85, 0.5, 0.75)

var leaving := false
var scared := false
var _path: PackedVector2Array = []


func _ready() -> void:
	super()
	($Visual/Body/Skin as Polygon2D).color = tint
	talked.connect(func() -> void: Dialog.say(owner, npc_name, lines))


func go(path: PackedVector2Array) -> void:
	on = false
	_path = path


func leave(path: PackedVector2Array) -> void:
	leaving = true
	go(path)
	if goodbye != "":
		bark(goodbye)


func _process(delta: float) -> void:
	super(delta)
	_visual.position.x = sin(_t * 55.0) * 1.2 if scared else 0.0
	if scared and _path.is_empty():
		_visual.scale.y *= 0.86  # ducks
	if _path.is_empty():
		if leaving:
			leaving = false
			got_out.emit()
			queue_free()
		return
	var to := _path[0] - global_position
	var climbing := absf(to.x) < 2.0 and to.y < 0.0
	global_position = global_position.move_toward(_path[0], (CLIMB_SPEED if climbing else WALK_SPEED) * delta)
	if to.length() < 2.0:
		_path.remove_at(0)
	# (feet on the wall to its left)
	_visual.rotation = lerp_angle(_visual.rotation, PI * 0.5 if climbing else 0.0, minf(1.0, 12.0 * delta))
	_visual.scale = Vector2(-1.0 if climbing or to.x < 0.0 else 1.0, 1.0 + 0.1 * sin(_t * 14.0))
