class_name Slash
extends Polygon2D
## The slash: the tool that cuts (see Tools), and the white shape you see of it. What it
## does to the octopus itself (the bounce) is in here too. Its numbers are on
## the Player node, under "Slash".

const State := Player.State
const REACH := Vector2(42, 44)  # how far it sits from the body
const FADE_TIME := 0.12
const AWAY := 0.35  # what it hits also flies off away from us, this much compared to where we slash
const LANES := 5  # it's cut into this many strips, and each stops at the first wall

var cooldown := 0.0
var buffer_t := 0.0  # its key was pressed: slash as soon as we can
var active_t := 0.0  # it still hits for this long
var fade_t := 0.0  # and is seen for this long
var direction := Vector2.RIGHT
var shape := RectangleShape2D.new()
var query := PhysicsShapeQueryParameters2D.new()
var _hitting := false  # in this very moment
var _connected := false  # this slash has already hit something
var _hit_ids: Array[int] = []
var _areas: Array[Rect2] = []  # what it reaches in this moment
var _wall_ray := PhysicsRayQueryParameters2D.new()

@onready var _player: Player = get_parent()


func _ready() -> void:
	visible = false
	query.shape = shape
	query.collision_mask = Player.LAYER_ENEMIES | Player.LAYER_HAZARDS | Player.LAYER_PROPS | Player.LAYER_BREAKABLE
	query.collide_with_areas = true
	_wall_ray.collision_mask = Player.SOLID


func tick(delta: float) -> void:
	cooldown -= delta
	buffer_t -= delta


## Slashes if its key was pressed a moment ago and nothing's in the way of it: still
## recovering, behind the shield, or mouth full.
func try_pressed() -> void:
	if buffer_t <= 0.0 or cooldown > 0.0 or _player.shield.is_up or _player.carrying.is_eating():
		return
	buffer_t = 0.0
	cooldown = _player.attack_cooldown
	_player._float_blocked = true  # slashing cancels the glide (press jump again to glide on)
	active_t = _player.attack_active_time
	_hit_ids.clear()
	_connected = false
	_aim()
	_show()


## Up or down if you hold that (also into the surface you're on), or else ahead.
func _aim() -> void:
	var iy := _player._input_y()
	# On the ground, down only counts as a deliberate press: not while running, and not with
	# a slightly tilted stick
	if iy > 0 and _player.is_on_floor() and (_player._input_x() != 0 or not _player._down_held()):
		iy = 0
	direction = Vector2(0, iy) if iy != 0 else Vector2(_player.facing, 0)


func _size() -> Vector2:
	return Vector2(64, 40) if direction.x != 0.0 else Vector2(48, 60)


## Checks its area every frame it is active, hitting each target once.
func update(delta: float) -> void:
	_hitting = active_t > 0.0
	if not _hitting:
		return
	active_t -= delta
	_areas = _reachable()
	for area in _areas:
		shape.size = area.size
		query.transform = Transform2D(0.0, area.get_center())
		Glow.cut_in(get_tree(), area)
		for found in get_world_2d().direct_space_state.intersect_shape(query, 16):
			var target := found["collider"] as Object
			if is_instance_valid(target) and target.get_instance_id() not in _hit_ids:
				_hit_ids.append(target.get_instance_id())
				_hit(target)


## Its whole area if nothing's in the way. Or else what's left of each strip, up to the wall
## (and a little into it, so it still hits one that breaks).
func _reachable() -> Array[Rect2]:
	var from := _player.global_position
	var along := direction.abs()
	var across := Vector2(along.y, along.x)
	var size := _size()
	var near := REACH.dot(along) - size.dot(along) * 0.5
	var far := near + size.dot(along)
	var wide := size.dot(across) / LANES
	var strips: Array[Rect2] = []
	var whole := true
	for i in LANES:
		var beside := across * wide * (i - (LANES - 1) * 0.5)
		var free := 0.0
		if _first_wall(from, from + beside).is_empty():
			free = minf(_way_to(from + beside, from + beside + direction * far) + 2.0, far)
		whole = whole and free >= far
		if free > near:
			var a := from + beside + direction * near - across * wide * 0.5
			strips.append(Rect2(a, direction * (free - near) + across * wide).abs())
	if whole:
		return [Rect2(from + direction * REACH - size * 0.5, size)]
	return strips


## How far it is to the first wall on the way, or all the way.
func _way_to(from: Vector2, to: Vector2) -> float:
	var wall := _first_wall(from, to)
	return from.distance_to(to if wall.is_empty() else wall["position"])


## What a ray finds, or nothing.
func _first_wall(from: Vector2, to: Vector2) -> Dictionary:
	_wall_ray.from = from
	_wall_ray.to = to
	return get_world_2d().direct_space_state.intersect_ray(_wall_ray) if from != to else {}


func _hit(target: Object) -> void:
	# Something you've got hold of (carried, or latched onto) doesn't push you
	# back: no pogo
	var held := not _player.carrying.arms_on(target).is_empty()
	var grabbed := held or _player.is_riding(target as Node2D)
	if target.has_method("take_hit"):
		target.call("take_hit", Debug.hit(_player.attack_damage), _knocks(target as Node2D))
		_push_back(true, not grabbed)
	elif target is Breakable:
		if (target as Breakable).strike(Breakable.Kind.NORMAL):
			Game.hit_stop(0.05)
			_player.shake(4.0)
		_push_back(false, true)
	elif target.has_method("slash_hit"):
		# Pebbles: knocked flying like a throw (but not one you're carrying)
		if held:
			return
		var launch := _knocks(target as Node2D) * _player.pebble_hit_speed
		if direction.x != 0.0:
			launch.y -= 60.0
			if _player.is_on_floor():
				launch.y = minf(launch.y, -60.0)  # not into the floor
		target.call("slash_hit", launch)
		_push_back(false, not grabbed)
		Game.hit_stop(0.03)
		_player.shake(2.0)
	elif target is Node and (target as Node).is_in_group("pogo"):
		_push_back(false, true)


## Which way that sends it: where we slash, and a little away from us. What somebody threw at us
## goes straight back, or it would fly over their head.
func _knocks(target: Node2D) -> Vector2:
	if target is Pebble and (target as Pebble).thrower != null:
		return direction
	return (direction + (target.global_position - _player.global_position).normalized() * AWAY).normalized()


## It hit something: we bounce off what's below us. Other than that, hitting never changes
## how you move: you keep your speed and can steer all the way through.
func _push_back(hit_enemy: bool, pushes: bool) -> void:
	if pushes and direction == Vector2.DOWN:
		if not _connected:
			_player._pogo()
	_connected = true
	if hit_enemy:
		_player.add_ink(_player.ink_per_hit)
		Game.hit_stop(0.05)
		_player.shake(4.0)


## Cut short, by the shield.
func cancel() -> void:
	active_t = 0.0
	buffer_t = 0.0
	fade_t = 0.0
	visible = false


## What it hits right now, see Hitbox.
func hitboxes() -> Array[Hitbox]:
	var live: Array[Hitbox] = []
	if _hitting:
		for area in _areas:
			var box := Hitbox.box(area.get_center(), area.size)
			box.kind = Hitbox.Kind.YOURS
			live.append(box)
	return live


# ---------------------------------------------------------------- looks

## Round, but cut off where a wall stops it.
func _show() -> void:
	var half := _size() * 0.5
	var points := PackedVector2Array()
	for i in 16:
		var angle := TAU * i / 16.0
		points.append(direction * REACH + Vector2(cos(angle) * half.x, sin(angle) * half.y))
	_areas = _reachable()
	var corners := PackedVector2Array()
	var pieces: Array[PackedInt32Array] = []
	for area in _areas:
		var box := Rect2(area.position - _player.global_position, area.size)
		for piece in Geometry2D.intersect_polygons(points, [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]):
			pieces.append(PackedInt32Array(range(corners.size(), corners.size() + piece.size())))
			corners.append_array(piece)
	polygon = corners
	polygons = pieces
	visible = true
	fade_t = FADE_TIME


func fade(delta: float) -> void:
	if fade_t > 0.0:
		fade_t -= delta
		modulate.a = fade_t / FADE_TIME
	else:
		visible = false
