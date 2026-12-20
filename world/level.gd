extends Node2D
## Builds a grey-box test room from the ASCII LAYOUT below.
## Edit the layout to reshape the room; rows don't need equal length.
##
## Legend:
##   #  solid: stand, climb and grapple on every side
##   ~  slick: solid, but you can't stand, walk or cling on it unless your
##      tentacle is planted on it (grapple it and keep holding the tentacle key)
##   o  hook: tentacle-only anchor - not solid, you dangle from it
##   =  plank: stand on from above only; jump up through, down+jump to drop;
##      can't be climbed and the tentacle passes straight through
##   *  snack: background critter, tentacle it to eat for ink
##   r  pebble: carry it with the tentacle, throw it with the throw key
##   ^  spikes    P  player start    .  empty
##   Enemies by weight class: t tiny (mite)  E small (crawler)  W small (waddler, chases)
##                            N normal (brute)  L large (shellback)  H huge (leviathan)
##
## What this room tests:
##   - start area: basic running and jumping onto ledges
##   - spike pit (14 wide): too far to jump; pogo off the spikes or jump+dash
##   - tall shaft on the right: climb it (F1 toggles cling)
##   - upper path back left: 11-tile gap that needs jump+dash (F2 toggles dash)
##   - top right: long spike strip under a low ceiling - crawl along the ceiling
##   - chamber off the shaft floor: swing across the spikes on the hooks
##   - far right (through the chamber): slick shaft - climb it with the tentacle planted
##   - arena past the slick shaft: one enemy of every weight class

const TILE := 32
const PLAYER_SCENE := preload("res://player/player.tscn")
const CRAWLER_SCENE := preload("res://enemies/crawler.tscn")
const WADDLER_SCENE := preload("res://enemies/waddler.tscn")
const ENEMY_SCENES := {
	"E": preload("res://enemies/crawler.tscn"),  # small
	"W": preload("res://enemies/waddler.tscn"),  # small, chases you
	"t": preload("res://enemies/mite.tscn"),  # tiny: throwable
	"N": preload("res://enemies/brute.tscn"),  # normal: heavy, breaks free
	"L": preload("res://enemies/shellback.tscn"),  # large: latch on, staggers
	"H": preload("res://enemies/leviathan.tscn"),  # huge: latch on, i-frames
}
const SOLID_COLOR := Color(0.2, 0.22, 0.28)
const SOLID_EDGE_COLOR := Color(0.38, 0.42, 0.52)
const SLICK_COLOR := Color(0.13, 0.3, 0.27)
const SLICK_EDGE_COLOR := Color(0.45, 0.95, 0.75)
const PLANK_COLOR := Color(0.55, 0.42, 0.3)
const PLANK_SHADE := Color(0.35, 0.26, 0.18)
const HOOK_COLOR := Color(0.4, 0.92, 0.85)
const HOOK_GRAB_RADIUS := 22.0  # generous, so aiming roughly at a hook still catches it
const SPIKE_COLOR := Color(0.85, 0.85, 0.92)

const LAYOUT := """
################################################################################################################################
#...............................................#####################..#.......................#...............................#
#...............................................#####################..#...........*...........#...............................#
#...................*..........*.......................................#.......................#...............................#
#......................................................................#........~.....~#########...............................#
#...........................................r.E...^^^^^^^^^^^^^^^^^....#........~.....~........#...............................#
#..###########...........#############.....#############################........~.....~........#...............................#
#....................................#.....#############################........~.....~........#...............................#
#....................................#.....#############################........~.....~........#...............................#
#.....................*..............#.....###........................##........~.....~........#...............................#
#....................................#.....###........................##........~.....~........#...............................#
#....................................#.....###........................##........~.....~........#...............................#
#....................................#..*..###........................##........~.....~........#...............................#
#........*...........................#.....###........................##........~.....~........#...............................#
#...rr...............................#.....###........................##........~.....~..~~~~~.#....................r..........#
#..####..............................#.....###..o..o..o..o..o..o..o...##........~.....~........#.................#######.......#
#....................................#.....###........................##........~.....~........#...............................#
#....................................#.....###......................*.##........~.....~........#...............................#
#....................................#.....###........................##........~.....~........#....======.....................#
#......#####..................................===.................====##........~.....~........#...............................#
#...............................................................................~.....~........................................#
#.....*........................##..............*...............................................................................#
#..P.......................E...##.......r......r.^^^^^^^^^^^^^^^^^..........r..............W......t....t.N..^^^....L......H....#
#############..............#####################################################################################################
#############^^^^^^^^^^^^^^#####################################################################################################
################################################################################################################################
"""

var _grid: Array[String] = []
var _size := Vector2i.ZERO

@onready var hud: Hud = $Hud


func _ready() -> void:
	_parse()
	_build_solids()
	_build_spikes()
	_build_planks()
	_build_hooks()
	var player: Player = null
	for y in _size.y:
		for x in _size.x:
			match _grid[y][x]:
				"P":
					player = _spawn_player(x, y)
				"E", "W", "t", "N", "L", "H":
					_spawn_enemy(ENEMY_SCENES[_grid[y][x]], x, y)
				"r":
					var pebble := Pebble.new()
					pebble.position = Vector2(x * TILE + TILE * 0.5, (y + 1) * TILE - Pebble.RADIUS - 0.5)
					add_child(pebble)
				"*":
					var snack := Snack.new()
					snack.position = Vector2(x * TILE + TILE * 0.5, y * TILE + TILE * 0.5)
					add_child(snack)
	if player == null:
		push_error("LAYOUT has no 'P' player start")
		return
	player.camera.limit_left = 0
	player.camera.limit_top = 0
	player.camera.limit_right = _size.x * TILE
	player.camera.limit_bottom = _size.y * TILE
	hud.bind(player)
	var debug_overlay := HitboxDebug.new()
	debug_overlay.player = player
	add_child(debug_overlay)


func _parse() -> void:
	var lines := LAYOUT.strip_edges().split("\n")
	var width := 0
	for line in lines:
		width = maxi(width, line.length())
	for line in lines:
		_grid.append(line.rpad(width, "."))
	_size = Vector2i(width, _grid.size())


func _is(x: int, y: int, c: String) -> bool:
	return x >= 0 and y >= 0 and x < _size.x and y < _size.y and _grid[y][x] == c


## Merges solid tiles into as few rectangles as possible (fewer seams to snag on).
func _build_solids() -> void:
	_build_blocks("#", Player.LAYER_WORLD, SOLID_COLOR, SOLID_EDGE_COLOR)
	_build_blocks("~", Player.LAYER_SLICK, SLICK_COLOR, SLICK_EDGE_COLOR)


## Merges tiles of `c` into as few rectangles as possible (fewer seams to snag on).
func _build_blocks(c: String, layer: int, color: Color, edge_color: Color) -> void:
	var used := {}
	for y in _size.y:
		for x in _size.x:
			if not _is(x, y, c) or used.has(Vector2i(x, y)):
				continue
			var x2 := x
			while _is(x2 + 1, y, c) and not used.has(Vector2i(x2 + 1, y)):
				x2 += 1
			var y2 := y
			while _row_free(c, y2 + 1, x, x2, used):
				y2 += 1
			for yy in range(y, y2 + 1):
				for xx in range(x, x2 + 1):
					used[Vector2i(xx, yy)] = true
			_add_block(Rect2(x * TILE, y * TILE, (x2 - x + 1) * TILE, (y2 - y + 1) * TILE), layer, color)

	# Light strip on top of exposed surfaces so platforms read clearly
	# (one strip per run of tiles, not one per tile)
	for y in range(1, _size.y):
		var x := 0
		while x < _size.x:
			if not (_is(x, y, c) and not _is(x, y - 1, c)):
				x += 1
				continue
			var x2 := x
			while _is(x2 + 1, y, c) and not _is(x2 + 1, y - 1, c):
				x2 += 1
			var edge := ColorRect.new()
			edge.color = edge_color
			edge.position = Vector2(x * TILE, y * TILE)
			edge.size = Vector2((x2 - x + 1) * TILE, 4)
			edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(edge)
			x = x2 + 1


func _row_free(c: String, y: int, x1: int, x2: int, used: Dictionary) -> bool:
	for x in range(x1, x2 + 1):
		if not _is(x, y, c) or used.has(Vector2i(x, y)):
			return false
	return true


func _add_block(rect: Rect2, layer: int, color: Color) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = rect.get_center()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)
	var vis := ColorRect.new()
	vis.color = color
	vis.position = -rect.size * 0.5
	vis.size = rect.size
	vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(vis)
	if layer == Player.LAYER_SLICK:
		# Glossy streaks so slick surfaces read differently from normal rock
		var streak_count := int(rect.size.y / 24.0) + 1
		for i in streak_count:
			var streak := ColorRect.new()
			streak.color = SLICK_EDGE_COLOR * Color(1, 1, 1, 0.35)
			streak.position = Vector2(-rect.size.x * 0.5 + 3.0, -rect.size.y * 0.5 + 6.0 + i * 24.0)
			streak.size = Vector2(maxf(rect.size.x - 6.0, 2.0), 2.0)
			streak.mouse_filter = Control.MOUSE_FILTER_IGNORE
			body.add_child(streak)
	add_child(body)


func _build_spikes() -> void:
	for y in _size.y:
		var x := 0
		while x < _size.x:
			if not _is(x, y, "^"):
				x += 1
				continue
			var x2 := x
			while _is(x2 + 1, y, "^"):
				x2 += 1
			_add_spikes(x, x2, y)
			x = x2 + 1


func _add_spikes(x1: int, x2: int, y: int) -> void:
	var width := float((x2 - x1 + 1) * TILE)
	var height := TILE * 0.5
	var spikes := Spikes.new()
	spikes.position = Vector2(x1 * TILE + width * 0.5, (y + 1) * TILE - height * 0.5)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(width - 4.0, height)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	spikes.add_child(collision)

	# Zig-zag outline: two spikes per tile
	var points := PackedVector2Array([Vector2(-width * 0.5, height * 0.5)])
	var half := TILE * 0.5
	for k in (x2 - x1 + 1) * 2:
		var left := -width * 0.5 + k * half
		points.append(Vector2(left + half * 0.5, -height * 0.5))
		points.append(Vector2(left + half, height * 0.5 - (0.0 if k == (x2 - x1 + 1) * 2 - 1 else 3.0)))
	var vis := Polygon2D.new()
	vis.color = SPIKE_COLOR
	vis.polygon = points
	spikes.add_child(vis)
	add_child(spikes)


func _build_planks() -> void:
	for y in _size.y:
		var x := 0
		while x < _size.x:
			if not _is(x, y, "="):
				x += 1
				continue
			var x2 := x
			while _is(x2 + 1, y, "="):
				x2 += 1
			_add_plank(x, x2, y)
			x = x2 + 1


func _add_plank(x1: int, x2: int, y: int) -> void:
	var width := float((x2 - x1 + 1) * TILE)
	var body := StaticBody2D.new()
	body.collision_layer = Player.LAYER_ONEWAY
	body.collision_mask = 0
	body.position = Vector2(x1 * TILE + width * 0.5, y * TILE + 4.0)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(width, 8.0)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.one_way_collision = true
	collision.one_way_collision_margin = 4.0
	body.add_child(collision)
	var plank := ColorRect.new()
	plank.color = PLANK_COLOR
	plank.position = Vector2(-width * 0.5, -4.0)
	plank.size = Vector2(width, 8.0)
	plank.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(plank)
	var shade := ColorRect.new()
	shade.color = PLANK_SHADE
	shade.position = Vector2(-width * 0.5, 2.0)
	shade.size = Vector2(width, 2.0)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(shade)
	add_child(body)


func _build_hooks() -> void:
	for y in _size.y:
		for x in _size.x:
			if _is(x, y, "o"):
				_add_hook(x, y)


func _add_hook(x: int, y: int) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Player.LAYER_HOOKS
	body.collision_mask = 0
	body.position = Vector2(x * TILE + TILE * 0.5, y * TILE + TILE * 0.5)
	var shape := CircleShape2D.new()
	shape.radius = HOOK_GRAB_RADIUS
	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)
	var ring := Line2D.new()
	ring.width = 4.0
	ring.default_color = HOOK_COLOR
	ring.closed = true
	var points := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		points.append(Vector2(cos(a), sin(a)) * 9.0)
	ring.points = points
	body.add_child(ring)
	add_child(body)


func _spawn_player(x: int, y: int) -> Player:
	var player: Player = PLAYER_SCENE.instantiate()
	player.position = Vector2(x * TILE + TILE * 0.5, (y + 1) * TILE - 20.5)
	add_child(player)
	return player


func _spawn_enemy(scene: PackedScene, x: int, y: int) -> void:
	var enemy: CharacterBody2D = scene.instantiate()
	add_child(enemy)
	# Stand it on the floor of its cell, whatever its size
	var half_h := ((enemy.get_node("CollisionShape2D") as CollisionShape2D).shape as RectangleShape2D).size.y * 0.5
	enemy.position = Vector2(x * TILE + TILE * 0.5, (y + 1) * TILE - half_h - 0.5)
