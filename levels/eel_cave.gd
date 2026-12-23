class_name EelCave
extends Level
## Where Kresnek hides after you've beaten it. You can talk to it and choose:
##   challenge   back to the den for a fight to the death (BossArena, Fate.REMATCH). Lose
##               it, and there's no way back in here
##   rob         take its pearl; it's gone for good
##   leave       it stays here, and you can come back and choose again

const PLACEHOLDER_LINES := {
	Eel.Fate.BEATEN: ["You followed me. Into my own home.", "Look at my eye. You did that.", "I have nothing left to fight you for. What do you want?"],
	Eel.Fate.SPARED: ["You again. You left me my peace once.", "Have you changed your mind?"],
}
const CHALLENGE := 0
const ROB := 1
const LEAVE := 2

@onready var eel: Eel = $Eel
@onready var spot: TalkSpot = $TalkSpot
@onready var pearl: Node2D = $Pearl
@onready var body: Line2D = $Body


func _ready() -> void:
	super()
	eel.set_up(terrain, player)
	var fate := Game.fate(Eel.KRESNEK)
	var home := fate in [Eel.Fate.BEATEN, Eel.Fate.SPARED]
	spot.on = home
	pearl.visible = home
	spot.talked.connect(_talk)
	if home:
		eel.show_scar()
		eel.rest_along(body.points)
	body.visible = false  # it only shows where the eel lies


func _talk() -> void:
	var answer: int = await Dialog.say(self, Eel.NAME, PLACEHOLDER_LINES[Game.fate(Eel.KRESNEK)],
		["Challenge it again", "Rob it", "Leave it alone"])
	match answer:
		CHALLENGE:
			await Dialog.say(self, Eel.NAME, ["Then only one of us leaves the den alive.", "You won't get to ask me twice."])
			Game.set_fate(Eel.KRESNEK, Eel.Fate.REMATCH)
			Game.travel("res://levels/eel_den.tscn", "GateToArena", player)
		ROB:
			await Dialog.say(self, Eel.NAME, ["My pearl... Take it, then. Thief."])
			Game.unlock(Abilities.PEARL)
			Game.set_fate(Eel.KRESNEK, Eel.Fate.ROBBED)  # (this saves, so the pearl comes first)
			spot.on = false
			Puff.pop(self, pearl.global_position, Color(0.95, 0.92, 1.0), 20)
			pearl.visible = false
			eel.slip_away()
		LEAVE:
			await Dialog.say(self, Eel.NAME, ["...", "Go on, then. I won't forget it."])
			Game.set_fate(Eel.KRESNEK, Eel.Fate.SPARED)
