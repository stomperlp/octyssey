class_name Arm
## One arm of the octopus. Each has its own key, cooldown and target, so it can hold
## several things at once, grapple with one arm while carrying with another, and
## so on. Two arms can grapple at once: hook onto two points and you hang between
## them (Terraria-style). Several arms can hold the same creature: bigger ones
## need more (see Carrying). Any number can be planted on the surface you're on (see
## Grips), each making you faster along it.
## This keeps track of one arm and draws it; Tentacles decides what it does.

enum State { IDLE, EXTEND, ATTACHED, HOLD, RETRACT }

const LINE_STEPS := 12
const WIND_STEPS := 14
const WIND_TIME := 0.16  # to wrap itself around something

var index := 0
var action: StringName
var tool := Tools.NONE
var state := State.IDLE
var cd := 0.0
var buffer_t := 0.0

# On its way out
var dir := Vector2.RIGHT
var length := 0.0
var reach := 0.0  # how far this throw goes
var target: Node2D = null  # what it's homing in on while it shoots out
var planting := false  # on its way into the surface we're on

# Holding on to a surface or a hook
var anchor := Vector2.ZERO
var normal := Vector2.ZERO
var surface := Vector2.ZERO  # which way the surface it's planted on (or pulling us to) is
var grappling := false  # attached to a hook/surface and hauling (or holding) the body
var on_hook := false  # grappled to a hook ring rather than a surface
var foot_from := Vector2.ZERO  # planted: it steps from here...
var foot_to := Vector2.ZERO  # ...to here
var foot_t := 1.0

# Holding a thing
var held: Node2D = null
var hold_t := 0.0
var near := 0.0  # closest we've been to what it holds
var pull_t := 0.0  # how long we've been pulling against it
var eat_t := 0.0  # how long the thing at our mouth has been chewed on
var charge_t := -1.0  # winding up to throw it for so long. Below 0: not
var clicks := 0  # and how far that is, see ThrowCharge
var caught_it_so := false  # winding up since we caught it, with the same press
var dribbles := false  # it has patted the ball down, and takes it again if you keep the key down
var grab_order := 0  # when several arms hold one creature, the first leads
var shown_id := 0  # last told to the HUD
var shown_carried := false

# Looks
var line: Line2D
var tip := Vector2.ZERO  # where the tip was last drawn, from us
var bend := Vector2.ZERO  # how far the middle hangs off the straight line; springy
var bend_v := Vector2.ZERO
var wrap := 0.0  # 0-1: how far it's wound around what it holds
var wave_t := 0.0


## Planted: take the current step a bit further, lifting off the surface on the way.
func move_foot(step: float, lift: float) -> void:
	foot_t = minf(foot_t + step, 1.0)
	var t := maxf(foot_t, 0.0)  # below zero: waiting for its turn
	anchor = foot_from.lerp(foot_to, t) if t < 1.0 else foot_to
	anchor += normal * sin(t * PI) * lift


## Gone at once, without reeling in first.
func vanish() -> void:
	state = State.IDLE
	length = 0.0
	tip = Vector2.ZERO
	line.visible = false


## Drawn as a curve whose middle lags behind on a spring, so it whips out, sags
## when slack and pulls straight when taut. The tip winds around what it holds and
## flattens against walls. `from` is where the octopus is, `longest` how far an arm
## stretches, `latched` whether it's hanging on to a big creature.
func draw(from: Vector2, longest: float, latched: bool, delta: float) -> void:
	line.visible = length > 0.0
	var end := dir * length
	var thing: Node2D = null
	if latched or state == State.ATTACHED:
		end = anchor - from
	elif state == State.HOLD and is_instance_valid(held):
		thing = held
		end = thing.global_position - from
	var moved := end - tip
	tip = end
	wave_t += delta * 14.0

	var along := end.normalized() if end.length() > 0.5 else Vector2.RIGHT
	var side := along.orthogonal() * _spin()
	var slack := clampf(1.0 - end.length() / longest, 0.0, 1.0)
	var rest := side * slack * 16.0
	if state == State.EXTEND:
		rest = side * 14.0
	elif latched or (grappling and state == State.ATTACHED):
		rest = Vector2.ZERO
	bend_v += ((rest - bend) * 420.0 - bend_v * 20.0) * delta - moved.limit_length(20.0) * 6.0
	bend = (bend + bend_v * delta).limit_length(26.0)

	var points := PackedVector2Array()
	var middle := end * 0.5 + bend
	for i in LINE_STEPS + 1:
		var t := float(i) / LINE_STEPS
		var curve := middle * 2.0 * t * (1.0 - t) + end * t * t
		points.append(curve + side * sin(wave_t - t * 7.0) * 2.0 * sin(t * PI))
	if thing != null and not thing is Snack:
		wrap = minf(1.0, wrap + delta / WIND_TIME)
		_wind_around(points, thing, end)
	elif state == State.ATTACHED and normal != Vector2.ZERO and not on_hook and not latched:
		var flat := normal.orthogonal() * signf(side.dot(normal.orthogonal()) + 0.01)
		points.append(end + flat * 7.0 + normal * 1.0)  # sucker pressed on the wall
		points.append(end + flat * 12.0 + normal * 4.0)
	line.points = points
	line.z_index = 1 if thing != null else 0


func _wind_around(points: PackedVector2Array, thing: Node2D, center: Vector2) -> void:
	var half: Vector2 = thing.call("half_size")
	var start := (-center).angle()
	points.resize(points.size() - 3)  # stop short of the middle, go round instead
	for i in WIND_STEPS + 1:
		var t := float(i) / WIND_STEPS * wrap
		var angle := start + _spin() * t * TAU * 1.15
		points.append(center + Vector2(cos(angle) * (half.x + 3.0), sin(angle) * (half.y * 0.55 + 1.0) + (t - 0.5) * 5.0))


## Every other arm bends and winds the other way.
func _spin() -> float:
	return 1.0 if index % 2 == 0 else -1.0
