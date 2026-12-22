class_name Snapper
extends Attacker
## Crab with one oversized claw. Rears it back over its shell, then swipes in
## front of it with a short step forward.
## Answer: back out of reach, jump it or slip behind it, then punish while the
## claw is stuck in the sand.

const ARM_REST := 0.35
const ARM_RAISED := -2.35
const ARM_DOWN := 0.42
const SWOOSH_TIME := 0.2

@export var step_speed := 270.0  ## the lunge forward that comes with the swipe
@export var step_time := 0.1

var _swoosh: Polygon2D
var _swoosh_t := 0.0
var _walk_t := 0.0


func _ready() -> void:
	super()
	# Crescent left behind by the claw, like the octopus's own slash
	_swoosh = Polygon2D.new()
	_swoosh.color = Color(1.0, 0.85, 0.7, 0.85)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		var a := lerpf(-1.9, 0.22, t)
		outer.append(Vector2.from_angle(a) * 72.0)
		inner.append(Vector2.from_angle(a) * lerpf(70.0, 40.0, sin(t * PI * 0.5)))
	inner.reverse()
	_swoosh.polygon = outer + inner
	_swoosh.position = weapon.position
	_swoosh.visible = false
	visual.add_child(_swoosh)


func _strike_speed() -> float:
	return step_speed if _phase_t < step_time and not _blocked_ahead() else 0.0


func _on_strike() -> void:
	_swoosh_t = SWOOSH_TIME


func _pose(delta: float) -> void:
	var squash := Vector2.ONE
	var ease_rate := minf(1.0, 14.0 * delta)
	match phase:
		Phase.WINDUP:
			# Quick rear-back, then a held, trembling pause: that's the readable bit
			var up := ease(minf(_progress() / 0.55, 1.0), 0.35)
			weapon.rotation = lerpf(ARM_REST, ARM_RAISED, up) + sin(_phase_t * 70.0) * 0.05 * _progress()
			weapon.scale = Vector2.ONE * lerpf(0.8, 1.1, up)
			squash = Vector2(1.0 - 0.1 * up, 1.0 + 0.14 * up)
			visual.rotation = lerpf(0.0, -0.16 * _dir, up)
		Phase.STRIKE:
			var down := ease(minf(_phase_t / 0.05, 1.0), 0.5)
			weapon.rotation = lerpf(ARM_RAISED, ARM_DOWN, down)
			weapon.scale = Vector2.ONE * 1.3
			squash = Vector2(1.18, 0.84)
			visual.rotation = 0.12 * _dir
		Phase.RECOVER:
			# Claw stuck in the sand, panting; pulls it back at the end
			var back := smoothstep(0.65, 1.0, _progress())
			weapon.rotation = lerpf(ARM_DOWN, ARM_REST, back)
			weapon.scale = Vector2.ONE * lerpf(1.15, 0.8, back)
			squash = Vector2(1.08, 0.9 + sin(_phase_t * 16.0) * 0.04)
			visual.rotation = lerpf(visual.rotation, 0.06 * _dir * (1.0 - back), ease_rate)
		_:
			if absf(velocity.x) > 5.0:
				_walk_t += delta * 16.0
			weapon.rotation = lerpf(weapon.rotation, ARM_REST + sin(_walk_t) * 0.06, ease_rate)
			weapon.scale = weapon.scale.lerp(Vector2.ONE * 0.8, ease_rate)
			visual.rotation = lerpf(visual.rotation, sin(_walk_t) * 0.05, ease_rate)
	visual.scale = Vector2(squash.x * _dir, squash.y)
	visual.position.y = _half.y * (1.0 - squash.y)  # keep its feet on the ground

	_swoosh_t = maxf(0.0, _swoosh_t - delta)
	_swoosh.visible = _swoosh_t > 0.0
	_swoosh.modulate.a = _swoosh_t / SWOOSH_TIME
