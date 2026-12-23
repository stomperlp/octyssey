@tool
class_name Hole
extends Node2D
## A round hole that leads to other holes. The eel lives in them (see Eel), and an
## octopus that has learned to squeeze can slip through too (see Player, "holes").
## It can be anywhere: in a wall, or in the background. In a wall, point `out` into
## the room. In the background leave `out` at zero.
## Holes with the same `tunnel` name are connected. If there are just two of them,
## going in one takes you straight out of the other; with more you get to choose.
## To give it a look: put a texture on the Art node, and the plain dot disappears.

const RADIUS := 26.0
const EEL_EYES := Color.WHITE
const OCTOPUS_EYES := Color(1.0, 0.62, 0.95)
const RIM_COLOR := Color(1.0, 0.66, 0.88)

@export var out := Vector2.ZERO  ## in a wall: which way the room is. Zero: it's in the background
@export var tunnel := &""  ## holes with the same name are connected. Its own name: leads nowhere on purpose
@export var step_out := false  ## you walk out onto the floor below it, without a hop
@export_file("*.tscn") var target_level := "":  ## leads to another level instead...
	set(value):
		target_level = value
		queue_redraw()
@export var target_gate := ""  ## ...where you come out of this Gate
@export var blocked := false:  ## full of rubble: nobody gets through
	set(value):
		blocked = value
		if is_node_ready():
			$Visual/Rubble.visible = blocked

var warning := false
var _peeking := false
var _hinting := false
var _rim := 0.0
var _t := 0.0

@onready var _eyes: Node2D = $Visual/Eyes
@onready var _bubbles: CPUParticles2D = $Visual/Bubbles


func _ready() -> void:
	$Visual/Rubble.visible = blocked
	if Engine.is_editor_hint():
		set_process(false)
		return
	add_to_group("holes")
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


func leads_somewhere() -> bool:
	return not blocked and (target_level != "" or not connected().is_empty())


## The other holes you can get to from here.
func connected() -> Array[Hole]:
	var others: Array[Hole] = []
	for hole: Hole in get_tree().get_nodes_in_group("holes"):
		if hole != self and not hole.blocked and hole.tunnel == tunnel and hole.get_parent() == get_parent() and not hole.is_queued_for_deletion():
			others.append(hole)
	return others


## The nearest one roughly in this direction, or null.
func towards(dir: Vector2) -> Hole:
	var best: Hole = null
	var best_cost := INF
	for hole in connected():
		var to := hole.global_position - global_position
		var straight := dir.normalized().dot(to.normalized())
		if straight < 0.4:
			continue
		var cost := to.length() / (straight * straight)
		if cost < best_cost:
			best_cost = cost
			best = hole
	return best


## Something's about to come out of here.
func warn(on: bool) -> void:
	warning = on
	_t = 0.0
	_bubbles.emitting = on
	_show_eyes()


## The octopus is looking out of here.
func peek(on: bool) -> void:
	_peeking = on
	_t = 0.0
	_show_eyes()


## Lights up the rim: you could go in here, or come out.
func hint(on: bool) -> void:
	_hinting = on


## You tried, but you can't get in: a few bubbles come out.
func refuse() -> void:
	Puff.bubbles(get_parent(), global_position, 6, Vector2.ONE * RADIUS * 0.5)
	var tween := create_tween()
	for x: float in [2.0, -2.0, 0.0]:
		tween.tween_property($Visual, "position:x", x, 0.04)


func _show_eyes() -> void:
	_eyes.visible = warning or _peeking
	_eyes.modulate = Color(EEL_EYES if warning else OCTOPUS_EYES, 0.0)


func _process(delta: float) -> void:
	if _eyes.visible:
		_t += delta
		_eyes.modulate.a = minf(_t / 0.08, 1.0)
		_eyes.scale = Vector2(1.0, 0.15 if fmod(_t, 0.45) > 0.39 else 1.0) * lerpf(0.6, 1.15, minf(_t / 0.4, 1.0))
	var rim := move_toward(_rim, 1.0 if _hinting else 0.0, delta * 6.0)
	if rim != _rim:
		_rim = rim
		queue_redraw()


func _draw() -> void:
	if target_level != "":
		draw_arc(Vector2.ZERO, RADIUS + 1.0, 0.0, TAU, 40, Gate.RIM, 4.0)  # the same mark as a Gate
	if _rim > 0.0:
		draw_arc(Vector2.ZERO, RADIUS + 2.0, 0.0, TAU, 40, Color(RIM_COLOR, _rim * 0.8), 3.0)


# ---------------------------------------------------------------- in the editor

## The yellow triangle in the Scene panel. (Holes without a tunnel are the eel's.)
func _get_configuration_warnings() -> PackedStringArray:
	if target_level != "":
		return Gate.missing_target(target_level, target_gate)
	if tunnel in [&"", StringName(name.to_lower())] or get_parent() == null:
		return []
	var others := get_parent().get_children().filter(func(n: Node) -> bool: return n is Hole and n != self and n.get("tunnel") == tunnel)
	return [] if not others.is_empty() else ["No other hole next to it in the Scene panel has the tunnel \"%s\", so it leads nowhere." % tunnel]
