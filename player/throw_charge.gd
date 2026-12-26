class_name ThrowCharge
extends Node2D
## What you see and hear while you wind up to throw something heavy (see Carrying.wind_up): a
## ring around it in as many pieces as there are clicks. Each one snaps in with a click, a bit
## higher than the last, and the full one flashes. The sounds are made here, so there are no files.

const CLICKS := 3
const POWER: Array[float] = [0.45, 0.65, 0.85, 1.0]  ## of a full throw, after so many clicks
const GAP := 0.16  # between two pieces of the ring
const DIM := Color(1.0, 1.0, 1.0, 0.18)
const LIT := Color(1.0, 0.86, 0.5, 0.95)
const FULL := Color(1.0, 0.97, 0.85)
const SNAP_TIME := 0.12  # how long a click shows
const RATE := 22050

static var _click_sound: AudioStreamWAV
static var _thump_sound: AudioStreamWAV

var _snap := 0.0  # 1 right at a click, then down to 0
var _click := AudioStreamPlayer.new()
var _thump := AudioStreamPlayer.new()

@onready var _player: Player = get_parent()


func _ready() -> void:
	top_level = true
	z_index = 5
	if _click_sound == null:
		_click_sound = _make(0.035, 2100.0, 1500.0, 160.0, 0.5)
		_thump_sound = _make(0.16, 210.0, 70.0, 26.0, 0.25)
	for sound: Array in [[_click, _click_sound, -9.0], [_thump, _thump_sound, -5.0]]:
		var out: AudioStreamPlayer = sound[0]
		out.stream = sound[1]
		out.volume_db = sound[2]
		out.bus = &"Effects"
		add_child(out)


## The next piece is in. `clicks` so far.
func click(thing: Node2D, clicks: int) -> void:
	_snap = 1.0
	_click.pitch_scale = 0.84 + 0.18 * clicks + (0.2 if clicks == CLICKS else 0.0)
	_click.play()
	_player.visual.squash(Vector2(1.0 + 0.05 * clicks, 1.0 - 0.045 * clicks))
	if clicks == CLICKS:
		_player.shake(1.5)
		Puff.pop(_player.get_parent(), thing.global_position, LIT, 6, Vector2(6, 6))


## Off it goes: the more clicks, the harder it kicks.
func let_go(clicks: int, way: Vector2) -> void:
	if clicks == 0:
		return
	_thump.pitch_scale = 1.25 - 0.12 * clicks
	_thump.play()
	_player.shake(1.2 * clicks)
	_player.visual.squash(Vector2(1.2 + 0.05 * clicks, 0.85 - 0.04 * clicks))
	Puff.bubbles(_player.get_parent(), _player.global_position + way * 20.0, 3 * clicks, Vector2(6, 6))
	Game.hit_stop(0.015 * clicks)


## The ball goes down onto the floor.
func pat() -> void:
	_thump.pitch_scale = 1.7
	_thump.play()
	_player.visual.squash(Vector2(1.1, 0.92))


func _process(delta: float) -> void:
	_snap = move_toward(_snap, 0.0, delta / SNAP_TIME)
	queue_redraw()


func _draw() -> void:
	for arm in _player._arms:
		if arm.charge_t < 0.0 or not is_instance_valid(arm.held):
			continue
		var at := arm.held.global_position
		var half: Vector2 = arm.held.call("half_size")
		var radius := maxf(half.x, half.y) + 9.0 + 4.0 * _snap
		var piece := TAU / CLICKS
		for i in CLICKS:
			var from := -PI * 0.5 + i * piece + GAP * 0.5
			var part := clampf(arm.charge_t / _player.carrying.charge_time(arm.held) * CLICKS - i, 0.0, 1.0)
			draw_arc(at, radius, from, from + piece - GAP, 10, DIM, 3.0)
			if i < arm.clicks:
				draw_arc(at, radius, from, from + piece - GAP, 10, FULL if arm.clicks == CLICKS else LIT, 3.0 + 2.5 * _snap)
			elif part > 0.02:
				draw_arc(at, radius, from, from + (piece - GAP) * part, 10, Color(LIT, 0.45), 2.0)


## A short sound that drops from one pitch to another and dies away, with some noise at the start.
static func _make(length: float, from: float, to: float, dies: float, noise: float) -> AudioStreamWAV:
	var chance := RandomNumberGenerator.new()  # (its own, so nothing else gets other numbers)
	chance.seed = 7
	var count := int(length * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var turn := 0.0
	for i in count:
		var t := float(i) / RATE
		turn += TAU * lerpf(from, to, float(i) / count) / RATE
		var level := sin(turn) * exp(-t * dies) * (1.0 - noise) + chance.randf_range(-1.0, 1.0) * exp(-t * dies * 4.0) * noise
		data.encode_s16(i * 2, int(clampf(level, -1.0, 1.0) * 30000.0))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	return sound
