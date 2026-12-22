class_name HoopRoom
extends Level
## The hoop game. Talk to the crab to play: one hoop at a time appears, and you throw
## pebbles through them before they close. A miss makes them close sooner. Three may
## close, then it's over. The holes and Shelby are off limits until then.
##   the challenge   the hoops under the Challenge node, in that order. Hit them all to win.
##   for points      once you've won: hoops made up on the spot (see HoopMaker), without
##                   end. First there's Shelby's score to beat, then Pia's.
## You're paid in pearls: for trying, for several in a row without a miss, for reaching a
## target and for a new record. At SECRET_AT hoops in one go, something opens.

enum Mode { NONE, CHALLENGE, POINTS }

const CHANCES := 3
const SECRET_AT := 100
const MISS_COSTS := 1.0  # seconds
const BREAK_TIME := 0.7  # between two hoops
const HOOP_AREA := Rect2(80, 130, 1120, 490)  # clear of the HUD
const YOU := "You"
const NPC_SCORE := 40
const PIA := "Pia"
const PLACEHOLDER_SCORES := {PIA: 86, "Old Tusk": 27, "Bo": 8}  # they'll be characters later

const PLACEHOLDER_LINES := {
	"hello": ["Oh! Look at all those arms. You must be a thrower.",
		"I hang up hoops, you throw pebbles through them. Each one's a bit meaner than the last.",
		"They don't stay open for long, and every miss makes it shorter. Three of them close and it's over.",
		"I pay pearls just for trying. More if you don't miss!"],
	"again": ["Back for my hoops?"],
	"won": ["Twenty wasn't luck. But my best is %d. Think you can beat me? I'll make them up as we go." % NPC_SCORE],
	"beat_shelby": ["You beat me. Fair and square. That leaves %s, with %d." % [PIA, PLACEHOLDER_SCORES[PIA]], "Want to try?"],
	"about_pia": ["You beat Pia. Nobody beats Pia.", "(Placeholder: Shelby talks about Pia.)", "(Placeholder: who she was, and where she might be now.)"],
	"beat_pia": ["There's nobody left on the board for you to beat.", "They say the wall likes people who get to a hundred. In one go, mind you."],
	"secret": ["That wall has never done that before. I'm not going in there. You go."],
}
const PLACEHOLDER_BARKS := {
	"go": ["Go!", "Here we go!", "Show me!"],
	"hit": ["Nice!", "Ha!", "Clean!", "Oho!"],
	"miss": ["Ooh, close.", "Nope!", "So much for that row."],
	"closed": ["Too slow!", "It got away!"],
	"lost": ["That's that. Again?", "They got you. Come here!"],
	"won": ["All of them! Take these!"],
	"record": ["A new record!"],
	"beat_shelby": ["You beat ME?!"],
	"beat_pia": ["You beat PIA?!"],
	"secret": ["Did you hear that?"],
}

@export_group("Pearls")
@export var pay_for_trying := 3
@export var row_length := 3  ## this many in a row without a miss, and again...
@export var pay_for_row := 2  ## ...pays this, and that much more each time
@export var most_for_row := 10
@export var first_prize := 30  ## the first time you reach a target: hit them all, beat Shelby, beat Pia
@export var pay_for_winning := 8  ## after that
@export var pay_for_record := 10
@export var secret_prize := 300

var mode := Mode.NONE
var hits := 0
var row := 0  # in a row without a miss
var chances := 0
var hoop: Hoop  # the one to hit now
var maker: HoopMaker
var _wait := 0.0
var _threw := false
var _aimed_at := {}  # flying pebble -> the hoop that was there when it was thrown
var _last_place := Vector2.INF
var _counter := Label.new()

@onready var npc: Npc = $Npc
@onready var board: ScoreBoard = $ScoreBoard
@onready var secret_door: Barrier = $SecretDoor
@onready var secret_cover: Polygon2D = $SecretCover
@onready var treasure: TalkSpot = $Treasure
@onready var _challenge: Array[Node] = $Challenge.get_children()


func _ready() -> void:
	super()
	player.camera.zoom = Vector2.ONE  # so you see all of the room
	maker = HoopMaker.new(terrain, HOOP_AREA, _secret_room())
	for one: Hoop in _challenge:
		_connect_hoop(one)
	npc.talked.connect(_talk)
	treasure.talked.connect(_take_treasure)
	treasure.on = false
	if Game.recall(&"hoop_secret", false):
		_open_secret(true)
	treasure.visible = not Game.recall(&"hoop_treasure", false)
	_add_counter()
	_show_scores()


func _physics_process(delta: float) -> void:
	if mode == Mode.NONE:
		return
	_watch_throws()
	if hoop == null:
		_wait -= delta
		if _wait <= 0.0:
			_next_hoop()


# ---------------------------------------------------------------- talking

func _talk() -> void:
	var best: int = Game.recall(&"hoop_record", 0)
	var what := "again" if Game.recall(&"hoops_met", false) else "hello"
	if best > PLACEHOLDER_SCORES[PIA] and not Game.recall(&"heard_about_pia", false):
		Game.remember(&"heard_about_pia", true)
		await Dialog.say(self, npc.npc_name, PLACEHOLDER_LINES["about_pia"])
	if Game.recall(&"hoop_secret", false) and not Game.recall(&"hoop_treasure", false):
		what = "secret"
	elif best > PLACEHOLDER_SCORES[PIA]:
		what = "beat_pia"
	elif best > NPC_SCORE:
		what = "beat_shelby"
	elif Game.recall(&"hoops_won", false):
		what = "won"
	Game.remember(&"hoops_met", true)
	if not Game.recall(&"hoops_won", false):
		if await Dialog.say(self, npc.npc_name, PLACEHOLDER_LINES[what], ["Let's go", "Not now"]) == 0:
			start(Mode.CHALLENGE)
		return
	match await Dialog.say(self, npc.npc_name, PLACEHOLDER_LINES[what], ["For points", "The twenty hoops", "Not now"]):
		0:
			start(Mode.POINTS)
		1:
			start(Mode.CHALLENGE)


# ---------------------------------------------------------------- the game

func start(how: Mode) -> void:
	mode = how
	_lock(true)
	hits = 0
	row = 0
	chances = CHANCES
	_threw = false
	_aimed_at.clear()
	_last_place = Vector2.INF
	_wait = BREAK_TIME
	npc.bark_any(PLACEHOLDER_BARKS["go"])
	_update_counter()


## Nothing to do but throw while a game is on.
func _lock(locked: bool) -> void:
	npc.on = not locked
	for spot: Spot in [$GateToReef, $SaveHoops]:
		spot.on = not locked


func _next_hoop() -> void:
	if mode == Mode.CHALLENGE:
		hoop = _challenge[hits]
	else:
		hoop = maker.make(hits, _last_place)
		_connect_hoop(hoop)
		add_child(hoop)
	hoop.wake()
	_last_place = hoop.position


func _connect_hoop(one: Hoop) -> void:
	one.scored.connect(_on_scored)
	one.timed_out.connect(_on_timed_out)


func _on_scored(rock: Pebble) -> void:
	if hoop == null:
		return
	_aimed_at[rock] = null  # that wasn't a miss
	var at := hoop.global_position
	_put_away()
	hits += 1
	row += 1
	if row % row_length == 0:
		var pay := mini(pay_for_row * (row / row_length), most_for_row)
		PearlShower.pay(player, at, pay)
		npc.bark("%d in a row!" % row)
	elif hits % 2 == 1:
		npc.bark_any(PLACEHOLDER_BARKS["hit"])
	if mode == Mode.POINTS:
		_check_targets(at)
	if mode == Mode.CHALLENGE and hits == _challenge.size():
		_finish(true)
	_update_counter()


## Did this one beat somebody for the first time, or get you to the secret?
func _check_targets(at: Vector2) -> void:
	var best: int = Game.recall(&"hoop_record", 0)
	for target: Array in [[NPC_SCORE, "beat_shelby"], [PLACEHOLDER_SCORES[PIA], "beat_pia"]]:
		if hits == target[0] + 1 and best <= target[0]:
			PearlShower.pay(player, at, first_prize)
			npc.bark_any(PLACEHOLDER_BARKS[target[1]])
	if hits == SECRET_AT:
		Game.remember(&"hoop_secret", true)
		Game.achieve(Achievements.HUNDRED_HOOPS)
		if not secret_door.open:
			_open_secret()


func _on_timed_out() -> void:
	if hoop == null:
		return
	_put_away()
	row = 0
	chances -= 1
	if chances > 0:
		npc.bark_any(PLACEHOLDER_BARKS["closed"])
	else:
		_finish(false)
	_update_counter()


func _put_away() -> void:
	hoop.sleep()
	if mode == Mode.POINTS:
		get_tree().create_timer(1.0, false).timeout.connect(hoop.queue_free)
	hoop = null
	_wait = BREAK_TIME


## A pebble that comes down without having gone through ends your row, and costs time.
func _watch_throws() -> void:
	for rock: Variant in _aimed_at.keys():
		if not is_instance_valid(rock):
			_aimed_at.erase(rock)
	for rock: Pebble in get_tree().get_nodes_in_group("pebbles"):
		if rock.is_flying() and not _aimed_at.has(rock):
			_aimed_at[rock] = hoop
			_threw = true
		elif not rock.is_flying() and _aimed_at.has(rock):
			var target: Variant = _aimed_at[rock]
			_aimed_at.erase(rock)
			if is_instance_valid(target) and target == hoop and not rock.is_held():
				_miss()


func _miss() -> void:
	hoop.lose_time(MISS_COSTS)
	if row >= 2:
		npc.bark_any(PLACEHOLDER_BARKS["miss"])
	row = 0
	_update_counter()


func _finish(won: bool) -> void:
	var played := mode
	if hoop != null:
		_put_away()
	mode = Mode.NONE
	_lock(false)
	var pay := pay_for_trying if _threw else 0
	var bark: Array = PLACEHOLDER_BARKS["lost"]
	var note := "%d %s" % [hits, "hoop" if hits == 1 else "hoops"]
	if won:
		pay += pay_for_winning if Game.recall(&"hoops_won", false) else first_prize
		note = "All %d hoops!" % hits
		if not Game.recall(&"hoops_won", false):
			note += "\nYou can play for points now"
		Game.remember(&"hoops_won", true)
		bark = PLACEHOLDER_BARKS["won"]
	elif played == Mode.POINTS:
		var best: int = Game.recall(&"hoop_record", 0)
		if hits > best:
			pay += pay_for_record
			note += "\nYour best so far!"
			bark = PLACEHOLDER_BARKS["record"]
			Game.remember(&"hoop_record", hits)
			_show_scores()
	if pay > 0:
		PearlShower.pay(player, npc.global_position + Vector2(0, -30), pay)
		note += "\n+%d pearls" % pay
	npc.bark_any(bark)
	Game.said.emit(note)
	_update_counter()


# ---------------------------------------------------------------- what you see

func _show_scores() -> void:
	var scores := PLACEHOLDER_SCORES.duplicate()
	scores[npc.npc_name] = NPC_SCORE
	scores[YOU] = Game.recall(&"hoop_record", 0)
	board.show_scores(scores, YOU)


func _add_counter() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	GuiScale.add(layer, Vector2(640, 0))
	_counter.position = Vector2(440, 22)
	_counter.size = Vector2(400, 60)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.add_theme_font_size_override("font_size", 20)
	_counter.add_theme_constant_override("outline_size", 5)
	_counter.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(_counter)
	_update_counter()


func _update_counter() -> void:
	_counter.visible = mode != Mode.NONE
	_counter.text = "%s     %s left" % ["%d / %d" % [hits, _challenge.size()] if mode == Mode.CHALLENGE else str(hits) + _to_beat(),
		"1 chance" if chances == 1 else "%d chances" % chances]
	if row >= 2:
		_counter.text += "\n%d in a row" % row


## Who's next on the board. Nobody, once you've beaten Pia.
func _to_beat() -> String:
	var best := maxi(hits, Game.recall(&"hoop_record", 0))
	if best <= NPC_SCORE:
		return "     %s: %d" % [npc.npc_name, NPC_SCORE]
	return "     %s: %d" % [PIA, PLACEHOLDER_SCORES[PIA]] if best <= PLACEHOLDER_SCORES[PIA] else ""


# ---------------------------------------------------------------- the secret

func _secret_room() -> Rect2:
	var points := secret_cover.polygon
	return Rect2(secret_cover.global_position + points[0], points[2] - points[0])


func _open_secret(quietly := false) -> void:
	secret_door.open_up()
	treasure.on = not Game.recall(&"hoop_treasure", false)
	if quietly:
		secret_cover.visible = false
		return
	player.shake(6.0)
	npc.bark_any(PLACEHOLDER_BARKS["secret"])
	create_tween().tween_property(secret_cover, "modulate:a", 0.0, 0.8)


func _take_treasure() -> void:
	Game.remember(&"hoop_treasure", true)
	treasure.on = false
	treasure.visible = false
	PearlShower.pay(player, treasure.global_position + Vector2(0, -16), secret_prize)
	Game.said.emit("For whoever gets to a hundred\n+%d pearls" % secret_prize)
