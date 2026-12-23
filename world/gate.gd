@tool
class_name Gate
extends Spot
## A hole in the wall that leads to another level: the one with the blue-green rim and
## the arrow. Stand in front of it and press up.
## Drop gate.tscn into a level (its origin is on the floor below the hole) and set
## these in the Inspector:
##   target_level   the scene it leads to
##   target_gate    name of the Gate node you come out of over there
##   label          what the prompt calls the place
## They work one way each: for a round trip, put a gate in both levels that point at
## each other.
## To give it a look, put a texture on the Art node: the plain hole disappears.

signal used  ## somebody goes through, right now

const RIM := Color(0.35, 0.9, 0.85)
const GLOW_IDLE := Color(0.7, 0.7, 0.7)
const GLOW_NEAR := Color(1.5, 1.5, 1.5)
const GLOW_SHUT := Color(0.12, 0.12, 0.15)

@export_file("*.tscn") var target_level := ""  ## the room it leads to
@export var target_gate := "Gate"  ## the Gate you come out of over there

## Shut: it stays dark and won't let you through (during a boss fight).
var shut: bool:
	get:
		return not on
	set(value):
		on = not value

var _time := 0.0

@onready var _glow: Node2D = $Visual/Glow
@onready var _arrow: Node2D = $Visual/Glow/Arrow


func _ready() -> void:
	if Engine.is_editor_hint():
		set_process(false)
		set_physics_process(false)
		return
	super()
	if label == "":
		label = "Enter"
	_glow.modulate = GLOW_IDLE
	$Visual/Dot.visible = ($Visual/Art as Sprite2D).texture == null


func _process(delta: float) -> void:
	_time += delta
	_arrow.position.y = -fmod(_time * 9.0, 9.0) if on else 0.0
	_arrow.modulate.a = 1.0 - absf(fmod(_time, 1.0) - 0.5) if on else 0.5
	_glow.modulate = _glow.modulate.lerp(GLOW_SHUT if shut else GLOW_NEAR if _player != null else GLOW_IDLE, minf(1.0, 8.0 * delta))


func _use(by: Player) -> void:
	used.emit()
	Game.travel(target_level, target_gate, by)


## Shut: a few bubbles, like at any hole you don't get into (see Hole.refuse).
func _refuse() -> void:
	Puff.bubbles(get_parent(), _glow.global_position, 6, Vector2.ONE * Hole.RADIUS * 0.5)


# ---------------------------------------------------------------- in the editor

## The yellow triangle in the Scene panel.
func _get_configuration_warnings() -> PackedStringArray:
	return missing_target(target_level, target_gate)


## What's wrong with where a gate or a hole leads, if anything.
static func missing_target(level: String, gate: String) -> PackedStringArray:
	if level == "":
		return ["It leads nowhere: set target_level to the room behind it."]
	var path := ResourceUID.ensure_path(level)
	if not FileAccess.file_exists(path):
		return ["There's no room %s (target_level)." % path]
	if not FileAccess.get_file_as_string(path).contains('[node name="%s"' % gate):
		return ["%s has nothing called \"%s\" to come out of (target_gate)." % [path.get_file(), gate]]
	return []
