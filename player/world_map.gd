class_name WorldMap
## Which parts of the world you've seen (MapMaker writes it down, MapPage draws it). Kept
## in the saved game with everything else to remember.
## A new room goes into ROOMS. If you change a room's size, its part starts over.

## Where each room's top left corner is on the map, in tiles. Rooms may not overlap. It looks
## best if the two ends of a way from one to another are close together.
const ROOMS := {
	"mothers_cave.tscn": Vector2i(0, 0),
	"cave_exit.tscn": Vector2i(112, -74),
	"cave_mouth.tscn": Vector2i(124, -96),
	"reef.tscn": Vector2i(-354, -296),
	"hoop_room.tscn": Vector2i(212, -95),
	"court.tscn": Vector2i(254, -95),
	"combat_room.tscn": Vector2i(684, -95),
	"eel_den.tscn": Vector2i(780, -95),
	"eel_cave.tscn": Vector2i(780, -75),
}
const FACT := &"map"


## Every room you've been to: { file: { "title", "size", "seen", "spots" } }.
## `seen` has one bit for each tile, row by row. `spots` are the ways out and save holes
## you've seen: { name: { "kind", "at" (tile), "level", "gate" (where it leads) } }.
static func rooms() -> Dictionary:
	if not Game.recall(FACT, null) is Dictionary:
		Game.remember(FACT, {})
	return Game.recall(FACT, {})


## How many rooms of the world you've been to.
static func visited() -> int:
	return rooms().keys().filter(func(file: String) -> bool: return ROOMS.has(file)).size()


static func enter(file: String, title: String, size: Vector2i) -> Dictionary:
	var all := rooms()
	if not all.has(file) or all[file]["size"] != size:
		var seen := PackedByteArray()
		seen.resize(ceili(size.x * size.y / 8.0))
		all[file] = {"size": size, "seen": seen, "spots": {}}
	all[file]["title"] = title
	return all[file]


static func has_seen(room: Dictionary, tile: Vector2i) -> bool:
	var size: Vector2i = room["size"]
	if not Rect2i(Vector2i.ZERO, size).has_point(tile):
		return false
	var at := tile.y * size.x + tile.x
	return (room["seen"][at >> 3] >> (at & 7)) & 1 == 1


static func see(room: Dictionary, tiles: Array[Vector2i]) -> void:
	var seen: PackedByteArray = room["seen"]
	var width: int = room["size"].x
	for tile in tiles:
		var at := tile.y * width + tile.x
		seen[at >> 3] |= 1 << (at & 7)
	room["seen"] = seen
