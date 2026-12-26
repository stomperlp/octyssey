class_name MapMaker
extends Node
## Notes what you've seen while you explore: the open water around the octopus, as far as the
## screen goes. It doesn't look through rock or around corners, so what's behind a wall only turns
## up once you're where you can see it, and what's behind a breakable one or a shut door once
## that's open. The rest is dark (Unseen) and not on the map (WorldMap).
## Every Level has one of these. In a level that's `open`, corners don't hide anything.

const REACH := Vector2i(20, 11)  # tiles to each side, at least...
const FURTHEST := Vector2i(46, 28)  # ...and at most, when the camera shows more
const AHEAD := 4  # tiles around what's on the screen, so nothing appears in front of your eyes
const AROUND_CORNERS := 3  # tiles you still see from where the view ends
const STEP := 2  # look again after this many tiles...
const EVERY := 0.5  # ...or seconds: something may have opened
const NEIGHBORS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const EIGHTHS: Array[Array] = [  # of a circle: [what a step out is, what a step aside is]
	[Vector2i.UP, Vector2i.LEFT], [Vector2i.UP, Vector2i.RIGHT], [Vector2i.DOWN, Vector2i.LEFT], [Vector2i.DOWN, Vector2i.RIGHT],
	[Vector2i.LEFT, Vector2i.UP], [Vector2i.LEFT, Vector2i.DOWN], [Vector2i.RIGHT, Vector2i.UP], [Vector2i.RIGHT, Vector2i.DOWN]]

var here := Vector2i.ZERO  ## the tile you're in, counted from the room's top left

var _level: Level
var _room: Dictionary
var _origin := Vector2i.ZERO
var _terrain: Terrain
var _looked_at := Vector2i.MAX
var _view := Rect2i()  # what was in reach the last time
var _wait := 0.0
var _unseen: Unseen
var _shut_now := {}


func _init(level: Level) -> void:
	_level = level
	name = "MapMaker"


func _ready() -> void:
	add_to_group("map_maker")
	var area := _level.terrain.get_used_rect()
	_origin = area.position
	_room = WorldMap.enter(_level.scene_file_path.get_file(), _level.title, area.size)
	_terrain = _level.terrain
	_unseen = Unseen.new(_room, _terrain)
	add_child(_unseen)


func _physics_process(delta: float) -> void:
	here = _tile(_level.player.global_position)
	_wait -= delta
	var moved := (here - _looked_at).abs()
	var view := _in_reach()
	var turned := (view.position - _view.position).abs() + (view.end - _view.end).abs()
	if _wait <= 0.0 or maxi(moved.x, moved.y) >= STEP or maxi(turned.x, turned.y) >= STEP * 2:
		_wait = EVERY
		var arriving := _looked_at == Vector2i.MAX
		_looked_at = here
		_view = view
		_look(arriving)


## What's on the screen, and a bit more. (The debug view can show far more than you'd ever see.)
func _in_reach() -> Rect2i:
	var view := Rect2i(here - REACH, REACH * 2 + Vector2i.ONE)
	if Debug.scope == 1.0:
		var screen := get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
		var shown := Rect2i(_tile(screen.position), Vector2i.ONE).expand(_tile(screen.end)).grow(AHEAD)
		if shown.has_point(here):  # (or else the camera hasn't caught up with you yet)
			view = view.merge(shown).intersection(Rect2i(here - FURTHEST, FURTHEST * 2 + Vector2i.ONE))
	return view.intersection(Rect2i(Vector2i.ZERO, _room["size"]))


func _look(at_once: bool) -> void:
	_shut_now = _shut()
	if not _view.has_point(here) or _terrain.is_rock(here + _origin):
		return
	var found := {here: true}
	if not _level.open:
		for eighth in EIGHTHS:
			_look_along(eighth[0], eighth[1], 1, 0.0, 1.0, found)
	var tiles: Array[Vector2i] = []
	tiles.assign(found.keys())
	_spread(tiles, found, -1 if _level.open else AROUND_CORNERS)
	_unseen.reveal(WorldMap.see(_room, tiles), at_once)
	_note_spots(found)


## One eighth of all you can see from here, row by row outwards, between two slopes. Something in
## the way splits it: what's beside that goes on by itself (this is called shadowcasting).
func _look_along(out: Vector2i, aside: Vector2i, from_row: int, from_slope: float, to_slope: float, found: Dictionary) -> void:
	var start := from_slope
	for row in range(from_row, maxi(FURTHEST.x, FURTHEST.y) + 1):
		if not _view.has_point(here + out * row):
			return
		var was_blocked := false
		for column in range(maxi(0, floori(start * row + 0.5)), ceili(to_slope * row - 0.5) + 1):
			var tile := here + out * row + aside * column
			if not _view.has_point(tile):
				break
			if _is_blocked(tile):
				if not was_blocked and column > 0 and (column - 0.5) / row > start:
					_look_along(out, aside, row + 1, start, (column - 0.5) / (row + 0.5), found)
				was_blocked = true
				start = (column + 0.5) / (row - 0.5)
			else:
				found[tile] = true
				was_blocked = false
		if was_blocked or start >= to_slope:
			return


func _is_blocked(tile: Vector2i) -> bool:
	return _terrain.is_rock(tile + _origin) or _shut_now.has(tile)


## Adds the open water around these tiles, this many steps far. -1: as far as it goes.
func _spread(tiles: Array[Vector2i], found: Dictionary, steps: int) -> void:
	var next := 0
	while next < tiles.size() and steps != 0:
		steps -= 1
		for i in range(next, tiles.size()):
			for way in NEIGHBORS:
				var tile := tiles[i] + way
				if not found.has(tile) and _view.has_point(tile) and not _is_blocked(tile):
					found[tile] = true
					tiles.append(tile)
			next = i + 1


## Tiles behind which you can't see for now: walls to break, and doors.
func _shut() -> Dictionary:
	var out := {}
	for body: Node2D in get_tree().get_nodes_in_group("shuts"):
		var shape := body.get_node("CollisionShape2D") as CollisionShape2D
		if shape.disabled or body.is_queued_for_deletion():
			continue
		var box := (shape.global_transform * shape.shape.get_rect()).grow(-4.0)
		var from := _tile(box.position)
		var to := _tile(box.end)
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				out[Vector2i(x, y)] = true
	return out


func _note_spots(found: Dictionary) -> void:
	for spot: Spot in get_tree().get_nodes_in_group("spots"):
		if spot is Gate:
			_note(spot, "gate", spot.global_position - Vector2(0, 16), found, (spot as Gate).target_level, (spot as Gate).target_gate)
		elif spot is SavePoint:
			_note(spot, "small save" if (spot as SavePoint).small else "save", spot.global_position - Vector2(0, 16), found)
	for hole: Hole in get_tree().get_nodes_in_group("holes"):
		if hole.target_level != "" and not hole.blocked:
			_note(hole, "gate", hole.global_position, found, hole.target_level, hole.target_gate)


func _note(what: Node, kind: String, where: Vector2, found: Dictionary, level := "", gate := "") -> void:
	var tile := _tile(where)
	for y in range(-1, 2):
		for x in range(-1, 2):
			if found.has(tile + Vector2i(x, y)):
				_room["spots"][String(what.name)] = {"kind": kind, "at": tile, "level": ResourceUID.ensure_path(level).get_file() if level != "" else "", "gate": gate}
				return


func _tile(global_pos: Vector2) -> Vector2i:
	return _level.terrain.local_to_map(_level.terrain.to_local(global_pos)) - _origin
