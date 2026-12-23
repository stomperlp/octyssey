@tool
class_name Terrain
extends TileMapLayer
## The paintable part of a level. Select this node in the editor and draw with
## the TileMap panel; collision is worked out from the tiles when the game runs.
##
## What a tile does comes from its "kind" custom data (see terrain_tileset.tres):
##   solid   stand, climb and grapple on every side
##   slick   solid, but there's nothing to cling to: you dangle off it by your
##           tentacles, one to hang on and two to climb. Slippery to stand on.
##   plank   stand on from above only; jump up through, down+jump to drop;
##           can't be climbed and the tentacle passes straight through
##   hook    tentacle-only anchor - not solid, you dangle from it
##   spikes  hazard: costs a mask, and a down-slash bounces off it. Turn or flip the tile
##           (Z, X, C while painting) and they hang from a ceiling or stick out of a wall;
##           those don't bounce you. Tentacles find no hold between spikes
## To add new art, add a tile to the tileset and give it one of these kinds.

const KIND_DATA := "kind"
const KINDS: Array[String] = ["solid", "slick", "plank", "hook", "spikes"]
const HOOK_GRAB_RADIUS := 22.0  # generous, so aiming roughly at a hook still catches it
const PLANK_THICKNESS := 8.0
const EDGE_THICKNESS := 4.0
const EDGE_COLORS := {
	"solid": Color(0.38, 0.42, 0.52),
	"slick": Color(0.45, 0.95, 0.75),
}

var _edges: Node2D


func _ready() -> void:
	# Light strip on top of exposed surfaces so platforms read clearly.
	# Drawn on an internal child so it sits above the tiles.
	_edges = Node2D.new()
	_edges.draw.connect(_draw_edges)
	add_child(_edges, false, Node.INTERNAL_MODE_BACK)
	if not Engine.is_editor_hint():
		_build_collision()


## Called by Godot whenever tiles are painted or erased.
func _update_cells(_coords: Array[Vector2i], _forced_cleanup: bool) -> void:
	if _edges != null:
		_edges.queue_redraw()


## The level's area in pixels, relative to this node.
func get_bounds() -> Rect2:
	var used := get_used_rect()
	var tile := _tile_size()
	return Rect2(Vector2(used.position) * tile, Vector2(used.size) * tile)


## What's painted at this place in the level: one of KINDS, or "" for nothing.
func kind_at(global_pos: Vector2) -> String:
	var data := get_cell_tile_data(local_to_map(to_local(global_pos)))
	return data.get_custom_data(KIND_DATA) if data != null else ""


func _tile_size() -> Vector2:
	return Vector2(tile_set.tile_size)


## Every painted cell, grouped by kind: { kind: { cell: true } }
func cells_by_kind() -> Dictionary:
	var cells := {}
	for kind in KINDS:
		cells[kind] = {}
	for cell in get_used_cells():
		var data := get_cell_tile_data(cell)
		var kind: String = data.get_custom_data(KIND_DATA) if data != null else ""
		if cells.has(kind):
			cells[kind][cell] = true
		elif not Engine.is_editor_hint():
			push_warning("Terrain tile at %s has no valid kind (\"%s\"), so it has no collision" % [cell, kind])
	return cells


## Horizontal runs of touching cells, as one-row rects, top to bottom.
func _rows(cells: Dictionary) -> Array[Rect2i]:
	var rows: Array[Rect2i] = []
	for cell in _sorted(cells):
		if not rows.is_empty() and rows[-1].position.y == cell.y and rows[-1].end.x == cell.x:
			rows[-1] = rows[-1].grow_side(SIDE_RIGHT, 1)
		else:
			rows.append(Rect2i(cell, Vector2i.ONE))
	return rows


## Merges cells into as few rectangles as possible (fewer seams to snag on).
func _blocks(cells: Dictionary) -> Array[Rect2i]:
	var blocks: Array[Rect2i] = []
	var free := cells.duplicate()
	for cell in _sorted(cells):
		if not free.has(cell):
			continue
		var block := Rect2i(cell, Vector2i.ONE)
		while free.has(Vector2i(block.end.x, cell.y)):
			block.size.x += 1
		while range(block.position.x, block.end.x).all(func(x: int) -> bool: return free.has(Vector2i(x, block.end.y))):
			block.size.y += 1
		for y in range(block.position.y, block.end.y):
			for x in range(block.position.x, block.end.x):
				free.erase(Vector2i(x, y))
		blocks.append(block)
	return blocks


## Cells in reading order: row by row, left to right.
func _sorted(cells: Dictionary) -> Array[Vector2i]:
	var sorted: Array[Vector2i] = []
	sorted.assign(cells.keys())
	sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.y == b.y else a.y < b.y)
	return sorted


func _draw_edges() -> void:
	if tile_set == null:
		return
	var tile := _tile_size()
	var top := get_used_rect().position.y
	var cells := cells_by_kind()
	for kind: String in EDGE_COLORS:
		var exposed := {}
		for cell: Vector2i in cells[kind]:
			if cell.y > top and not cells[kind].has(cell + Vector2i.UP):
				exposed[cell] = true
		for row in _rows(exposed):
			_edges.draw_rect(Rect2(Vector2(row.position) * tile, Vector2(row.size.x * tile.x, EDGE_THICKNESS)), EDGE_COLORS[kind])


# ---------------------------------------------------------------- collision

func _build_collision() -> void:
	var tile := _tile_size()
	var cells := cells_by_kind()
	for block in _blocks(cells["solid"]):
		_add_block(block, Player.LAYER_WORLD)
	for block in _blocks(cells["slick"]):
		_add_block(block, Player.LAYER_SLICK)
	for up: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var these := {}
		for cell: Vector2i in cells["spikes"]:
			if _points_to(cell) == up:
				these[cell] = true
		for block in _blocks(these) if up.x != 0 else _rows(these):
			_add_spikes(Rect2(Vector2(block.position) * tile, Vector2(block.size) * tile), up)
	for row in _rows(cells["plank"]):
		_add_plank(Rect2(Vector2(row.position) * tile, Vector2(row.size) * tile))
	for cell in _sorted(cells["hook"]):
		var circle := CircleShape2D.new()
		circle.radius = HOOK_GRAB_RADIUS
		_add_body(circle, (Vector2(cell) + Vector2(0.5, 0.5)) * tile, Player.LAYER_HOOKS)


func _add_block(block: Rect2i, layer: int) -> void:
	var tile := _tile_size()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(block.size) * tile
	_add_body(shape, Vector2(block.position) * tile + shape.size * 0.5, layer)


func _add_plank(row: Rect2) -> void:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(row.size.x, PLANK_THICKNESS)
	var collision := _add_body(shape, row.position + shape.size * 0.5, Player.LAYER_ONEWAY)
	collision.one_way_collision = true
	collision.one_way_collision_margin = 4.0


## Which way the spikes in a tile point: up, unless it's turned or flipped.
func _points_to(cell: Vector2i) -> Vector2i:
	var turned := get_cell_alternative_tile(cell)
	var up := Vector2i.UP
	if turned & TileSetAtlasSource.TRANSFORM_TRANSPOSE:
		up = Vector2i(up.y, up.x)
	if turned & TileSetAtlasSource.TRANSFORM_FLIP_H:
		up.x = -up.x
	if turned & TileSetAtlasSource.TRANSFORM_FLIP_V:
		up.y = -up.y
	return up


## Spikes fill half of their tiles, the one they stand (or hang) on.
func _add_spikes(area: Rect2, up: Vector2i) -> void:
	var box := area
	if up.x == 0:
		box.size.y *= 0.5
		box = box.grow_individual(-2.0, 0.0, -2.0, 0.0)
	else:
		box.size.x *= 0.5
		box = box.grow_individual(0.0, -2.0, 0.0, -2.0)
	if up == Vector2i.UP:
		box.position.y += box.size.y
	elif up == Vector2i.LEFT:
		box.position.x += box.size.x
	var shape := RectangleShape2D.new()
	shape.size = box.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	var spikes := Spikes.new()
	spikes.position = box.get_center()
	spikes.bouncy = up == Vector2i.UP
	spikes.add_child(collision)
	add_child(spikes)


func _add_body(shape: Shape2D, center: Vector2, layer: int) -> CollisionShape2D:
	var collision := CollisionShape2D.new()
	collision.shape = shape
	var body := StaticBody2D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = center
	body.add_child(collision)
	add_child(body)
	return collision


# ---------------------------------------------------------------- in the editor

## The yellow triangle in the Scene panel, for the room this belongs to (see Level).
func _get_configuration_warnings() -> PackedStringArray:
	var missing := PackedStringArray()
	if owner is Level:
		if not owner.has_node("Player"):
			missing.append("This room has no Player: drag in player/player.tscn. It says where you start.")
		if not owner.has_node("Hud"):
			missing.append("This room has no Hud: copy the one of another room.")
	return missing
