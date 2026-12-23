class_name OctoArm
extends RefCounted
## One of the eight arms of a big octopus (Radula): either it holds on to something, one
## step after the other as the body moves along, or it hangs down, or whoever it belongs
## to takes it over (`busy`) and puts the tip wherever it should be. Only for looks: what
## an arm does to you is up to its owner. Everything is in global coordinates.

const REACH := 128.0  # as far as it looks for something to hold on to
const STEP_AT := 46.0  # the foot is this far from where it should be: next step
const STEP_TIME := 0.11
const POINTS := 14

var line := Line2D.new()
var tip := Vector2.ZERO
var busy := false  ## the owner moves the tip
var gone := false  ## cut off
var share := 0.0  # where it sits, -1 (left) to 1 (right)
var _foot := Vector2.INF
var _from := Vector2.ZERO
var _step_t := 1.0
var _t := 0.0


func _init(place: float, color: Color, width: float) -> void:
	share = place
	_t = place * 7.0
	line.top_level = true
	line.width = width
	line.default_color = color
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	var taper := Curve.new()
	taper.add_point(Vector2(0.0, 1.0))
	taper.add_point(Vector2(1.0, 0.3))
	line.width_curve = taper


func is_stepping() -> bool:
	return _step_t < 1.0


## Call this every frame. `down` points from the body to the surface it's on, `ray` is a
## query for what counts as a surface.
func update(delta: float, body: Vector2, down: Vector2, velocity: Vector2, ray: PhysicsRayQueryParameters2D, space: PhysicsDirectSpaceState2D, may_step: bool) -> void:
	_t += delta
	if gone:
		tip = tip.lerp(body + down.rotated(-share * 1.2) * 16.0, minf(1.0, 14.0 * delta))
	elif not busy:
		ray.from = body
		ray.to = body + (down.rotated(-share * 1.15) + velocity * 0.0011).normalized() * REACH
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			# Nothing to hold on to: trails behind
			_foot = Vector2.INF
			_step_t = 1.0
			var rest := body + down.rotated(-share * 0.9) * 70.0 - velocity * 0.09 + Vector2(sin(_t * 5.0), cos(_t * 4.0)) * 5.0
			tip = tip.lerp(rest, minf(1.0, 12.0 * delta))
		else:
			var spot: Vector2 = hit["position"]
			if _foot == Vector2.INF or (_step_t >= 1.0 and _foot.distance_to(spot) > STEP_AT and (may_step or _foot.distance_to(body) > REACH)):
				_from = tip
				_foot = spot
				_step_t = 0.0
			if _step_t < 1.0:
				_step_t = minf(1.0, _step_t + delta / STEP_TIME)
				tip = _from.lerp(_foot, _step_t) - down * 14.0 * sin(_step_t * PI)
			else:
				tip = _foot
	else:
		_foot = Vector2.INF
		_step_t = 1.0
	_draw_from(body, down)


func _draw_from(body: Vector2, down: Vector2) -> void:
	var across := down.orthogonal()
	var root := body + down * 12.0 - across * share * 13.0
	var to := tip - root
	# Slack makes it bulge outward, and it's never quite still
	var bulge := across * -signf(share) * clampf(110.0 - to.length(), 8.0, 60.0) * 0.6 - down * 10.0
	var points := PackedVector2Array()
	for i in POINTS:
		var part := i / (POINTS - 1.0)
		var curve := 4.0 * part * (1.0 - part)
		var wave := to.orthogonal().normalized() * sin(_t * 6.0 - part * 7.0) * 3.5 * part * (1.0 - part) * 4.0
		points.append(root + to * part + bulge * curve * (0.35 if busy else 1.0) + wave)
	line.points = points
