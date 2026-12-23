class_name LoreNote
extends Spot
## Something written down: stand at it and press up to read it. It stays there and can be
## read again. Until you've read it, its scratches glow. Its origin is on the floor.

signal read

const TINT := Color(0.95, 0.85, 0.6)

@export var title := "[Placeholder] A flat stone"
@export var lines: Array[String] = ["[Placeholder] Somebody scratched something in here."]
@export var light_reach := 110.0  ## how far it glows in a dark room, while it's new

var _t := randf() * TAU
var _light: PointLight2D

@onready var _writing: Node2D = $Visual/Writing


func _ready() -> void:
	super()
	_light = Glow.light(light_reach, TINT, 0.7)
	_light.position = Vector2(0, -20)
	add_child(_light)
	_show_new()


func was_read() -> bool:
	return Game.recall(_fact(), false)


func _process(delta: float) -> void:
	_t += delta
	_light.energy = 0.65 + 0.15 * sin(_t * 1.7)


func _use(_by: Player) -> void:
	Game.remember(_fact(), true)
	_show_new()
	read.emit()
	Dialog.say(owner, title, lines)


func _show_new() -> void:
	_light.visible = not was_read()
	_writing.modulate = Color(0.55, 0.55, 0.6) if was_read() else Color.WHITE


func _fact() -> StringName:
	return StringName("read %s %s" % [owner.scene_file_path.get_file() if owner != null else "", name])
