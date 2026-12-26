class_name CaveMouth
extends Level
## The mouth of Mother's Cave, after the tunnel. Radula stands in the way out: she thinks
## you're too weak for what's outside. What comes of it is her fate (Radula.Fate), saved
## with everything else:
##   agree with her       she lets you stay inside, and you can talk to her again
##   disagree             a fight. Lose it, and you wake up in the save hole right here
##   win                  she believes you and the way is free. She keeps walking around, and
##                        talk to her and she tells you to go already
##   hit her after that   a second one, harder, and there's only this one try. Lose it, and she throws you out
##                        into the reef. Win it, and you've slashed off one of her tentacles;
##                        she lies there, badly hurt
##   hit her once more    she's dead. Leave instead, and she's against you from now on
## If you made it out of the den before most of your siblings (CaveExit.OUT_EARLY), she's a bit
## faster in the test (Radula.early) and says other things: each LINES_ has an EARLY_.
## Everything she says is a placeholder.

signal fate_changed(fate: Radula.Fate)  ## for whatever the story does with it

const STOP_AT := 165.0  # she speaks up when you're this close
const STAY := 1  # (the first answer is the one you get by just pressing on)
const LOST_BEFORE := &"radula_won_once"
const LINES_STOP: Array[String] = [
	"[Placeholder] Stop. That's far enough, little one.",
	"[Placeholder] You're too weak for what's out there. You can't get out of this cave yet.",
	"[Placeholder] Stay inside, where I can look after you.",
]
const LINES_AGAIN: Array[String] = ["[Placeholder] Still here. Good. Or have you changed your mind?"]
const LINES_AFTER_LOSING: Array[String] = ["[Placeholder] See? And I was being careful with you. Stay. Please."]
const LINES_STAY: Array[String] = [
	"[Placeholder] Good. There's a way to get a little stronger in here. It won't be easy.",
	"[Placeholder] The rock is thin at the top of the tunnel. There's metal behind it, and you know where the bench is.",
]
const LINES_FIGHT: Array[String] = ["[Placeholder] No? Then show me. Get past me, and I'll believe you."]
const LINES_WON: Array[String] = ["[Placeholder] ...Okay. I believe you. You're strong enough.", "[Placeholder] Go on. And watch out for yourself."]
const LINES_GO: Array[String] = [  # one each time you talk to her
	"[Placeholder] What are you still doing here? Go already.",
	"[Placeholder] The way out is right there. Go.",
	"[Placeholder] Go, before I change my mind.",
]
const LINES_ANGRY: Array[String] = ["[Placeholder] You hit me? After I let you go?", "[Placeholder] Then I won't be careful any more."]
const LINES_THROWN_OUT: Array[String] = ["[Placeholder] I should never have tried to help you.", "[Placeholder] Out. I hope you die out there."]
const LINES_HURT: Array[String] = ["[Placeholder] My arm... What are you?", "[Placeholder] Just go."]

# The same moments, if you made it out of the den before most of your siblings
const EARLY_STOP: Array[String] = [
	"[Placeholder] You? Already? Most of the others were still climbing.",
	"[Placeholder] So you're quick. Quick isn't strong, and what's out there is both.",
	"[Placeholder] Stay inside. I don't want to lose the one who surprised me.",
]
const EARLY_AGAIN: Array[String] = ["[Placeholder] You're never still for long, are you? Changed your mind?"]
const EARLY_AFTER_LOSING: Array[String] = ["[Placeholder] You nearly had me hurrying. Nearly. Stay. Please."]
const EARLY_STAY: Array[String] = [
	"[Placeholder] Good. Then use that head start, and get stronger in here.",
	"[Placeholder] You raced right past it: the rock is thin at the top of the tunnel. There's metal behind it, and you know where the bench is.",
]
const EARLY_FIGHT: Array[String] = ["[Placeholder] No? Then I won't go as easy on you as I would on the others. Keep up."]
const EARLY_WON: Array[String] = ["[Placeholder] ...First the tunnel, and now me. I had you all wrong.", "[Placeholder] Go on. Show them out there, too."]
const EARLY_GO: Array[String] = [  # one each time you talk to her
	"[Placeholder] You were in such a hurry before. What's keeping you?",
	"[Placeholder] The way out is right there. You're losing your head start.",
	"[Placeholder] Go, or I'll race you for it.",
]
const EARLY_ANGRY: Array[String] = ["[Placeholder] I was proud of you. And you hit me?", "[Placeholder] Let's see how quick you really are."]
const EARLY_THROWN_OUT: Array[String] = ["[Placeholder] I thought you were the special one.", "[Placeholder] Out. Nobody will wait for you out there."]
const EARLY_HURT: Array[String] = ["[Placeholder] My arm... I never even saw you coming.", "[Placeholder] Just go. You're good at that."]

const ANSWERS: Array[String] = ["I'm strong enough", "Stay inside"]
const REEF := "res://levels/reef.tscn"
const REEF_GATE := "GateToCave"

@export var arena := Rect2(384, 96, 1024, 416)  ## what she moves around in, from wall to wall

var _talked := false  # since you came in
var _busy := false  # talking, or something is about to happen
var _told := 0  # how often she's told you to go
var _outside := false  # you came from the reef
var _early := false  # you made it out before most of your siblings

@onready var radula: Radula = $Radula
@onready var bar: BossBar = $BossBar
@onready var save: SavePoint = $SaveMouth
@onready var gates: Array[Gate] = [$GateToTunnel, $GateToReef]
@onready var door_in: Barrier = $DoorIn
@onready var door_out: Barrier = $DoorOut
@onready var talk: TalkSpot = $TalkSpot
@onready var tentacle: Keepsake = $Tentacle


func _ready() -> void:
	_outside = Game.arrival_gate == "GateToReef" and Game.arrival_level == scene_file_path
	super()
	radula.set_up(arena, player)
	_early = Game.recall(CaveExit.OUT_EARLY, false)
	radula.early = _early
	bar.bind(radula, Radula.NAME)
	radula.beaten.connect(_on_beaten)
	radula.provoked.connect(_on_provoked)
	radula.killed.connect(_set_fate.bind(Radula.Fate.DEAD))
	player.knocked_out.connect(_on_knocked_out)
	talk.talked.connect(_talk)
	talk.on = false
	for gate in gates:
		gate.used.connect(_on_leaving)
	var fate := _fate()
	tentacle.kept = fate not in [Radula.Fate.HURT, Radula.Fate.GRUDGE, Radula.Fate.DEAD]
	match fate:
		Radula.Fate.UNMET, Radula.Fate.STAYED:
			radula.wait_at(talk.global_position.x)
			talk.on = fate == Radula.Fate.STAYED
			_talked = talk.on and not _lost_before()
		Radula.Fate.LET_GO:
			radula.wait_at(arena.get_center().x + 200.0)
			radula.calm()
		Radula.Fate.HURT:
			radula.wait_at(tentacle.global_position.x + 110.0)
			radula.lose_arm()
			radula.lie_down()
		_:
			radula.go_away()
	if fate not in [Radula.Fate.UNMET, Radula.Fate.STAYED] or _outside:
		door_out.open_up(true)


func _fate() -> int:
	return Game.fate(Radula.RADULA)


func _lost_before() -> bool:
	return Game.recall(LOST_BEFORE, false)


func _set_fate(fate: Radula.Fate) -> void:
	Game.set_fate(Radula.RADULA, fate)
	fate_changed.emit(fate)


func _physics_process(_delta: float) -> void:
	if radula.mood == Radula.Mood.CALM and not _busy:
		talk.on = radula.is_listening()
		talk.global_position.x = radula.global_position.x
	if _busy or _talked or Game.is_travelling() or radula.mood != Radula.Mood.WAITING:
		return
	var gap := player.global_position - radula.global_position
	if absf(gap.x) < STOP_AT and absf(gap.y) < 130.0 and player.is_on_floor() and arena.has_point(player.global_position):
		_talk()


# ---------------------------------------------------------------- the test

func _talk() -> void:
	if radula.mood == Radula.Mood.CALM and not _busy:
		_busy = true
		var go := _words(LINES_GO, EARLY_GO)
		await Dialog.say(self, Radula.NAME, [go[_told % go.size()]])
		_told += 1
		_busy = false
		return
	if _busy or radula.mood != Radula.Mood.WAITING:
		return
	_busy = true
	_talked = true
	var lines := _words(LINES_STOP, EARLY_STOP)
	if _lost_before():
		lines = _words(LINES_AFTER_LOSING, EARLY_AFTER_LOSING)
	elif _fate() == Radula.Fate.STAYED:
		lines = _words(LINES_AGAIN, EARLY_AGAIN)
	var answer: int = await Dialog.say(self, Radula.NAME, lines, ANSWERS)
	if answer == STAY:
		await Dialog.say(self, Radula.NAME, _words(LINES_STAY, EARLY_STAY))
		_set_fate(Radula.Fate.STAYED)
		talk.on = true
	else:
		if not _lost_before():  # (or you want to get on with it)
			await Dialog.say(self, Radula.NAME, _words(LINES_FIGHT, EARLY_FIGHT))
		talk.on = false
		if Game.save_at(save) == OK:  # (whether you rested or not)
			Game.said.emit("Saved")
		player.died.connect(_on_died)
		_shut(true)
		radula.test()
	_busy = false


func _on_died() -> void:
	Game.remember(LOST_BEFORE, true)
	Game.save_progress()


func _on_beaten() -> void:
	_busy = true
	player.spared = false
	player.make_safe(3.0)
	_clear_attacks()
	Game.slow_motion(0.2, 0.5)
	player.shake(8.0)
	# (What came of it counts from now on, even if you quit before she's done talking)
	if radula.mood == Radula.Mood.TEST:
		_set_fate(Radula.Fate.LET_GO)
		radula.catch_breath()
		await _after(1.1)
		await Dialog.say(self, Radula.NAME, _words(LINES_WON, EARLY_WON))
		radula.calm()
	else:
		var from := radula.lose_arm()
		radula.lie_down()
		_drop_tentacle(from)
		_set_fate(Radula.Fate.HURT)
		await _after(1.3)
		await Dialog.say(self, Radula.NAME, _words(LINES_HURT, EARLY_HURT))
	_shut(false)
	_busy = false


# ---------------------------------------------------------------- the one you shouldn't start

func _on_provoked() -> void:
	if _busy:
		return
	_busy = true
	talk.on = false
	radula.catch_breath()
	await Dialog.say(self, Radula.NAME, _words(LINES_ANGRY, EARLY_ANGRY))
	while player.global_position.x < arena.position.x + 24.0 or player.global_position.x > arena.end.x - 24.0:  # (hit with a rock from the entrance)
		await get_tree().physics_frame
		if not is_inside_tree():
			return
	_shut(true)
	player.spared = true
	bar.start_over("%s, furious" % Radula.NAME)
	radula.fury()
	_busy = false


## She won: out with you. You don't die, but you don't look good either.
func _on_knocked_out() -> void:
	_busy = true
	_set_fate(Radula.Fate.THROWN_OUT)  # there's only this one try, so quitting now doesn't help
	_clear_attacks()
	radula.catch_breath()
	await _after(1.2)
	await Dialog.say(self, Radula.NAME, _words(LINES_THROWN_OUT, EARLY_THROWN_OUT))
	player.health = 1
	Game.travel(REEF, REEF_GATE, player)


## The last one of her arms you hit comes off, and lands in reach.
func _drop_tentacle(from: Vector2) -> void:
	if not is_instance_valid(tentacle):
		return
	tentacle.position.x = clampf(from.x + (60.0 if from.x < arena.get_center().x else -60.0), arena.position.x + 40.0, arena.end.x - 40.0)
	tentacle.give_up(from)


## You just leave her lying there. She won't forget it.
func _on_leaving() -> void:
	if _fate() == Radula.Fate.HURT:
		_set_fate(Radula.Fate.GRUDGE)


# ---------------------------------------------------------------- helpers

func _words(usual: Array[String], early: Array[String]) -> Array[String]:
	return early if _early else usual


func _shut(on: bool) -> void:
	for gate in gates:
		gate.shut = on
	save.on = not on
	if on:
		door_in.close()
		door_out.close()
	else:
		door_in.open_up()
		door_out.open_up()


func _clear_attacks() -> void:
	for thing in get_children():
		if thing is ShockWave:
			thing.queue_free()


func _after(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout
