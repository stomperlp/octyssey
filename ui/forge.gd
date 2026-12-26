class_name Forge
extends CanvasLayer
## Making something at a Bench, seen through the octopus's eyes: the metal lies there, and
## the arm that holds a rock smashes it into shape. Pauses the game meanwhile.
##   var made: bool = await Forge.work(level, player, what)   # what: one of the Recipes
## Only for what you have everything for, see CraftMenu. All placeholder art, drawn below.

const SWING_DOWN := 0.07
const SWING_BACK := 0.2
const ADMIRE_TIME := 1.1
const ANVIL := Vector2(640, 500)
const RAISED := Vector2(0, -190)
const STONE := Color(0.27, 0.29, 0.36)
const STONE_EDGE := Color(0.43, 0.46, 0.55)
const COLD := Color(0.55, 0.52, 0.52)
const HOT := Color(1.0, 0.56, 0.24)
const SKIN := Color(0.93, 0.36, 0.66)
const SUCKER := Color(1.0, 0.72, 0.85)
const ROCK := Color(0.62, 0.6, 0.56)
# Each piece, before and after: together they end up as a blade
static var PIECES: Array[PackedVector2Array] = [
	PackedVector2Array([Vector2(-150, 10), Vector2(-128, -34), Vector2(-92, -22), Vector2(-70, -52), Vector2(-28, -30), Vector2(-36, 6), Vector2(-62, 34), Vector2(-112, 30)]),
	PackedVector2Array([Vector2(34, 8), Vector2(46, -30), Vector2(84, -48), Vector2(104, -18), Vector2(146, -26), Vector2(152, 10), Vector2(108, 32), Vector2(60, 28)]),
]
static var BLADE: Array[PackedVector2Array] = [
	PackedVector2Array([Vector2(-190, 16), Vector2(-184, 0), Vector2(-110, -4), Vector2(-96, -26), Vector2(2, -34), Vector2(2, 14), Vector2(-94, 26), Vector2(-112, 14)]),
	PackedVector2Array([Vector2(-2, 14), Vector2(-2, -34), Vector2(70, -32), Vector2(130, -18), Vector2(196, 22), Vector2(150, 20), Vector2(96, 16), Vector2(50, 14)]),
]

signal _done

var _player: Player
var _what := &""
var _arm := -1  # the one with the rock
var _from: Array[PackedVector2Array] = []  # the metal before...
var _to: Array[PackedVector2Array] = []  # ...and after
var _hits := 0
var _needed := 1
var _swing := -1.0  # seconds since it started, or -1
var _landed := false
var _heat := 0.0
var _admire := 0.0
var _shake := 0.0
var _t := 0.0
var _over := false
var _closing := 0  # frames left: so the key that closes it does nothing else
var _view := Control.new()
var _key := Label.new()
var _sparks := CPUParticles2D.new()


## The arm that holds something to hit with, or -1.
static func hammer_arm(player: Player) -> int:
	for i in Game.arm_count():
		if player.grabbed_by(i) is Pebble and player.grabbed_by(i) is not ThrownTool and player.grabbed_by(i) is not Pot:
			return i
	return -1


static func work(level: Node, player: Player, what: StringName) -> bool:
	var forge := Forge.new()
	forge._player = player
	forge._what = what
	level.add_child(forge)
	level.get_tree().paused = true
	await forge._done
	forge.get_tree().paused = false
	forge._over = true
	var made := forge._admire > 0.0
	forge.queue_free()
	if made:
		Recipes.make(what)
	return made


func _exit_tree() -> void:
	if not _over:
		get_tree().paused = false


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_arm = hammer_arm(_player)
	_lay_out()
	_needed = Recipes.INFO[_what]["hits"]
	_view.size = GuiScale.SCREEN
	_view.draw.connect(_draw_view)
	add_child(_view)
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.amount = 26
	_sparks.lifetime = 0.5
	_sparks.explosiveness = 1.0
	_sparks.position = ANVIL
	_sparks.direction = Vector2(0, -1)
	_sparks.spread = 75.0
	_sparks.gravity = Vector2(0, -40)  # hot, so the water carries them up
	_sparks.initial_velocity_min = 120.0
	_sparks.initial_velocity_max = 420.0
	_sparks.damping_min = 300.0
	_sparks.damping_max = 500.0
	_sparks.scale_amount_min = 3.0
	_sparks.scale_amount_max = 6.0
	_sparks.color = Color(1.0, 0.8, 0.45)
	_view.add_child(_sparks)
	_key.add_theme_font_size_override("font_size", 26)
	_key.add_theme_constant_override("outline_size", 6)
	_key.add_theme_color_override("font_outline_color", Color.BLACK)
	_view.add_child(_key)
	_key.text = "[%s]" % Settings.keys_text(Player.ARM_ACTIONS[_arm]).get_slice("/", 0)
	var back := Label.new()
	back.text = "[%s]" % Settings.keys_text("move_down").get_slice("/", 0)
	back.position = Vector2(1170, 660)
	back.modulate = Color(0.6, 0.68, 0.76)
	_view.add_child(back)


## Two lumps become a blade. For an upgrade, one more lump is hammered onto the blade's edge,
## and it gets bigger every time.
func _lay_out() -> void:
	if not Recipes.is_upgrade(_what):
		_from = PIECES
		_to = BLADE
		return
	var level: int = Recipes.INFO[_what]["level"]
	for piece in BLADE:
		_from.append(Transform2D(0.0, Vector2.ONE * (0.9 + 0.1 * (level - 1)), 0.0, Vector2.ZERO) * piece)
		_to.append(Transform2D(0.0, Vector2.ONE * (0.9 + 0.1 * level), 0.0, Vector2.ZERO) * piece)
	_from.append(Transform2D(0.0, Vector2(0.55, 0.55), 0.0, Vector2(50, -40)) * PIECES[0])
	_to.append(PackedVector2Array([Vector2(-100, -28), Vector2(-90, -40), Vector2(-30, -48), Vector2(40, -48), Vector2(110, -40), Vector2(170, -10), Vector2(90, -30), Vector2(0, -36)]))


func _process(delta: float) -> void:
	if _closing > 0:
		_closing -= 1
		if _closing == 0:
			_done.emit()
		return
	_t += delta
	_shake = move_toward(_shake, 0.0, delta * 60.0)
	_view.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
	_heat = move_toward(_heat, 0.0, delta * 0.25)
	if _admire > 0.0:
		_admire += delta
		if _admire > ADMIRE_TIME:
			_closing = 3
	elif _swing >= 0.0:
		_swing += delta
		if not _landed and _swing >= SWING_DOWN:
			_land()
		if _swing >= SWING_DOWN + SWING_BACK:
			_swing = -1.0
			if _hits >= _needed:
				_admire = 0.001
				_key.visible = false
	elif Input.is_action_just_pressed(Player.ARM_ACTIONS[_arm]):
		_swing = 0.0
		_landed = false
	elif _t > 0.2 and (Input.is_action_just_pressed("ui_cancel") or Input.is_action_just_pressed("move_down")):
		_closing = 3
	_key.position = _tool_at() + Vector2(48, -60)
	_view.queue_redraw()


func _land() -> void:
	_landed = true
	_hits += 1
	_heat = 1.0
	_shake = 9.0
	_sparks.restart()


## Menus and the like stay out of it.
func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ drawing

func _tool_at() -> Vector2:
	var up := 1.0
	if _swing >= 0.0:
		up = 1.0 - ease(_swing / SWING_DOWN, 2.0) if _swing < SWING_DOWN else ease((_swing - SWING_DOWN) / SWING_BACK, 0.5)
	return ANVIL + Vector2(0, -34) + RAISED * clampf(up, 0.0, 1.0) + Vector2(sin(_t * 1.7) * 6.0, sin(_t * 2.3) * 5.0) * up


func _draw_view() -> void:
	_view.draw_rect(Rect2(-40, -40, GuiScale.SCREEN.x + 80, GuiScale.SCREEN.y + 80), Color(0.01, 0.025, 0.05, 0.94))
	# The slab, seen from above it
	_view.draw_colored_polygon([Vector2(90, 760), Vector2(255, 372), Vector2(420, 350), Vector2(880, 346), Vector2(1035, 378), Vector2(1200, 760)], STONE)
	_view.draw_polyline([Vector2(90, 760), Vector2(255, 372), Vector2(420, 350), Vector2(880, 346), Vector2(1035, 378), Vector2(1200, 760)], STONE_EDGE, 5.0)
	for crack: PackedVector2Array in [[Vector2(300, 470), Vector2(352, 498), Vector2(340, 548), Vector2(392, 590)], [Vector2(965, 430), Vector2(930, 468), Vector2(968, 520)], [Vector2(820, 690), Vector2(868, 662), Vector2(930, 680)]]:
		_view.draw_polyline(crack, STONE.darkened(0.35), 3.0)
	for i in 6:
		_view.draw_circle(ANVIL, 250.0 - i * 34.0, Color(HOT, 0.012 + 0.03 * _heat))
	_draw_metal()
	_draw_arm()


func _draw_metal() -> void:
	var done := smoothstep(0.0, 1.0, float(_hits) / _needed)
	var color := COLD.lerp(HOT, _heat * 0.8)
	if _admire > 0.0:
		color = COLD.lightened(0.35 + 0.3 * sin(minf(_admire / 0.6, 1.0) * PI))
	for i in _from.size():
		var points := PackedVector2Array()
		for k in _from[i].size():
			points.append(ANVIL + _from[i][k].lerp(_to[i][k], done))
		_view.draw_colored_polygon(points, color)
		points.append(points[0])
		_view.draw_polyline(points, color.lightened(0.3), 3.0)


func _draw_arm() -> void:
	var tip := _tool_at()
	var rock := PackedVector2Array()
	for point: Vector2 in [Vector2(46, 0), Vector2(33, 40), Vector2(-10, 44), Vector2(-48, 24), Vector2(-42, -20), Vector2(-12, -46), Vector2(28, -36)]:
		rock.append(tip + point)
	var side := -1.0 if _arm % 2 == 0 else 1.0
	var from := Vector2(640.0 + side * 560.0, 800.0)
	var over := Vector2(640.0 + side * 400.0, tip.y - 90.0)
	for i in 41:  # thick at the bottom of the picture, thin at the rock
		var part := i / 40.0
		var at := from.lerp(over, part).lerp(over.lerp(tip + Vector2(side * 26.0, 0), part), part)
		_view.draw_circle(at, lerpf(74.0, 20.0, part), SKIN)
	for i in range(3, 20):
		var part := i / 20.0
		var at := from.lerp(over, part).lerp(over.lerp(tip + Vector2(side * 26.0, 0), part), part)
		_view.draw_circle(at + Vector2(-side, 0.6) * lerpf(34.0, 7.0, part), lerpf(15.0, 4.0, part), SUCKER)
	_view.draw_colored_polygon(rock, ROCK)
	rock.append(rock[0])
	_view.draw_polyline(rock, ROCK.darkened(0.3), 3.0)
	# The tip curls around it
	_view.draw_arc(tip, 40.0, -0.3 if side > 0.0 else PI - 1.2, 1.2 if side > 0.0 else PI + 0.3, 14, SKIN, 20.0)
