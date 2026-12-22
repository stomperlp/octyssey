class_name BossArena
extends Level
## A room with a boss. It starts once you step away from the door, which then
## stays shut until the boss is beaten. (Dying puts you back at the door with the
## boss still asleep, so you can always leave.)

const WAKE_DISTANCE := 90.0

@onready var eel: Eel = $Eel
@onready var gate: Gate = $GateToArena
@onready var bar: BossBar = $BossBar


func _ready() -> void:
	super()
	eel.set_up(terrain, player)
	bar.bind(eel, "Moray")
	eel.defeated.connect(func() -> void: gate.shut = false)


func _physics_process(_delta: float) -> void:
	if is_instance_valid(eel) and eel.state == Eel.State.ASLEEP \
			and player.global_position.distance_to(gate.global_position) > WAKE_DISTANCE:
		eel.wake()
		gate.shut = true
