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
##   - pickups: abilities and tools to find (world/pickup.tscn, see pickup.gd)
## The camera limits follow the painted area.
##
## What the test room (reef.tscn) covers:
##   - start area: basic running and jumping onto ledges
##   - spike pit (14 wide): too far to jump; pogo off the spikes or jump+dash
##   - tall shaft on the right: climb it
##   - upper path back left: 11-tile gap: jump + held dash, or glide
##   - top right: long spike strip under a low ceiling - crawl along the ceiling
##   - chamber off the shaft floor: swing across the spikes on the hooks
##   - far right (through the chamber): slick shaft - climb it on two tentacles
##   - arena past the slick shaft: one enemy of every weight class
##     (mite: tiny, crawler/waddler: small, brute: normal, shellback: large,
##     leviathan: huge)
##   - round holes: a tunnel between the start, the upper path and the arena, and
##     one into the closed-off nook at the top right
##   - pickups for what you don't have (turn things off in the debug panel, F1):
##     suckers on the ledge above the start, dash past the spikes, float at the far
##     end of the upper path, shield in the nook. Squeeze comes from the eel.

@export var title := ""  ## what the player knows this place as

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
	Game.arrive(self, player)
	hud.bind(player)
	var debug_overlay := HitboxDebug.new()
	debug_overlay.player = player
	add_child(debug_overlay)
