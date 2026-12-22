class_name BossArena
extends Level
## Kresnek's den. The fight starts once you step away from the hole you came in by, which
## then stays shut until it's over. (Dying puts you back at your save hole.)
## A Pickup node called "Reward" is kept back until then: the boss leaves it behind,
## and it lands where you placed it.
## Afterwards its eyes glow in the hole it fled into: that one now leads to its cave.
## What happens there (see EelCave) decides whether there's another fight in here.
## There's only one: lose it, and Kresnek is gone and the way to its cave blocked.

const WAKE_DISTANCE := 90.0
const PLACEHOLDER_GONE := "Kresnek got away, and the way to its cave has caved in."

@export_file("*.tscn") var cave := "res://levels/eel_cave.tscn"

var fighting := false  ## is there anything left to fight?

@onready var eel: Eel = $Eel
@onready var gate: Gate = $GateToArena
@onready var bar: BossBar = $BossBar
@onready var reward: Pickup = get_node_or_null("Reward")


func _ready() -> void:
	super()
	eel.set_up(terrain, player)
	eel.defeated.connect(_on_defeated)
	eel.died.connect(_on_died)
	player.died.connect(_on_player_died)
	var fate := Game.fate(Eel.KRESNEK)
	fighting = fate in [Eel.Fate.WILD, Eel.Fate.REMATCH]
	if fate == Eel.Fate.REMATCH:
		eel.make_desperate()
	bar.bind(eel, Eel.NAME)
	if reward != null:
		reward.kept = fate == Eel.Fate.WILD
	if fate in [Eel.Fate.BEATEN, Eel.Fate.SPARED]:
		_open_way(eel.nearest_hole_to(gate.global_position))
	elif fate == Eel.Fate.ESCAPED:
		eel.nearest_hole_to(gate.global_position).blocked = true
		if not Game.recall(&"kresnek_escape_seen", false):
			Game.remember(&"kresnek_escape_seen", true)
			Game.said.emit(PLACEHOLDER_GONE)


func _physics_process(_delta: float) -> void:
	if fighting and eel.state == Eel.State.ASLEEP and player.global_position.distance_to(gate.global_position) > WAKE_DISTANCE:
		eel.wake()
		gate.shut = true


func _on_defeated(hole: Hole) -> void:
	_over(Eel.Fate.BEATEN)
	if reward != null:
		reward.give_up(hole.global_position)
	_open_way(hole)


func _on_died() -> void:
	_over(Eel.Fate.DEAD)


## You only get to challenge it once.
func _on_player_died() -> void:
	if not fighting or not eel.desperate or eel.state == Eel.State.ASLEEP:
		return
	# (taking each other out counts as a win)
	_over(Eel.Fate.DEAD if eel.state == Eel.State.DYING else Eel.Fate.ESCAPED)


func _over(fate: Eel.Fate) -> void:
	fighting = false
	gate.shut = false
	Game.set_fate(Eel.KRESNEK, fate)


## Follow it, if you can squeeze in there.
func _open_way(hole: Hole) -> void:
	hole.target_level = cave
	hole.target_gate = "GateToDen"
	hole.warn(true)
