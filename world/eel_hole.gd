class_name EelHole
extends Node2D
## A round hole the eel comes and goes through (see Eel). It can be anywhere: in a
## wall, or in the background. Only the eel fits; to the octopus it's just scenery.
## In a wall, point `out` into the room. In the background leave `out` at zero: the
## eel comes out towards whatever it's after.
## To give it a look: put a texture on the Art node, and the plain dot disappears.

const RADIUS := 26.0

@export var out := Vector2.ZERO

var warning := false
var _t := 0.0

@onready var _eyes: Node2D = $Visual/Eyes
@onready var _bubbles: CPUParticles2D = $Visual/Bubbles


func _ready() -> void:
	add_to_group("eel_holes")
	_eyes.visible = false
	_bubbles.emitting = false
	$Visual/Dot.visible = ($Visual/Art as Sprite2D).texture == null


## Where the eel swims to before it goes in: clear of the wall, if it's in one.
func mouth() -> Vector2:
	return global_position + out * 56.0


## Which way something coming out of here heads to get at `target`.
func way_to(target: Vector2) -> Vector2:
	var to := (target - global_position).normalized()
	if out == Vector2.ZERO:
		return to if to != Vector2.ZERO else Vector2.DOWN
	return out.rotated(clampf(out.angle_to(to), -0.9, 0.9))  # not back into the wall


## Something's about to come out of here.
func warn(on: bool) -> void:
	warning = on
	_t = 0.0
	_eyes.visible = on
	_eyes.modulate.a = 0.0
	_bubbles.emitting = on


func _process(delta: float) -> void:
	if warning:
		_t += delta
		_eyes.modulate.a = minf(_t / 0.08, 1.0)
		_eyes.scale = Vector2(1.0, 0.15 if fmod(_t, 0.45) > 0.39 else 1.0) * lerpf(0.6, 1.15, minf(_t / 0.4, 1.0))
