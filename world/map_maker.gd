class_name MapMaker
extends Node
## Draws the map while you explore: whatever open water there is around the octopus, as far
## as the screen goes. It doesn't look through rock, so what's behind a breakable wall or a
## shut door only turns up once that's open. Every Level has one of these.

const REACH := Vector2i(20, 11)  # tiles to each side
const STEP := 2  # look again after this many tiles...
const EVERY := 0.5  # ...or seconds: something may have opened
const NEIGHBORS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var here := Vector2i.ZERO  ## the tile you're in, counted from the room's top left

var _level: Level
var _room: Dictionary
var _origin := Vector2i.ZERO
var _rock := {}  # tile -> true
var _looked_at := Vector2i.MAX
var _wait := 0.0


func _init(level: Level) -> void:
	_level = level
	name = "MapMaker"


func _ready() -> void:
	add_to_group("map_maker")
	var area := _level.terrain.get_used_rect()
	_origin = area.position
	_room = WorldMap.enter(_level.scene_file_path.get_file(), _level.title, area.size)
	var cells := _level.terrain.cells_by_kind()
	for kind: String in ["solid", "slick"]:
		for cell: Vector2i in cells[kind]:
			_rock[cell - _origin] = true


func _physics_process(delta: float) -> void:
	here = _tile(_level.player.global_position)
	_wait -= delta
	var moved := (here - _looked_at).abs()
	if _wait <= 0.0 or maxi(moved.x, moved.y) >= STEP:
		_wait = EVERY
		_looked_at = here
		_look()


func _look() -> void:
	var size: Vector2i = _room["size"]
	var view := Rect2i(here - REACH, REACH * 2 + Vector2i.ONE).intersection(Rect2i(Vector2i.ZERO, size))
	var shut := _shut()
	if not view.has_point(here) or _rock.has(here):
		return
	var found := {here: true}
	var tiles: Array[Vector2i] = [here]
	var next := 0
	while next < tiles.size():
		for way in NEIGHBORS:
			var tile := tiles[next] + way
			if not found.has(tile) and view.has_point(tile) and not _rock.has(tile) and not shut.has(tile):
				found[tile] = true
				tiles.append(tile)
		next += 1
	WorldMap.see(_room, tiles)
	_note_spots(found)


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
