class_name Level
extends Node2D
## A playable room. Everything in it is edited in the Godot editor:
##   - Terrain: select it and paint tiles in the TileMap panel (see terrain.gd)
##   - Player: move it to change where you start
##   - enemies, snacks and pebbles: drag their .tscn files in from the
##     FileSystem dock (enemies/, world/), or duplicate and move the ones
##     already there. Enemies and pebbles drop to the floor by themselves, so
##     they only need to be roughly in place.
##   - gates: holes to other levels (world/gate.tscn, see gate.gd)
##   - save points: holes to rest in (world/save_point.tscn, see save_point.gd)
##   - holes: tunnels for whoever can squeeze through (world/hole.tscn, see hole.gd)
##   - hoops to throw pebbles through, and barriers they open (world/hoop.tscn, see hoop.gd)
##   - walls to break with pebbles, weapons or boulders (world/breakable.tscn, see breakable.gd),
##     and pearls to find (world/pearls.tscn)
##   - corals to climb on (world/coral.tscn, see coral.gd) and kelp for looks (world/kelp.tscn)
##   - currents that carry you along (world/current.tscn, see current.gd)
##   - scrap metal to make things from (world/scrap.tscn) and a bench for it (world/bench.tscn)
##   - Nearby: a group for everything that needn't exist while you're far away. In a big room
##     that's where creatures, corals, plankton, pebbles and pictures go (see nearby.gd)
##   - pickups: abilities and tools to find (world/pickup.tscn, see pickup.gd)
## The camera limits follow the painted area.
##
## What the test room (tests/test_room.tscn) covers:
##   - start area: basic running and jumping onto ledges
##   - spike pit (14 wide): too far to jump; pogo off the spikes or jump+dash
##   - tall shaft on the right: climb it
##   - upper path back left: 11-tile gap: jump + held dash, or glide
##   - top right: long spike strip under a low ceiling - crawl along the ceiling
##   - chamber off the shaft floor: swing across the spikes on the hooks
##   - far right (through the chamber): slick shaft - climb it on two tentacles
##   - arena past the slick shaft: one enemy of every weight class
##     (the plain ones in tests/dummies: they only walk back and forth)
##   - round holes: a tunnel between the start, the upper path and the arena, and
##     one into the closed-off nook at the top right
##   - pickups for what you don't have (turn things off in the debug panel, F1):
##     dash past the spikes, float at the far
##     end of the upper path, shield in the nook. Squeeze comes from the eel.

const DARK := Color(0.12, 0.15, 0.26)
const LIGHT_REACH := 330.0

@export var title := ""  ## what the player knows this place as

@export var starts_in: Hole  ## the game starts in this hole. Empty: at the Player node
@export var forgets := false  ## only for trying things out: nothing done in here is remembered
@export var wordless := false  ## nothing's explained in here: no texts about what you found
@export var open := false  ## nothing in here is hidden behind corners. For arenas and games
@export_range(0.0, 1.0, 0.05) var darkness := 0.0  ## the octopus and glowing things light it up

var _dark: CanvasModulate
var _bars: SceneBars

@onready var hud: Hud = $Hud
@onready var terrain: Terrain = $Terrain
@onready var player: Player = get_node_or_null("Player")


func _ready() -> void:
	if player == null:
		push_error("The level has no node called 'Player' (drag in player/player.tscn)")
		return
	var bounds := terrain.get_global_transform() * terrain.get_bounds()
	player.camera.limit_left = int(bounds.position.x)
	player.camera.limit_top = int(bounds.position.y)
	player.camera.limit_right = int(bounds.end.x)
	player.camera.limit_bottom = int(bounds.end.y)
	if not Game.arrive(self, player) and starts_in != null:
		player.wait_in.call_deferred(starts_in)
		if Game.arrival_gate == "":  # (or else the way in is gone since, but you've come far already)
			player.start_weak()
	hud.bind(player)
	for group: Nearby in get_tree().get_nodes_in_group("nearby"):  # (the first in the Scene panel comes first)
		group.look.call_deferred()
	if darkness > 0.0:
		_make_dark()
	if WorldMap.ROOMS.has(scene_file_path.get_file()):  # (test rooms aren't on the map)
		add_child(MapMaker.new(self))
	add_child(HitboxDebug.new())


func _make_dark() -> void:
	_dark = CanvasModulate.new()
	_dark.color = Color.WHITE.lerp(DARK, darkness)
	add_child(_dark)
	# (the empty background isn't part of the room, so it would stay bright)
	var bounds := terrain.get_bounds()
	var back := Polygon2D.new()
	back.polygon = PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)])
	back.color = RenderingServer.get_default_clear_color()
	back.z_index = -10
	add_child(back)
	player.add_child(Glow.light(LIGHT_REACH, Color(1.0, 0.9, 0.95), darkness))


## Gets darker or lighter over `time` seconds (only in a room that's dark to begin with).
func fade_darkness(to: float, time: float) -> void:
	create_tween().tween_property(_dark, "color", Color.WHITE.lerp(DARK, to), time)


## A cutscene: black bars at the top and bottom, and until it's over the octopus can't do
## anything (see Player.in_scene). Point player.watch at what there is to see.
func play_scene(on := true) -> void:
	player.in_scene = on
	if _bars == null:
		_bars = SceneBars.new()
		_bars.hud = hud
		add_child(_bars)
	_bars.show_bars(on)
