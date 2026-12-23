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

@export_file("*.tscn") var target_level := ""
@export var target_gate := "Gate"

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
