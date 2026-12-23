class_name CaveExit
extends Level
## The way out of Mother's Cave: a wide tunnel straight up, and the siblings who hatched
## along with you. Go in and the doors shut for three waves of enemies (WAVES). After that
## the siblings climb out, one after the other, and you can't: what you need for it (the
## Suckers) is behind a wall that only shows its cracks from then on.
##
## For the story: whether you got out before most of them did. That's decided the first
## time you reach the top, and stays that way in this saved game:
##   made_it(place, early)               the signal, for whatever should happen right then
##   Game.recall(PLACE, 0)               how many were out, you included: 1 to 8. 0: not yet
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

const PLACEHOLDER_EARLY := "[Placeholder] You're out before most of your siblings. Nobody expected that. (%d of %d)"
const PLACEHOLDER_LATE := "[Placeholder] You made it out after all, long after the others. (%d of %d)"

@export var first_leaves_after := 2.0  ## seconds after the fight until the first one climbs
@export var one_leaves_every := 8.0
@export var last_one_lingers := 15.0  ## this much longer
@export var fight_area := Rect2(784, 1600, 928, 512)  ## step in here and it starts

var fighting := false
var wave := -1  ## which one is on, from 0
var _foes: Array[Node] = []
var _spawn_t := -1.0
var _waiting: Array[Sibling] = []  # not on their way yet, in the order they go
var _all := 0  # siblings
var _leave_t := 0.0

@onready var burrows: Array[Node] = $Burrows.get_children()
@onready var door: Barrier = $Door
@onready var gates: Array[Gate] = [$GateToCave, $GateToReef]
@onready var hollow: Breakable = get_node_or_null("HollowWall")  # gone once it's broken
@onready var _wall_foot: Vector2 = ($Climb/Foot as Node2D).global_position
@onready var _wall_top: Vector2 = ($Climb/Top as Node2D).global_position


func _ready() -> void:
	super()
	for sibling: Sibling in $Siblings.get_children():
		_waiting.append(sibling)
		sibling.got_out.connect(_on_sibling_out)
	_all = _waiting.size()
	for i in Game.recall(SIBLINGS_OUT, 0) as int:
		(_waiting.pop_front() as Sibling).queue_free()
	made_it.connect(_on_made_it)
	if is_cleared():
		_after_the_fight()


func is_cleared() -> bool:
	return Game.recall(CLEARED, false)


func siblings_out() -> int:
	return Game.recall(SIBLINGS_OUT, 0)


func _physics_process(delta: float) -> void:
	if fighting:
		_fight(delta)
	elif not is_cleared():
		if fight_area.has_point(player.global_position):
			_start_fight()
	else:
		_send_siblings(delta)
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
			_after_the_fight()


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


func _after_the_fight() -> void:
	for gate in gates:
		gate.shut = false
	door.open_up()
	if hollow != null:
		hollow.sealed = false
	_leave_t = first_leaves_after


# ---------------------------------------------------------------- the siblings

func _send_siblings(delta: float) -> void:
	if _waiting.is_empty():
		return
	_leave_t -= delta
	if _leave_t > 0.0:
		return
	var sibling := _waiting.pop_front() as Sibling
	sibling.leave(_way_out(sibling.global_position))
	_leave_t = one_leaves_every + (last_one_lingers if _waiting.size() == 1 else 0.0)


## Down to the floor, over to the wall, up and out.
func _way_out(from: Vector2) -> PackedVector2Array:
	var path := PackedVector2Array()
	var ground := _wall_foot.y
	if from.y < ground - 4.0:
		path.append(Vector2(from.x - 70.0, from.y))
		path.append(Vector2(from.x - 110.0, ground))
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
