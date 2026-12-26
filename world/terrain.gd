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

const ROCK := {"solid": Color(0.2, 0.219608, 0.278431), "slick": Color(0.2, 0.32, 0.3)}  # like the tiles
const BULGE := Vector2(2.0, 9.0)  # px: how far rough rock sticks out of its tiles, at least and at most
const NOOK := 21.0  # px: how much of an inner corner it fills

const PATCH := 32  # tiles. The light edges are drawn in patches this big, so only those in view cost anything
const NOTHING := 0  # in the grid; otherwise 1 + the number of its kind in KINDS

## Hides the straight edges: rock bulges out a bit at its sides and below, and inner corners
## are filled. Only for looks, what's solid are still the tiles.
@export var rough := false:
	set(value):
		rough = value
		for patch: Node2D in _patches.values():
			patch.queue_redraw()

var _patches := {}  # Vector2i -> Node2D
var _grid: PackedByteArray = []  # what each tile is, row by row (only in the game, where nothing's painted)
var _used := Rect2i()


func _ready() -> void:
	if Engine.is_editor_hint():
		_make_patches(get_used_cells())
		return
	_read_grid()
	_make_patches([])
	_build_collision()


## Called by Godot whenever tiles are painted or erased.
func _update_cells(coords: Array[Vector2i], _forced_cleanup: bool) -> void:
	if Engine.is_editor_hint() and is_node_ready():
		_make_patches(coords)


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


## Is this tile rock? (Only in the game.)
func is_rock(cell: Vector2i) -> bool:
	if not _used.has_point(cell):
		return false
	var kind := _grid[(cell.y - _used.position.y) * _used.size.x + cell.x - _used.position.x]
	return kind == 1 or kind == 2  # solid, slick


## Where there's rock: 255 for every tile that is, 0 for the others, row by row.
func rock_map() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(_grid.size())
	for i in _grid.size():
		if _grid[i] == 1 or _grid[i] == 2:
			out[i] = 255
	return out


## A big room has 200,000 tiles, so this and what follows is written to be quick.
func _read_grid() -> void:
	_used = get_used_rect()
	_grid.clear()
	_grid.resize(_used.size.x * _used.size.y)
	var kinds := {}  # tile in the tileset -> its number in KINDS + 1
	var wide := _used.size.x
	var left := _used.position.x
	var top := _used.position.y
	for cell in get_used_cells():
		var tile := get_cell_atlas_coords(cell)
		if not kinds.has(tile):
			var data := get_cell_tile_data(cell)
			kinds[tile] = KINDS.find(data.get_custom_data(KIND_DATA) if data != null else "") + 1
			if kinds[tile] == NOTHING:
				push_warning("The terrain tile at %s has no valid kind, so it has no collision" % cell)
		_grid[(cell.y - top) * wide + cell.x - left] = kinds[tile]


## All cells of one kind as as few rectangles as possible (fewer seams to snag on). With
## `rows`, each is only one tile high.
func _rects(kind: String, rows := false) -> Array[Rect2i]:
	var want := KINDS.find(kind) + 1
	var out: Array[Rect2i] = []
	var above := {}  # Vector2i(from, to) -> which of `out` ends right above
	var wide := _used.size.x
	for y in _used.size.y:
		var row := _grid.slice(y * wide, (y + 1) * wide)
		var here := {}
		var x := row.find(want)
		while x >= 0:
			var end := x + 1
			while end < wide and row[end] == want:
				end += 1
			var run := Vector2i(x, end)
			if not rows and above.has(run):
				out[above[run]].size.y += 1
				here[run] = above[run]
			else:
				here[run] = out.size()
				out.append(Rect2i(_used.position + Vector2i(x, y), Vector2i(end - x, 1)))
			x = row.find(want, end)
		above = here
	return out


# ---------------------------------------------------------------- the light edges

## A light strip on top of whatever you can stand on, so it reads clearly.
func _make_patches(changed: Array[Vector2i]) -> void:
	var dirty := {}
	if Engine.is_editor_hint():
		for cell in changed:
			dirty[_patch_of(cell)] = true
			dirty[_patch_of(cell + Vector2i.DOWN)] = true
	else:
		var from := _patch_of(_used.position)
		var to := _patch_of(_used.end - Vector2i.ONE)
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				dirty[Vector2i(x, y)] = true
	for patch: Vector2i in dirty:
		if not _patches.has(patch):
			var edges := Node2D.new()
			edges.draw.connect(_draw_edges.bind(edges, patch))
			add_child(edges, false, Node.INTERNAL_MODE_BACK)  # above the tiles
			_patches[patch] = edges
		(_patches[patch] as Node2D).queue_redraw()


func _patch_of(cell: Vector2i) -> Vector2i:
	return Vector2i((Vector2(cell) / PATCH).floor())


func _draw_edges(on: Node2D, patch: Vector2i) -> void:
	var tile := _tile_size()
	var top := get_used_rect().position.y if _grid.is_empty() else _used.position.y
	for y in range(patch.y * PATCH, (patch.y + 1) * PATCH):
		if y <= top:
			continue
		var from := 0
		var last := ""
		for x in range(patch.x * PATCH, (patch.x + 1) * PATCH + 1):
			var kind := ""
			if x < (patch.x + 1) * PATCH:
				kind = _kind_of(Vector2i(x, y))
				if not EDGE_COLORS.has(kind) or _kind_of(Vector2i(x, y - 1)) == kind:
					kind = ""
			if kind != last:
				if last != "":
					on.draw_rect(Rect2(from * tile.x, y * tile.y, (x - from) * tile.x, EDGE_THICKNESS), EDGE_COLORS[last])
				from = x
				last = kind


	if rough:
		for y in range(patch.y * PATCH, (patch.y + 1) * PATCH):
			for x in range(patch.x * PATCH, (patch.x + 1) * PATCH):
				_roughen(on, Vector2i(x, y))


## The bulges of one tile, or what fills the corners of an empty one.
func _roughen(on: Node2D, cell: Vector2i) -> void:
	var kind := _kind_of(cell)
	var tile := _tile_size()
	var middle := (Vector2(cell) + Vector2(0.5, 0.5)) * tile
	if kind == "":
		var under := _kind_of(cell + Vector2i.DOWN)
		for side: int in [-1, 1]:
			var wall := _kind_of(cell + Vector2i(side, 0))
			for up: int in [-1, 1]:
				if wall == "solid" and (under if up == 1 else _kind_of(cell + Vector2i.UP)) == "solid":
					var corner := middle + Vector2(side, up) * tile * 0.5
					var a := NOOK * (0.7 + 0.6 * _chance(cell, side + up * 3))
					var b := NOOK * (0.7 + 0.6 * _chance(cell, side + up * 5))
					on.draw_colored_polygon(PackedVector2Array([corner, corner - Vector2(side * a, 0), corner - Vector2(side * a * 0.42, up * b * 0.36), corner - Vector2(0, up * b)]), ROCK["solid"])
		return
	if not ROCK.has(kind):
		return
	for out: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
		if _kind_of(cell + out) != "":
			continue
		var along := Vector2i(absi(out.y), absi(out.x))
		var edge := middle + Vector2(out) * tile * 0.5
		var half := Vector2(along) * tile * 0.5
		var points := PackedVector2Array([edge - half])
		for part in 5:
			var at := part - 2
			var next := cell + along * signi(at)
			var by := 0.0
			if absi(at) < 2 or (_kind_of(next) == kind and _kind_of(next + out) == ""):
				# the two tiles that share a corner agree on how far it sticks out
				by = lerpf(BULGE.x, BULGE.y, _chance(cell * 4 + along * at, out.x + out.y * 2))
			points.append(edge + half * at * 0.5 + Vector2(out) * by)
		points.append(edge + half)
		on.draw_colored_polygon(points, ROCK[kind])


## Between 0 and 1, always the same for the same place.
static func _chance(cell: Vector2i, which: int) -> float:
	return (hash(Vector3i(cell.x, cell.y, which)) % 1000) / 999.0


func _kind_of(cell: Vector2i) -> String:
	if not _grid.is_empty():
		if not _used.has_point(cell):
			return ""
		var kind := _grid[(cell.y - _used.position.y) * _used.size.x + cell.x - _used.position.x]
		return KINDS[kind - 1] if kind != NOTHING else ""
	var data := get_cell_tile_data(cell)
	return data.get_custom_data(KIND_DATA) if data != null else ""


# ---------------------------------------------------------------- collision

func _build_collision() -> void:
	var tile := _tile_size()
	for block in _rects("solid"):
		_add_block(block, Player.LAYER_WORLD)
	for block in _rects("slick"):
		_add_block(block, Player.LAYER_SLICK)
	_add_all_spikes()
	for row in _rects("plank", true):
		_add_plank(Rect2(Vector2(row.position) * tile, Vector2(row.size) * tile))
	for row in _rects("hook", true):
		for x in range(row.position.x, row.end.x):
			var circle := CircleShape2D.new()
			circle.radius = HOOK_GRAB_RADIUS
			_add_body(circle, Vector2(x + 0.5, row.position.y + 0.5) * tile, Player.LAYER_HOOKS)


## Rows of them, or columns if they stick out of a wall.
func _add_all_spikes() -> void:
	var tile := _tile_size()
	var strips := {}  # cell -> the strip it belongs to
	for row in _rects("spikes", true):
		for x in range(row.position.x, row.end.x):
			var cell := Vector2i(x, row.position.y)
			var up := _points_to(cell)
			var before := cell - (Vector2i.RIGHT if up.x == 0 else Vector2i.DOWN)
			var strip: Array = strips.get(before, [])  # [area, up]
			if strip.is_empty() or strip[1] != up:
				strip = [Rect2i(cell, Vector2i.ONE), up]
			else:
				strips.erase(before)
				strip[0] = (strip[0] as Rect2i).merge(Rect2i(cell, Vector2i.ONE))
			strips[cell] = strip
	for strip: Array in strips.values():
		var area: Rect2i = strip[0]
		_add_spikes(Rect2(Vector2(area.position) * tile, Vector2(area.size) * tile), strip[1])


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
