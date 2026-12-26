class_name HoopRoom
extends Level
## The hoop game. Talk to the crab to play: a hoop appears, and you throw
## pebbles through them before they close. A miss makes them close sooner. Three may
## close, then it's over. The holes and Shelby are off limits until then.
##   the challenge   the hoops under the Challenge node, in that order. Hit them all to win.
##   for points      once you've won: hoops made up on the spot (see HoopMaker), without
##                   end. First there's Shelby's score to beat, then Pia's.
## Playing for points has some special hoops (see Hoop.Kind):
##   green   smaller. Comes after every 4 in a row. Hit it for one more chance. Missing it or
##           letting it close costs nothing, and it's an extra: it doesn't count as a hoop.
##   red     bigger. Every prime number after 10 is one.
## And later there are several at once (MORE_AT). Hitting one gives the others half their time
## back; they stay where they are.
## A try at the challenge costs pearls. Winning it pays once, and then it's over: from there
## on you play for points, for free and for nothing but the board. At SECRET_AT hoops in one
## go, something opens.

enum Mode { NONE, CHALLENGE, POINTS }

const CHANCES := 3
const PRICE := 10  # pearls for a try
const PRIZE := 33  # for winning, once
const SECRET_AT := 100
const MISS_COSTS := 1.0  # seconds
const BREAK_TIME := 0.7  # between two hoops
const GREEN_EVERY := 4  # in a row
const RED_AFTER := 10
const MORE_AT: Array[int] = [37, 63, 84]  # from so many hits on there are two at once, then three, then four
const TIME_BACK := 0.5  # of the other hoops' whole time, when you hit one
const HOOP_AREA := Rect2(80, 130, 1120, 490)  # clear of the HUD
const YOU := "You"
const NPC_SCORE := 40
const PIA := "Pia"
const PLACEHOLDER_SCORES := {PIA: 86, "Old Tusk": 27, "Bo": 8}  # they'll be characters later

const PLACEHOLDER_LINES := {
	"hello": ["Oh! Look at all those arms. You must be a thrower.",
		"I hang up hoops, you throw pebbles through them. Each one's a bit meaner than the last.",
		"They don't stay open for long, and every miss makes it shorter. Three of them close and it's over.",
		"%d pearls a try. Get all twenty and I pay you %d, and you never pay again." % [PRICE, PRIZE]],
	"again": ["Back for my hoops? It's %d pearls." % PRICE],
	"poor": ["That's not %d pearls. Come back when you have them." % PRICE,
		"The nasty ones out in the reef are full of them."],
	"won": ["Twenty wasn't luck. No more paying for you. But my best is %d. Think you can beat me? I'll make them up as we go." % NPC_SCORE],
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
	"green": ["A green one! That's for free.", "Green! Get it!"],
	"green_hit": ["One more chance!", "That's a chance for you!"],
	"more": ["Two at once now!", "Three! Keep up!", "Four! All arms!"],
}

@export_group("Pearls")
@export var secret_prize := 300  ## behind the wall

var mode := Mode.NONE
var hits := 0
var row := 0  # in a row without a miss
var chances := 0
var hoops: Array[Hoop] = []  # the ones to hit now
var hoop: Hoop:  ## the one that's been there the longest
	get:
		return hoops[0] if not hoops.is_empty() else null
var maker: HoopMaker
var _wait := 0.0
var _green_due := false
var _again: Array[int] = []  # numbers whose hoop closed: they come once more
var _flying := {}  # flying pebble -> which hoops were there when it was thrown (ids), and which it came closest to. {}: it went through one
var _last_place := Vector2.INF
var _counter := Label.new()

@onready var npc: Npc = $Npc
@onready var board: ScoreBoard = $ScoreBoard
@onready var secret_door: Barrier = $SecretDoor
@onready var secret_cover: Polygon2D = $SecretCover
@onready var treasure: Pearls = $Treasure  # gone once it's taken
@onready var _challenge: Array[Node] = $Challenge.get_children()


func _ready() -> void:
	super()
	player.camera.zoom = Vector2.ONE  # so you see all of the room
	maker = HoopMaker.new(terrain, HOOP_AREA, _secret_room())
	for one: Hoop in _challenge:
		_connect_hoop(one)
	npc.talked.connect(_talk)
	treasure.amount = secret_prize
	treasure.taken.connect(_on_treasure_taken)
	treasure.kept = true
	if Game.recall(&"hoop_secret", false):
		_open_secret(true)
	_add_counter()
	_show_scores()


func _physics_process(delta: float) -> void:
	if mode == Mode.NONE:
		return
	_watch_throws()
	if hoops.size() < _how_many():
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
		if await Dialog.say(self, npc.npc_name, PLACEHOLDER_LINES[what], ["Pay %d pearls" % PRICE, "Not now"]) == 0:
			if Game.spend_pearls(PRICE):
				start(Mode.CHALLENGE)
			else:
				await Dialog.say(self, npc.npc_name, PLACEHOLDER_LINES["poor"])
	elif await Dialog.say(self, npc.npc_name, PLACEHOLDER_LINES[what], ["Play for points", "Not now"]) == 0:
		start(Mode.POINTS)


# ---------------------------------------------------------------- the game

func start(how: Mode) -> void:
	mode = how
	_lock(true)
	hits = 0
	row = 0
	chances = CHANCES
	_green_due = false
	_again.clear()
	_flying.clear()
	_last_place = Vector2.INF
	_wait = BREAK_TIME
	npc.bark_any(PLACEHOLDER_BARKS["go"])
	_update_counter()


## Nothing to do but throw while a game is on.
func _lock(locked: bool) -> void:
	npc.on = not locked
	for spot: Spot in [$GateToReef, $GateToCourt, $SaveHoops]:
		spot.on = not locked


## Hoops at once.
func _how_many() -> int:
	if mode == Mode.CHALLENGE:
		return 1
	return 1 + MORE_AT.filter(func(at: int) -> bool: return hits >= at).size()


func _next_hoop() -> void:
	var one: Hoop
	if mode == Mode.CHALLENGE:
		one = _challenge[hits]
	else:
		var others: Array[Vector2] = []
		for other in hoops:
			others.append(other.home())
		if _last_place != Vector2.INF:
			others.append(_last_place)
		if _green_due:
			_green_due = false
			one = maker.make(hits, others, Hoop.Kind.GREEN, _how_many())
		else:
			var number := _next_number()
			one = maker.make(number - 1, others, Hoop.Kind.RED if number > RED_AFTER and is_prime(number) else Hoop.Kind.PLAIN, _how_many())
			one.number = number
		_connect_hoop(one)
		add_child(one)
		if one.kind == Hoop.Kind.GREEN:
			npc.bark_any(PLACEHOLDER_BARKS["green"])
	hoops.append(one)
	one.wake()
	_last_place = one.position
	_wait = BREAK_TIME


## One that closed comes first. Else it's the one after those you've hit and those that are there.
func _next_number() -> int:
	if not _again.is_empty():
		return _again.pop_front()
	return hits + 1 + hoops.filter(func(h: Hoop) -> bool: return h.number > 0).size()


static func is_prime(number: int) -> bool:
	for i in range(2, int(sqrt(number)) + 1):
		if number % i == 0:
			return false
	return number > 1


func _connect_hoop(one: Hoop) -> void:
	one.scored.connect(_on_scored.bind(one))
	one.timed_out.connect(_on_timed_out.bind(one))


func _on_scored(rock: Pebble, one: Hoop) -> void:
	if one not in hoops:
		return
	_flying[rock] = {}  # that wasn't a miss
	_put_away(one)
	for other in hoops:
		other.gain_time(other.time_limit * TIME_BACK)
	if one.kind == Hoop.Kind.GREEN:
		chances += 1
		npc.bark_any(PLACEHOLDER_BARKS["green_hit"])
		_update_counter()
		return
	hits += 1
	row += 1
	if mode == Mode.POINTS and row % GREEN_EVERY == 0:
		_green_due = true
	if mode == Mode.POINTS and hits in MORE_AT:
		npc.bark(PLACEHOLDER_BARKS["more"][MORE_AT.find(hits)])
	elif row % 3 == 0:
		npc.bark("%d in a row!" % row)
	elif hits % 2 == 1:
		npc.bark_any(PLACEHOLDER_BARKS["hit"])
	if mode == Mode.POINTS:
		_check_targets()
	if mode == Mode.CHALLENGE and hits == _challenge.size():
		_finish(true)
	_update_counter()


## Did this one beat somebody for the first time, or get you to the secret?
func _check_targets() -> void:
	var best: int = Game.recall(&"hoop_record", 0)
	for target: Array in [[NPC_SCORE, "beat_shelby"], [PLACEHOLDER_SCORES[PIA], "beat_pia"]]:
		if hits == target[0] + 1 and best <= target[0]:
			npc.bark_any(PLACEHOLDER_BARKS[target[1]])
	if hits == SECRET_AT:
		Game.remember(&"hoop_secret", true)
		Game.achieve(Achievements.HUNDRED_HOOPS)
		if not secret_door.open:
			_open_secret()


func _on_timed_out(one: Hoop) -> void:
	if one not in hoops:
		return
	_put_away(one)
	if one.kind == Hoop.Kind.GREEN:
		return
	if one.number > 0:
		_again.append(one.number)
	row = 0
	chances -= 1
	if chances > 0:
		npc.bark_any(PLACEHOLDER_BARKS["closed"])
	else:
		_finish(false)
	_update_counter()


func _put_away(one: Hoop) -> void:
	if hoops.size() >= _how_many():
		_wait = BREAK_TIME  # (else the next one's on its way already)
	one.sleep()
	if mode == Mode.POINTS:
		get_tree().create_timer(1.0, false).timeout.connect(one.queue_free)
	hoops.erase(one)


## A pebble that comes down without having gone through ends your row, and costs time: on the
## hoop it came closest to.
func _watch_throws() -> void:
	for rock: Variant in _flying.keys():
		if not is_instance_valid(rock):
			_flying.erase(rock)
	for rock: Pebble in get_tree().get_nodes_in_group("pebbles") + get_tree().get_nodes_in_group(ThrownTool.GROUP):
		if rock.is_flying():
			if not _flying.has(rock):
				_flying[rock] = {"there": hoops.map(func(h: Hoop) -> int: return h.get_instance_id()), "closest": 0, "distance": INF}
			_see_how_close(rock)
		elif _flying.has(rock):
			var closest: int = _flying[rock].get("closest", 0)
			_flying.erase(rock)
			for one in hoops:
				if one.get_instance_id() == closest and not rock.is_held():
					_miss(one)
					break


func _see_how_close(rock: Pebble) -> void:
	var flight: Dictionary = _flying[rock]
	if flight.is_empty():
		return
	for one in hoops:
		var distance := one.global_position.distance_to(rock.global_position)
		if distance < flight["distance"] and one.get_instance_id() in flight["there"]:
			flight["distance"] = distance
			flight["closest"] = one.get_instance_id()


func _miss(one: Hoop) -> void:
	one.lose_time(MISS_COSTS)
	if one.kind == Hoop.Kind.GREEN:
		return
	if row >= 2:
		npc.bark_any(PLACEHOLDER_BARKS["miss"])
	row = 0
	_update_counter()


func _finish(won: bool) -> void:
	var played := mode
	for one: Hoop in hoops.duplicate():
		_put_away(one)
	mode = Mode.NONE
	_lock(false)
	var bark: Array = PLACEHOLDER_BARKS["lost"]
	var note := "%d %s" % [hits, "hoop" if hits == 1 else "hoops"]
	if won:
		note = "All %d hoops! +%d pearls\nYou can play for points now, for free" % [hits, PRIZE]
		PearlShower.pay(player, npc.global_position + Vector2(0, -30), PRIZE)
		Game.remember(&"hoops_won", true)
		bark = PLACEHOLDER_BARKS["won"]
	elif played == Mode.POINTS:
		var best: int = Game.recall(&"hoop_record", 0)
		if hits > best:
			note += "\nYour best so far!"
			bark = PLACEHOLDER_BARKS["record"]
			Game.remember(&"hoop_record", hits)
			_show_scores()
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
	secret_door.open_up(quietly)
	if is_instance_valid(treasure):
		treasure.kept = false
	if quietly:
		secret_cover.visible = false
		return
	player.shake(6.0)
	npc.bark_any(PLACEHOLDER_BARKS["secret"])
	create_tween().tween_property(secret_cover, "modulate:a", 0.0, 0.8)


func _on_treasure_taken() -> void:
	Game.said.emit("For whoever gets to a hundred\n+%d pearls" % secret_prize)
