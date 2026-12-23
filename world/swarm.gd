class_name Swarm
extends MultiMeshInstance2D
## A crowd of little octopuses, all in one node so there can be hundreds (`amount`). First
## some of them are only eyes in the dark (open_eyes), then they all run off along a path,
## climbing where it goes up (set_off). Placeholder for a proper animation: the look is
## in _figure, how they move in _process.

signal one_out  ## one of them got to the end

const RUN_SPEED := Vector2(170, 270)  # slowest and fastest
const CLIMB_SPEED := Vector2(50, 95)
const LANES := 150.0  # how far from the wall they still climb (on the back wall, that is)
const BUBBLES_EVERY := 0.12
const EYE_COLOR := Color(1.0, 0.85, 0.95)
const TINTS: Array[Color] = [
	Color(0.95, 0.55, 0.4), Color(0.7, 0.5, 0.95), Color(0.95, 0.75, 0.4), Color(0.5, 0.75, 0.95),
	Color(0.9, 0.45, 0.55), Color(0.55, 0.85, 0.65), Color(0.8, 0.7, 0.9),
]

@export var amount := 95
@export var set_off_within := 9.0  ## seconds until the last one is on its way

var _all: Array[Member] = []
var _going := false
var _eyes_t := -1.0
var _bubble_t := 0.0
var _eyes := Node2D.new()


class Member:
	var pos := Vector2.ZERO
	var path: PackedVector2Array = []
	var at := 0  # the point of the path it's heading for
	var wait := 0.0
	var run := 0.0
	var climb := 0.0
	var lane := 0.0
	var size := 1.0
	var grown := 0.0  # 0 to 1, as it comes out
	var turn := 0.0
	var t := 0.0
	var tint := Color.WHITE
	var hidden := false  # one of those that are eyes first


func _ready() -> void:
	multimesh = MultiMesh.new()
	multimesh.use_colors = true
	multimesh.mesh = _figure()
	# Eyes shine in the dark
	var bright := CanvasItemMaterial.new()
	bright.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_eyes.material = bright
	_eyes.draw.connect(_draw_eyes)
	add_child(_eyes)


## How many are still here.
func left() -> int:
	return _all.size() if _going or not _all.is_empty() else amount


func is_going() -> bool:
	return _going


## `spots`: where some of them hide, on the back wall. The rest come out of `home`.
func open_eyes(spots: PackedVector2Array, home: Vector2) -> void:
	_eyes_t = 0.0
	for i in amount:
		var one := Member.new()
		one.hidden = i < spots.size()
		one.pos = spots[i] if one.hidden else home + Vector2(randf_range(-8, 8), 0)
		one.wait = randf_range(0.0, 0.8) if one.hidden else set_off_within * pow(randf(), 1.5)
		one.run = randf_range(RUN_SPEED.x, RUN_SPEED.y)
		one.climb = randf_range(CLIMB_SPEED.x, CLIMB_SPEED.y)
		one.lane = LANES * pow(randf(), 1.3)
		one.size = randf_range(0.8, 1.1)
		one.t = randf() * TAU
		one.tint = (TINTS.pick_random() as Color).lerp(Color.WHITE, randf() * 0.2)
		_all.append(one)
	multimesh.instance_count = amount
	_show()


## Off they go: along the floor to `foot`, up the wall there to `top`, then to `end`.
func set_off(foot: Vector2, top: Vector2, end: Vector2) -> void:
	_going = true
	for one in _all:
		one.path = [
			Vector2(one.pos.x, foot.y),
			Vector2(foot.x + one.lane * 0.6 + 10.0, foot.y),
			Vector2(foot.x + one.lane, foot.y - 112.0),
			Vector2(foot.x + one.lane, top.y - 6.0),
			Vector2(top.x - 20.0, top.y),
			end,
		]


func _process(delta: float) -> void:
	if _eyes_t >= 0.0:
		_eyes_t += delta
		_eyes.queue_redraw()
	if not _going:
		return
	for i in range(_all.size() - 1, -1, -1):
		var one := _all[i]
		if one.wait > 0.0:
			one.wait -= delta
			continue
		one.grown = minf(1.0, one.grown + delta * 5.0)
		one.t += delta
		var to := one.path[one.at] - one.pos
		var climbing := to.y < -absf(to.x)
		# In fits and starts, each at its own pace
		var speed := (one.climb if climbing else one.run) * (1.0 + 0.45 * sin(one.t * 5.0))
		one.pos = one.pos.move_toward(one.path[one.at], speed * delta)
		if to.length() < 3.0:
			one.at += 1
			if one.at == one.path.size():
				_all.remove_at(i)
				one_out.emit()
				continue
		# Feet on the wall, or upright if it's climbing on the back wall
		var turn := (PI * 0.5 if one.lane < 24.0 else 0.25 * sin(one.t * 6.0)) if climbing else 0.0
		one.turn = lerp_angle(one.turn, turn, minf(1.0, 12.0 * delta))
	_show()
	_bubble_t -= delta
	if _bubble_t <= 0.0 and not _all.is_empty():
		_bubble_t = BUBBLES_EVERY
		var one := _all.pick_random() as Member
		if one.grown > 0.0:
			Puff.bubbles(get_parent(), to_global(one.pos - Vector2(0, 20)), 2)


func _show() -> void:
	multimesh.visible_instance_count = _all.size()
	for i in _all.size():
		var one := _all[i]
		var climbing := one.turn > 0.6
		var facing := -1.0 if climbing or (_going and one.at < one.path.size() and one.path[one.at].x < one.pos.x) else 1.0
		var squash := 1.0 + 0.12 * sin(one.t * 14.0)
		var hop := Vector2(0, -7.0 * absf(sin(one.t * 9.0))) if one.grown > 0.0 and absf(one.turn) < 0.05 else Vector2.ZERO
		multimesh.set_instance_transform_2d(i, Transform2D(one.turn, Vector2(facing, squash) * one.size * maxf(one.grown, 0.001), 0.0, one.pos + hop))
		multimesh.set_instance_color(i, one.tint)


## They open one pair after the other, and blink.
func _draw_eyes() -> void:
	for i in _all.size():
		var one := _all[i]
		if not one.hidden or one.grown > 0.0 or _eyes_t < one.t * 0.2:
			continue
		var shut := fmod(_eyes_t + one.t, 1.7) > 1.6
		for side: float in [-5.0, 5.0]:
			var size := Vector2(4.0, 1.0 if shut else 6.0)
			_eyes.draw_rect(Rect2(one.pos + Vector2(side, -30) - size * 0.5, size), EYE_COLOR)


## The same shape as a Sibling, in white, so that each can have its color.
static func _figure() -> ArrayMesh:
	var skin := PackedVector2Array([
		Vector2(-9, -44), Vector2(9, -44), Vector2(14, -38), Vector2(14, -9), Vector2(11, 0), Vector2(7, -6), Vector2(3, 0),
		Vector2(0, -6), Vector2(-3, 0), Vector2(-7, -6), Vector2(-11, 0), Vector2(-14, -9), Vector2(-14, -38),
	])
	var eye := PackedVector2Array([Vector2(4, -36), Vector2(8, -36), Vector2(8, -30), Vector2(4, -30)])
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for part: Array in [[skin, Color.WHITE], [eye, Color(0.12, 0.06, 0.12)]]:
		var shape: PackedVector2Array = part[0]
		for corner in Geometry2D.triangulate_polygon(shape):
			points.append(shape[corner])
			colors.append(part[1])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return mesh
