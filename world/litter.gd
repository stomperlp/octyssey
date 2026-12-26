@tool
class_name Litter
extends Node2D
## What people left in the sea and nobody can carry away: sherds, scraps of cloth, fishing nets,
## stone anchors. (Cups, jugs, baskets and amphorae are things to throw, see Pot.)
## The origin is on the floor (of a net: the middle of its upper edge; of cloth: its middle).
## Terrain is drawn over it, so put it a bit deeper to half bury it.
## A net can have bronze rings hanging from it, for tentacles to hold on to. Cloth drifts, and
## moves out of your way.
## `look` gives you another one of the same kind.

enum Kind { SHERDS, CLOTH, NET, ANCHOR }

const CLAY: Array[Color] = [Color(0.6, 0.4, 0.29), Color(0.7, 0.57, 0.42), Color(0.5, 0.33, 0.26)]
const PAINT := Color(0.33, 0.19, 0.16)
const LINEN: Array[Color] = [Color(0.86, 0.82, 0.7, 0.5), Color(0.76, 0.56, 0.44, 0.5), Color(0.55, 0.6, 0.68, 0.5)]
const TWINE: Array[Color] = [Color(0.66, 0.56, 0.38, 0.8), Color(0.54, 0.5, 0.38, 0.8), Color(0.6, 0.47, 0.33, 0.8)]
const WOOD := Color(0.5, 0.36, 0.24)
const STONE := Color(0.5, 0.5, 0.48)
const BRONZE := Color(0.76, 0.55, 0.28)
const PATINA := Color(0.34, 0.6, 0.52)
const GROWTH := Color(0.2, 0.42, 0.34, 0.9)
const MESH := 17.0  # px between the threads of a net
const DRIFT := Vector2(34.0, 22.0)  # how far cloth gets from its place by itself, in px
const RING_RADIUS := 12.0
const ROPE := 24.0  # what a ring hangs on

@export var kind := Kind.SHERDS:
	set(value):
		kind = value
		queue_redraw()
@export_range(0, 50) var look := 0:
	set(value):
		look = value
		queue_redraw()
@export var size := Vector2(180, 90):  ## of a net
	set(value):
		size = value
		queue_redraw()
@export_range(0, 6) var rings := 0:  ## hanging from a net
	set(value):
		rings = value
		queue_redraw()

var _t := randf() * TAU
var _until_drawn := 0.0
var _home := Vector2.ZERO
var _pushed := Vector2.ZERO  # how far cloth is from where it would be...
var _speed := Vector2.ZERO  # ...and how fast that changes


func _ready() -> void:
	_home = position
	z_index = -1 if kind == Kind.NET else -4
	set_process(not Engine.is_editor_hint() and kind in [Kind.CLOTH, Kind.NET])
	if Engine.is_editor_hint():
		return
	if kind == Kind.CLOTH:
		add_to_group(Water.ADRIFT)
	elif kind == Kind.NET:
		for i in rings:
			_add_ring(ring_at(i))


## Where a ring hangs, from the origin.
func ring_at(i: int) -> Vector2:
	var across := (i + 0.5) / rings
	return Vector2((across - 0.5) * size.x * 0.88, _edge(across) + ROPE + RING_RADIUS)


func _add_ring(at: Vector2) -> void:
	var circle := CircleShape2D.new()
	circle.radius = Terrain.HOOK_GRAB_RADIUS
	var shape := CollisionShape2D.new()
	shape.shape = circle
	var ring := StaticBody2D.new()
	ring.collision_layer = Player.LAYER_HOOKS
	ring.collision_mask = 0
	ring.position = at
	ring.add_child(shape)
	add_child(ring)


## How low the net hangs there, 0 at its left end and 1 at the right.
func _edge(across: float) -> float:
	return sin(across * PI) * size.y * 0.3 + size.y * (0.7 + 0.3 * sin(across * 9.0 + look))


## Something stirred the water, see Water.stir.
func nudge(push: Vector2) -> void:
	_speed += push


## Only what the water moves. Drawn ten times a second is enough for it.
func _process(delta: float) -> void:
	_t += delta
	if kind == Kind.CLOTH:
		_speed = Water.drag(_speed + Current.at(global_position) * Water.DRIFT_DRAG * delta - _pushed * 0.9 * delta, 1.4, delta)
		_pushed += _speed * delta
		position = _home + Vector2(sin(_t * 0.23), sin(_t * 0.41 + 1.0)) * DRIFT + _pushed
		rotation = sin(_t * 0.37) * 0.25 + clampf(_speed.x * 0.006, -0.7, 0.7)
	_until_drawn -= delta
	if _until_drawn <= 0.0:
		_until_drawn = 0.1
		if get_viewport_rect().grow(size.length() + 80.0).has_point((get_viewport_transform() * global_transform).origin):
			queue_redraw()


func _draw() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = look * 7 + kind
	match kind:
		Kind.SHERDS:
			_draw_sherds(random)
		Kind.CLOTH:
			_draw_cloth(random)
		Kind.NET:
			_draw_net(random)
		Kind.ANCHOR:
			_draw_anchor(random)


## What's left of a pot, some of it painted.
func _draw_sherds(random: RandomNumberGenerator) -> void:
	var color := CLAY[look % CLAY.size()]
	for i in random.randi_range(3, 6):
		var wide := random.randf_range(8.0, 17.0)
		var high := random.randf_range(7.0, 15.0)
		draw_set_transform(Vector2(random.randf_range(-26.0, 26.0), 0.0), random.randf_range(-0.35, 0.35))
		var piece := PackedVector2Array([Vector2(-wide * 0.5, 2), Vector2(-wide * random.randf_range(0.2, 0.5), -high * 0.7),
				Vector2(wide * random.randf_range(-0.1, 0.3), -high), Vector2(wide * 0.5, 2)])
		draw_colored_polygon(piece, color.darkened(random.randf() * 0.2))
		if random.randf() < 0.5:
			draw_line(piece[0].lerp(piece[1], 0.45), piece[3].lerp(piece[2], 0.45), PAINT, 2.5)
	draw_set_transform(Vector2.ZERO)
	_overgrow(random, Rect2(-24, -8, 48, 9))


## A torn piece of a sail. Hangs in the water like a jellyfish.
func _draw_cloth(random: RandomNumberGenerator) -> void:
	var color := LINEN[look % LINEN.size()]
	var wide := random.randf_range(20.0, 28.0)
	var body := PackedVector2Array()
	for i in 9:
		var way := i / 8.0
		body.append(Vector2((way - 0.5) * wide * 2.0, -20.0 - sin(way * PI) * 11.0 + sin(_t * 0.9 + way * 4.0) * 2.5))
	for i in 11:  # the torn end
		var way := 1.0 - i / 10.0
		body.append(Vector2((way - 0.5) * wide * 1.7 + sin(_t * 0.8 + way * 3.0) * 4.0, (24.0 if i % 2 == 0 else 13.0) + sin(_t * 1.1 + i * 1.3) * 3.0 + sin(i * 2.7 + look) * 5.0))
	draw_colored_polygon(body, color)
	for i in 4:  # folds
		var x := (i - 1.5) * wide * 0.45
		draw_line(Vector2(x, -22.0), Vector2(x * 0.85 + sin(_t * 0.8 + i) * 3.0, 9.0), Color(1, 1, 1, 0.13), 1.5)
	draw_line(body[0], body[1], Color(TWINE[0], 0.9), 3.0)


## Hangs between its two upper corners and is torn in places. Wood holds it up.
func _draw_net(random: RandomNumberGenerator) -> void:
	var color := TWINE[look % TWINE.size()]
	var columns := maxi(3, roundi(size.x / MESH))
	var rows := maxi(2, roundi(size.y / MESH))
	var points: Array[Vector2] = []
	for y in rows + 1:
		for x in columns + 1:
			var across := x / float(columns)
			var sag := sin(across * PI) * size.y * 0.3
			var sway := sin(_t * 0.5 + x * 0.35 + y * 0.5) * 3.0 * y / rows
			points.append(Vector2((across - 0.5) * size.x * (1.0 - 0.12 * y / rows) + sway,
					sag + y * size.y / rows * (0.7 + 0.3 * sin(across * 9.0 + look))))
	for y in rows + 1:
		for x in columns + 1:
			var from := points[y * (columns + 1) + x]
			for to: Vector2i in [Vector2i(x + 1, y), Vector2i(x, y + 1)]:
				var torn := random.randf() < 0.05 + 0.3 * y / rows
				if to.x <= columns and to.y <= rows and (y == 0 or not torn):
					draw_line(from, points[to.y * (columns + 1) + to.x], color, 3.0 if y == 0 and to.y == 0 else 1.3)
	for x in range(0, columns + 1, 4):
		draw_rect(Rect2(points[x] - Vector2(8, 4), Vector2(16, 8)), WOOD.darkened(0.12 * (x / 4 % 2)))
	for i in rings:
		var at := ring_at(i)
		var top := points[clampi(roundi((i + 0.5) / rings * columns), 0, columns)]
		draw_line(top, at - Vector2(0, RING_RADIUS), color.darkened(0.15), 3.0)
		draw_arc(at, RING_RADIUS, 0.0, TAU, 24, BRONZE, 4.5, true)
		draw_arc(at, RING_RADIUS, 0.4 + i, 1.5 + i, 8, PATINA, 4.5, true)


## A heavy slab with a hole for the rope, and two at the bottom for stakes.
func _draw_anchor(random: RandomNumberGenerator) -> void:
	draw_set_transform(Vector2(0, 5), random.randf_range(-0.45, 0.45))
	draw_colored_polygon(PackedVector2Array([Vector2(-30, 4), Vector2(-27, -26), Vector2(-13, -58), Vector2(-5, -64), Vector2(6, -63), Vector2(15, -56), Vector2(28, -24), Vector2(30, 4)]), STONE)
	draw_colored_polygon(PackedVector2Array([Vector2(-30, 4), Vector2(-27, -26), Vector2(-13, -58), Vector2(-5, -64), Vector2(-8, -54), Vector2(-20, -24), Vector2(-22, 4)]), STONE.lightened(0.1))
	for hole: Vector2 in [Vector2(1, -48), Vector2(-13, -12), Vector2(14, -12)]:
		draw_circle(hole, 6.0, Color(0.1, 0.13, 0.18))
	var rope := PackedVector2Array()
	for i in 9:
		var way := i / 8.0
		rope.append(Vector2(1.0 + way * 34.0, -48.0 - sin(way * PI) * 16.0 + way * way * 50.0))
	draw_polyline(rope, TWINE[look % TWINE.size()], 3.5)
	_overgrow(random, Rect2(-26, -50, 52, 48))
	_overgrow(random, Rect2(-28, -20, 56, 20))


## It's been down here for a while.
func _overgrow(random: RandomNumberGenerator, area: Rect2) -> void:
	for i in random.randi_range(1, 4):
		draw_circle(area.position + Vector2(random.randf(), random.randf_range(0.3, 1.0)) * area.size, random.randf_range(2.0, 4.5), GROWTH)
