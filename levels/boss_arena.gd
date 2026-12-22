class_name BossArena
extends Level
## A room with a boss. It starts once you step away from the door, which then
## stays shut until the boss is beaten. (Dying puts you back at the door with the
## boss still asleep, so you can always leave.)
## A Pickup node called "Reward" is kept back until then: the boss leaves it behind,
## and it lands where you placed it.

const WAKE_DISTANCE := 90.0

@onready var eel: Eel = $Eel
@onready var gate: Gate = $GateToArena
@onready var bar: BossBar = $BossBar
@onready var reward: Pickup = get_node_or_null("Reward")


func _ready() -> void:
	super()
	eel.set_up(terrain, player)
	bar.bind(eel, "Moray")
	eel.defeated.connect(_on_defeated)
	if reward != null:
		reward.kept = true


func _physics_process(_delta: float) -> void:
	if eel.state == Eel.State.ASLEEP and player.global_position.distance_to(gate.global_position) > WAKE_DISTANCE:
		eel.wake()
		gate.shut = true


func _on_defeated(hole: Hole) -> void:
	gate.shut = false
	if reward != null:
		reward.give_up(hole.global_position)
