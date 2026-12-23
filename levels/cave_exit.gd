class_name CaveExit
extends Level
## The way out of Mother's Cave: a wide tunnel straight up. Your siblings hide at the bottom,
## too scared to go in. Go in and the doors shut for three waves of enemies (WAVES). Once the
## last one is dead they notice it's safe (RELIEF): eyes open in the dark, one of them looks
## around the corner, it gets lighter, and then all of them swarm out. You can't: what you
## need to climb (the Suckers) is behind a wall that only shows its cracks from then on.
##
## For the story: whether you got out before most of them did. That's decided the first
## time you reach the top, and stays that way in this saved game:
##   made_it(place, early)               the signal, for whatever should happen right then
##   Game.recall(PLACE, 0)               how many were out, you included. 0: not yet
##   Game.recall(OUT_EARLY, false)       before most of them
## What it does so far is only a placeholder (_on_made_it).

signal made_it(place: int, early: bool)

const CRAWLER := "res://enemies/crawler.tscn"
const SNAPPER := "res://enemies/snapper.tscn"
const BRUTE := "res://enemies/brute.tscn"
const WAVES: Array[Array] = [
	[CRAWLER, CRAWLER, SNAPPER],
	[SNAPPER, CRAWLER, SNAPPER],
	[CRAWLER, BRUTE, SNAPPER],
]
const WARN_TIME := 1.0  # eyes in the burrows before they come out
const TILE := 32.0

const CLEARED := &"cave_exit_cleared"
const SIBLINGS_OUT := &"siblings_out"
const PLACE := &"cave_exit_place"
const OUT_EARLY := &"cave_exit_early"

# After the last enemy: what happens when, in seconds
const RELIEF: Array[float] = [0.7, 1.0, 1.9, 3.3, 3.9, 10.0]
enum Relief {EYES, SCOUT, ASK, SAFE, SWARM, DONE}
const DARK_FIGHT := 0.8
const DARK_SAFE := 0.35
const ZOOM_OUT := 0.95  # so you see where they come from
const HIDING := 16  # eyes in the dark

const PLACEHOLDER_EARLY := "[Placeholder] You're out before most of your siblings. Nobody expected that. (%d of %d)"
const PLACEHOLDER_LATE := "[Placeholder] You made it out after all, long after the others. (%d of %d)"

@export var fight_area := Rect2(784, 1600, 928, 512)  ## step in here and it starts

var fighting := false
var wave := -1  ## which one is on, from 0
var _foes: Array[Node] = []
var _spawn_t := -1.0
var _all := 0  # siblings
var _relief_t := -1.0  # time since the last enemy died
var _relief := 0  # what's next in RELIEF
var _zoom := Vector2.ONE

@onready var burrows: Array[Node] = $Burrows.get_children()
@onready var door: Barrier = $Door
@onready var gates: Array[Gate] = [$GateToCave, $GateToReef]
@onready var hollow: Breakable = get_node_or_null("HollowWall")  # gone once it's broken
@onready var swarm: Swarm = $Swarm
@onready var _wall_foot: Vector2 = ($Climb/Foot as Node2D).global_position
@onready var _wall_top: Vector2 = ($Climb/Top as Node2D).global_position


func _ready() -> void:
	super()
	_zoom = player.camera.zoom
	var waiting := siblings()
	for sibling in waiting:
		sibling.scared = true
		sibling.got_out.connect(_on_sibling_out)
	swarm.one_out.connect(_on_sibling_out)
	_all = waiting.size() + swarm.amount
	made_it.connect(_on_made_it)
	if is_cleared():
		# Whoever isn't out yet is on the way
		for sibling in waiting:
			sibling.free()
		_open_up()
		fade_darkness(DARK_SAFE, 0.01)
		swarm.amount = maxi(0, _all - siblings_out())
		swarm.open_eyes([], _home())
		_swarm_out()


func is_cleared() -> bool:
	return Game.recall(CLEARED, false)


## The ones you can talk to. The first is the bold one.
func siblings() -> Array[Sibling]:
	var them: Array[Sibling] = []
	them.assign($Siblings.get_children().filter(func(s: Node) -> bool: return not s.is_queued_for_deletion()))
	return them


func siblings_out() -> int:
	return Game.recall(SIBLINGS_OUT, 0)


func _physics_process(delta: float) -> void:
	if fighting:
		_fight(delta)
	elif not is_cleared():
		if fight_area.has_point(player.global_position):
			_start_fight()
	else:
		if _relief_t >= 0.0:
			_be_relieved(delta)
		if Game.recall(PLACE, 0) == 0 and player.global_position.y < _wall_top.y:
			var place := siblings_out() + 1
			var early := siblings_out() * 2 < _all
			Game.remember(PLACE, place)
			Game.remember(OUT_EARLY, early)
			made_it.emit(place, early)


# ---------------------------------------------------------------- the fight

func _start_fight() -> void:
	fighting = true
	for gate in gates:
		gate.shut = true
	door.close()
	fade_darkness(DARK_FIGHT, 1.5)
	_next_wave()


func _next_wave() -> void:
	wave += 1
	_spawn_t = WARN_TIME
	# The burrows farthest from you, so nothing comes out on top of you
	burrows.sort_custom(func(a: Hole, b: Hole) -> bool:
		return a.global_position.distance_to(player.global_position) > b.global_position.distance_to(player.global_position))
	for i in WAVES[wave].size():
		(burrows[i] as Hole).warn(true)


func _fight(delta: float) -> void:
	if _spawn_t > 0.0:
		_spawn_t -= delta
		if _spawn_t <= 0.0:
			_spawn()
	elif not _foes.any(func(foe: Variant) -> bool: return is_instance_valid(foe) and not foe.is_queued_for_deletion()):
		if wave + 1 < WAVES.size():
			_next_wave()
		else:
			fighting = false
			Game.remember(CLEARED, true)
			_open_up()
			_relief_t = 0.0
			player.shake(4.0)


func _spawn() -> void:
	_foes.clear()
	for i in WAVES[wave].size():
		var hole := burrows[i] as Hole
		hole.warn(false)
		var foe := (load(WAVES[wave][i]) as PackedScene).instantiate() as Crawler
		foe.position = hole.position + (hole.get_parent() as Node2D).position
		add_child(foe)
		_foes.append(foe)
		Puff.pop(self, hole.global_position, Color(0.3, 0.35, 0.45), 16, Vector2(14, 14))


func _open_up() -> void:
	for gate in gates:
		gate.shut = false
	door.open_up()
	if hollow != null:
		hollow.sealed = false


# ---------------------------------------------------------------- the siblings

## It's over, and they dare to come out.
func _be_relieved(delta: float) -> void:
	_relief_t += delta
	var wide := _relief <= Relief.DONE
	player.camera.zoom = player.camera.zoom.lerp(Vector2.ONE * ZOOM_OUT if wide else _zoom, minf(1.0, 2.5 * delta))
	player.watch = door.global_position if wide and player.global_position.y > fight_area.position.y else Vector2.INF
	if _relief >= RELIEF.size():
		if player.camera.zoom.distance_to(_zoom) < 0.005:
			player.camera.zoom = _zoom
			_relief_t = -1.0
		return
	if _relief_t < RELIEF[_relief]:
		return
	var scout: Sibling = null if siblings().is_empty() else siblings()[0]
	match _relief:
		Relief.EYES:
			swarm.open_eyes(_hiding_places(), _home())
		Relief.SCOUT:
			scout.go([door.global_position + Vector2(24, 0)])
		Relief.ASK:
			scout.bark("...Is it gone?")
		Relief.SAFE:
			for sibling in siblings():
				sibling.scared = false
			scout.bark("It's gone! It's really gone!")
			fade_darkness(DARK_SAFE, 2.5)
		Relief.SWARM:
			_swarm_out()
	_relief += 1


func _swarm_out() -> void:
	for sibling in siblings():
		sibling.leave(_way_out())
	swarm.set_off(_wall_foot, _wall_top, ($GateToReef as Node2D).global_position)
	player.shake(3.0)


## In the dark at the back of where the siblings sit.
func _hiding_places() -> PackedVector2Array:
	var home := _home()
	var places := PackedVector2Array()
	for i in HIDING:
		var share := (i + 0.5) / HIDING
		places.append(Vector2(lerpf(home.x + 40.0, door.global_position.x - 30.0, share), home.y - [0.0, 62.0, 28.0, 90.0][i % 4]))
	return places


## The hole all the others come out of.
func _home() -> Vector2:
	return ($GateToCave as Node2D).global_position


## Over to the wall, up and out.
func _way_out() -> PackedVector2Array:
	var path := PackedVector2Array()
	var ground := _wall_foot.y
	path.append(Vector2(_wall_foot.x + 40.0, ground))
	path.append(_wall_foot - Vector2(0, 3.5 * TILE))  # onto the wall, above the door
	path.append(Vector2(_wall_foot.x, _wall_top.y))
	path.append(_wall_top - Vector2(20, 0))
	path.append(($GateToReef as Node2D).global_position)
	return path


func _on_sibling_out() -> void:
	Game.remember(SIBLINGS_OUT, siblings_out() + 1)


## Placeholder: whatever the story does with it goes here.
func _on_made_it(place: int, early: bool) -> void:
	Game.said.emit((PLACEHOLDER_EARLY if early else PLACEHOLDER_LATE) % [place, _all + 1])
