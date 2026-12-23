class_name HoopMaker
## Thinks up hoops for a room, harder and harder ones. It starts from a throw: somewhere
## you can stand, a direction you can throw in, and how a pebble flies from there. The
## hoop goes somewhere along that, so there's always a way to hit it.

const HOOP := preload("res://world/hoop.tscn")
const AIMS: Array[Vector2] = [Vector2(1, 0), Vector2(-1, 0), Vector2(1, -1), Vector2(-1, -1), Vector2(0, -1)]
const STANDING := 20.5  # from your feet to your middle
const HOLD_DISTANCE := 46.0  # pebbles start this far from you
const STEP := 1.0 / 60.0
const TRIES := 200
const RUN_SPEED := 190.0  # (see Player)
const CLIMB_SPEED := 160.0  # from platform to platform
const NEAR := 60.0  # more than a pebble and a hoop move in one frame
const TIME_TO_AIM := 2.4  # pick up a pebble, wait for the moment, throw

var stands: Array[Vector2] = []  # everywhere you can stand
var _terrain: Terrain
var _area: Rect2
var _off_limits: Rect2
var _rng: RandomNumberGenerator
var _last_from := Vector2.INF  # where you probably still are


## `area`: where hoops may be. `off_limits`: a part of the room that's closed off.
func _init(terrain: Terrain, area: Rect2, off_limits := Rect2(), rng := RandomNumberGenerator.new()) -> void:
	_terrain = terrain
	_area = area
	_off_limits = off_limits
	_rng = rng
	for cell in terrain.get_used_cells():
		var top := terrain.to_global(terrain.map_to_local(cell)) - Vector2(0, 16)
		if terrain.kind_at(top + Vector2(0, 16)) in ["solid", "plank"] and terrain.kind_at(top - Vector2(0, 16)) == "" \
				and terrain.kind_at(top - Vector2(0, 48)) == "" and not off_limits.has_point(top - Vector2(0, 16)):
			stands.append(top - Vector2(0, STANDING))


## How hard the `n`th one is, from 0 to 1. Rises quickly at first and never quite gets there.
static func difficulty(n: float) -> float:
	return 1.0 - exp(-n / 20.0)


## The `n`th hoop (from 0), well away from `last`. Asleep; add it to the room and wake() it.
func make(n: float, last := Vector2.INF) -> Hoop:
	var hard := difficulty(n)
	var hoop := HOOP.instantiate() as Hoop
	hoop.awake = false
	hoop.size = lerpf(1.1, 0.55, hard)
	var time := lerpf(18.0, 7.0, hard)
	_set_moving(hoop, n, hard)
	for calmer in 5:
		for i in TRIES:
			var aim: Vector2 = AIMS[_rng.randi() % AIMS.size()]
			var from: Vector2 = stands[_rng.randi() % stands.size()]
			var lift := _rng.randf_range(40.0, 110.0) if _rng.randf() < hard else 0.0  # jumping
			var flight := path(from - Vector2(0, lift), aim)
			var far := lerpf(110.0, 300.0, hard) * _rng.randf_range(0.8, 1.5)
			for step in range(1, flight.size()):
				if flight[step].distance_to(from) < far:
					continue
				if (last == Vector2.INF or flight[step].distance_to(last) > 220.0 or i > TRIES / 2) and _fits(hoop, flight[step]):
					hoop.position = flight[step]
					hoop.rotation = (flight[step] - flight[step - 1]).angle() + _rng.randf_range(-0.6, 0.6) * hard
					hoop.time_limit = maxf(time, _time_to_get_there(from))
					if share_of_hits(hoop, flight) <= 0.0:
						break
					_last_from = from
					hoop.way = {"from": from, "aim": aim, "lift": lift}
					return hoop
				break
		# Nowhere to be found: moving less, it fits in more places
		hoop.move_by *= 0.5
		hoop.circle *= 0.5
	push_error("No room for a hoop")
	return hoop


## How many of the moments it's there are good ones for this throw, from 0 to 1. (Before
## it starts moving: where it is now is taken as its home.)
static func share_of_hits(hoop: Hoop, flight: PackedVector2Array) -> float:
	# Only the part of the flight that comes near anywhere the hoop goes
	var reach := Hoop.OPENING * hoop.size + hoop.move_by.length() + hoop.circle * 2.0 + NEAR
	var near := range(flight.size()).filter(func(i: int) -> bool: return flight[i].distance_to(hoop.position) < reach)
	if near.is_empty():
		return 0.0
	var good := 0
	var all := 0
	for start in range(0, int(hoop.time_limit * 60.0) - flight.size(), 6):
		all += 1
		var before := Vector2.INF
		for i in range(near[0], near[-1] + 1):
			var time := (start + i) / 60.0
			var turned := hoop.rotation + deg_to_rad(hoop.turn_speed) * time
			var now := (flight[i] - hoop.position - hoop.drift(time)).rotated(-turned) / hoop.size
			if before != Vector2.INF and Hoop.goes_through(before, now):
				good += 1
				break
			before = now
	return good / maxf(all, 1.0)


## The least it takes from where the last throw was. No hoop closes sooner than that.
func _time_to_get_there(from: Vector2) -> float:
	if _last_from == Vector2.INF:
		return 0.0
	return absf(from.x - _last_from.x) / RUN_SPEED + maxf(_last_from.y - from.y, 0.0) / CLIMB_SPEED + TIME_TO_AIM


## Where a pebble goes that's thrown from here, frame by frame, until it hits something.
func path(from: Vector2, aim: Vector2) -> PackedVector2Array:
	var at := from + aim.normalized() * HOLD_DISTANCE + (Vector2(0, 6) if aim.y == 0.0 else Vector2.ZERO)
	var speed := aim.normalized() * 720.0 * Pebble.THROW_BOOST + Vector2(0, -60)
	var out := PackedVector2Array()
	var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity") * Pebble.SINK
	var drag: float = ProjectSettings.get_setting("physics/2d/default_linear_damp") + Pebble.DRAG
	for i in 80:
		var kind := _terrain.kind_at(at)
		if kind in ["solid", "slick", "spikes"] or (kind == "plank" and speed.y > 0.0):
			break
		out.append(at)
		speed = speed * (1.0 - drag * STEP) + Vector2(0, gravity * STEP)
		at += speed * STEP
	return out


## Only the first holds still. Then they drift, and soon they circle and turn as well.
func _set_moving(hoop: Hoop, n: float, hard: float) -> void:
	hoop.move_time = lerpf(2.2, 1.0, hard)
	if n >= 1.0:
		var far := lerpf(60.0, 190.0, hard)
		if n >= 4.0 and _rng.randf() < 0.4:
			hoop.circle = far * 0.45
		else:
			hoop.move_by = Vector2.from_angle(_rng.randf_range(0.0, TAU)) * far
	if n >= 7.0 and _rng.randf() < 0.4:
		hoop.turn_speed = lerpf(20.0, 70.0, hard) * (1.0 if _rng.randf() < 0.5 else -1.0)


## Room for it everywhere it goes?
func _fits(hoop: Hoop, at: Vector2) -> bool:
	var radius := (Hoop.OPENING + 12.0) * hoop.size
	for i in 12:
		var there := at + hoop.drift(hoop.move_time * i / 6.0)
		if _off_limits.grow(radius).has_point(there) or not _area.has_point(there):
			return false
		for corner: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(0.7, 0.7), Vector2(-0.7, 0.7), Vector2(0.7, -0.7), Vector2(-0.7, -0.7)]:
			if _terrain.kind_at(there + corner * radius) != "":
				return false
	return true
