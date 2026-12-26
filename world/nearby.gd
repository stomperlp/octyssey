@tool
class_name Nearby
extends Node2D
## What's in here only exists while you're near it. That's what lets a room be huge: the
## creatures, corals and pictures far away cost nothing.
##
## In the editor it's a node like any other: drag things in, move them, change them. When the
## room is saved, everything in here is marked as a placeholder (addons/room_hints does that),
## so the game knows what goes where without loading any of it.
##
## In the game: a bit before something comes into view, its scene is loaded in the background,
## then it's made, a few things each frame. Once you're far away it's gone again, and so are
## its pictures if nothing else uses them. Whatever died or got eaten stays that way until you
## leave the room. A creature that got away keeps its health.
##
## Not for what other things need to find at any time: gates, save holes, tunnels, pickups,
## breakable walls. Those stay directly in the room.

const PLACED := &"placed"  # marks what was put here in the editor, see is_placed
const CELL := 1024.0  # px. Things are looked up by where they are, so more of them don't cost more
const AHEAD := 2.5  # loaded this many margins away from the view...
const LEFT_BEHIND := 1.7  # ...and gone again when they're this many away
const MAKE_TIME := 1500  # microseconds per frame for making things that aren't in view yet
const LOOK_EVERY := 0.2  # seconds...
const LOOK_AFTER := 48.0  # ...or px
const JUMP := 700.0  # the view moved this far at once: you came in, or teleported

## How far out of view something is made, in px. Whatever others stand on needs more than what
## stands on it.
@export_range(100.0, 3000.0, 10.0) var margin := 450.0


class Thing:
	var name := &""
	var scene := ""
	var values := {}
	var area := Rect2()  # where it can be when nobody has touched it
	var node: Node2D  # null: not there right now
	var gone := false  # dead, eaten, broken...
	var back_at := INF  # ...until then
	var health := 0  # of a creature that has been hurt


static var _spent := 0  # microseconds, by all of them in this frame
static var _spent_in := -1

var things: Array[Thing] = []
var _cells := {}  # Vector2i -> Array[Thing]
var _here: Array[Thing] = []
var _scenes := {}  # path -> PackedScene, or null while it's loading
var _t := 0.0
var _look_t := 0.0
var _looked_from := Vector2.INF
var _busy := false  # there's more to make


## Was it put into the room in the editor (or did it just fall out of somebody)?
static func is_placed(thing: Node) -> bool:
	return thing.owner != null or thing.has_meta(PLACED)


func _ready() -> void:
	set_physics_process(not Engine.is_editor_hint())
	if Engine.is_editor_hint():
		return
	add_to_group("nearby")
	for child in get_children():
		if child is InstancePlaceholder:
			_note(child as InstancePlaceholder)
			child.free()


func _note(from: InstancePlaceholder) -> void:
	var thing := Thing.new()
	thing.name = from.name
	thing.scene = from.get_instance_path()
	thing.values = from.get_stored_values()
	var at: Vector2 = thing.values.get("position", Vector2.ZERO)
	var size: Vector2 = thing.values.get("size", Vector2.ZERO)
	thing.area = Rect2(at, Vector2.ZERO).grow_individual(size.x * 0.5, size.y, size.x * 0.5, size.y)
	thing.area = thing.area.grow_side(SIDE_LEFT, thing.values.get("roam_distance", 0.0)).grow_side(SIDE_RIGHT, thing.values.get("roam_distance", 0.0))
	things.append(thing)
	for cell in _cells_in(thing.area):
		if not _cells.has(cell):
			_cells[cell] = [] as Array[Thing]
		(_cells[cell] as Array[Thing]).append(thing)


func _cells_in(area: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var from := Vector2i((area.position / CELL).floor())
	var to := Vector2i((area.end / CELL).floor())
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			out.append(Vector2i(x, y))
	return out


func _physics_process(delta: float) -> void:
	_t += delta
	_look_t -= delta
	var view := _view()
	if _busy or _look_t <= 0.0 or view.get_center().distance_to(_looked_from) > LOOK_AFTER:
		look(view)


## What's on the screen. (The camera may not have caught up with you yet.)
func _view() -> Rect2:
	var view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()
	var player := get_tree().get_first_node_in_group("player") as Player
	if player != null and not view.has_point(player.global_position):
		view.position = player.global_position - view.size * 0.5
	return global_transform.affine_inverse() * view


## Makes what's near and lets go of what isn't. `all_now` doesn't leave anything for later.
func look(view := _view(), all_now := false) -> void:
	all_now = all_now or view.get_center().distance_to(_looked_from) > JUMP
	_looked_from = view.get_center()
	_look_t = LOOK_EVERY
	_busy = false
	_let_go(view.grow(margin * LEFT_BEHIND))
	var near := view.grow(margin)
	var ahead := view.grow(margin * AHEAD)
	var needed := {}
	var seen := {}
	for cell in _cells_in(ahead):
		for thing: Thing in _cells.get(cell, []):
			if seen.has(thing) or not ahead.intersects(thing.area, true):
				continue
			seen[thing] = true
			needed[thing.scene] = true
			if thing.node != null or (thing.gone and _t < thing.back_at):
				continue
			if near.intersects(thing.area, true):
				_make_soon(thing, all_now or view.intersects(thing.area, true))
			elif not _scenes.has(thing.scene):
				Background.ask_for(thing.scene)
				_scenes[thing.scene] = null
	for thing in _here:
		needed[thing.scene] = true
	for path: String in _scenes.keys():
		if not needed.has(path) and _scenes[path] != null:
			_scenes.erase(path)  # its pictures go with it, unless something else still uses them


func _make_soon(thing: Thing, right_now: bool) -> void:
	if not right_now:
		if not _is_loaded(thing.scene) or _time_is_up():
			_busy = true
			return
	var started := Time.get_ticks_usec()
	_make(thing)
	_spent += Time.get_ticks_usec() - started


static func _time_is_up() -> bool:
	if _spent_in != Engine.get_physics_frames():
		_spent_in = Engine.get_physics_frames()
		_spent = 0
	return _spent >= MAKE_TIME


func _is_loaded(path: String) -> bool:
	if not _scenes.has(path):
		Background.ask_for(path)
		_scenes[path] = null
	if _scenes[path] == null and Background.is_ready(path):
		_scenes[path] = Background.fetch(path)
	return _scenes[path] != null


## The scene of a thing. Waits for it if it has to.
func _scene(path: String) -> PackedScene:
	if not _is_loaded(path):
		_scenes[path] = Background.fetch(path)
	return _scenes[path]


func _make(thing: Thing) -> void:
	var node := _scene(thing.scene).instantiate() as Node2D
	for what: StringName in thing.values:
		node.set(what, thing.values[what])
	node.name = thing.name
	node.set_meta(PLACED, true)
	var grown := thing.gone
	thing.node = node
	thing.gone = false
	thing.back_at = INF
	_here.append(thing)
	add_child(node)
	if node is Creature and thing.health > 0:
		(node as Creature).health = thing.health
	node.tree_exiting.connect(_on_left.bind(thing))
	if grown and node is Pebble:
		Puff.silt(self, node.global_position, 5, Vector2(6, 2))


## It died, got eaten or broke.
func _on_left(thing: Thing) -> void:
	if thing.node is Pebble and (thing.node as Pebble).grows_back():
		thing.back_at = _t + Pebble.GROW_BACK_TIME
	thing.node = null
	thing.gone = true
	thing.health = 0
	_here.erase(thing)


## Both where it is and where it belongs have to be far away, and nobody may be holding it.
func _let_go(far: Rect2) -> void:
	for thing: Thing in _here.duplicate():
		var node := thing.node
		if far.intersects(thing.area, true) or far.has_point(node.position) or _is_in_use(node):
			continue
		if node is Creature:
			var health := (node as Creature).health
			thing.health = health if health < (node as Creature).max_health else 0
		elif node is Snack and not node.visible:  # eaten
			thing.gone = true
			thing.back_at = _t + (node as Snack).respawn_time
		node.tree_exiting.disconnect(_on_left)
		thing.node = null
		_here.erase(thing)
		node.queue_free()


func _is_in_use(node: Node2D) -> bool:
	if node is Creature and (node as Creature).arms_on > 0:
		return true
	return node.has_method("is_held") and node.call("is_held")


## Nothing in here any more, and nothing comes back. For tests.
func clear() -> void:
	for thing: Thing in _here.duplicate():
		thing.node.free()
	things.clear()
	_cells.clear()


## Everything at once, for tests.
func make_all() -> void:
	set_physics_process(false)
	for thing in things:
		if thing.node == null and not thing.gone:
			_make(thing)


# ---------------------------------------------------------------- in the editor

## Called before a room is saved: everything in here becomes a placeholder.
func mark() -> void:
	for child in get_children():
		if child.scene_file_path != "" and child.owner == owner:
			child.set_scene_instance_load_placeholder(true)


func _get_configuration_warnings() -> PackedStringArray:
	for child in get_children():
		if child.scene_file_path == "":
			return ["%s isn't a scene of its own, so it's there all the time. Only scenes (.tscn) that you drag in are made when you get near them." % child.name]
	return []
