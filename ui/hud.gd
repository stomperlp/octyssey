class_name Hud
extends CanvasLayer
## Health masks, the ink meter and the controls/debug help text.
## Key names in the help come from settings.cfg.

const MASK_FULL := Color(0.95, 0.95, 1.0)
const MASK_EMPTY := Color(0.3, 0.32, 0.4)
const INK_WIDTH := 160.0
const INK_COLOR := Color(0.32, 0.12, 0.45)
const INK_BACK := Color(0.03, 0.02, 0.05, 0.85)
const INK_DENIED := Color(0.9, 0.25, 0.3)

var _masks: Array[ColorRect] = []
var _help: Label
var _ink_back: ColorRect
var _ink_fill: ColorRect
var _ink_flash := 0.0
var _dash_cost := 0.0
var _limb_pips: Array[ColorRect] = []


func _ready() -> void:
	_help = Label.new()
	_help.position = Vector2(20, 80)
	_help.add_theme_font_size_override("font_size", 15)
	_help.add_theme_constant_override("outline_size", 4)
	_help.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(_help)
	_help.visible = Settings.get_value("debug", "show_help", true)
	Game.abilities_changed.connect(_refresh_help)
	Game.help_toggled.connect(func() -> void: _help.visible = not _help.visible)
	Settings.reloaded.connect(_refresh_help)
	_refresh_help()
	set_process(false)  # only runs while the ink bar is flashing


func bind(player: Player) -> void:
	for i in player.max_health:
		var mask := ColorRect.new()
		mask.size = Vector2(22, 28)
		mask.position = Vector2(20 + i * 30, 20)
		add_child(mask)
		_masks.append(mask)
	player.health_changed.connect(_on_health_changed)
	_on_health_changed(player.health, player.max_health)

	# Ink meter: one segment per dash
	_ink_back = ColorRect.new()
	_ink_back.color = INK_BACK
	_ink_back.position = Vector2(18, 56)
	_ink_back.size = Vector2(INK_WIDTH + 4.0, 14.0)
	add_child(_ink_back)
	_ink_fill = ColorRect.new()
	_ink_fill.color = INK_COLOR
	_ink_fill.position = Vector2(20, 58)
	_ink_fill.size = Vector2(INK_WIDTH, 10.0)
	add_child(_ink_fill)
	for i in range(1, 4):  # quarter marks
		var tick := ColorRect.new()
		tick.color = INK_BACK
		tick.position = Vector2(20 + INK_WIDTH * i / 4.0 - 1.0, 58)
		tick.size = Vector2(2, 10)
		add_child(tick)
	_dash_cost = player.dash_ink_cost
	# Limb pips: one per limb, lit while that many actions are in use
	for i in player.max_limbs:
		var pip := ColorRect.new()
		pip.size = Vector2(10, 10)
		pip.position = Vector2(192 + i * 14, 58)
		add_child(pip)
		_limb_pips.append(pip)
	player.limbs_changed.connect(_on_limbs_changed)
	_on_limbs_changed(0, player.max_limbs)
	player.ink_changed.connect(_on_ink_changed)
	player.ink_denied.connect(_on_ink_denied)
	_on_ink_changed(player.ink, player.max_ink)


func _on_ink_denied() -> void:
	_ink_flash = 0.3
	set_process(true)


func _process(delta: float) -> void:
	_ink_flash = maxf(0.0, _ink_flash - delta)
	_ink_back.color = INK_DENIED if fmod(_ink_flash, 0.1) > 0.05 else INK_BACK
	if _ink_flash <= 0.0:
		set_process(false)


func _on_ink_changed(current: float, maximum: float) -> void:
	_ink_fill.size.x = INK_WIDTH * current / maximum
	# Dim when there isn't enough left for a dash
	_ink_fill.color = INK_COLOR if current >= _dash_cost else INK_COLOR.darkened(0.5)


func _on_limbs_changed(used: int, _maximum: int) -> void:
	for i in _limb_pips.size():
		_limb_pips[i].color = Color(0.93, 0.36, 0.66) if i < used else Color(0.3, 0.2, 0.3)


func _on_health_changed(current: int, _maximum: int) -> void:
	for i in _masks.size():
		var color := MASK_FULL if i < current else MASK_EMPTY
		if _masks[i].color != color and is_inside_tree():
			# Pop the mask that changed
			_masks[i].pivot_offset = _masks[i].size * 0.5
			_masks[i].scale = Vector2(1.35, 1.35)
			create_tween().tween_property(_masks[i], "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_masks[i].color = color


func _refresh_help() -> void:
	var k := func(action: String) -> String:
		return Settings.keys_text(action)
	var on_off := func(ability: String) -> String:
		return "ON" if Game.has_ability(ability) else "off"
	_help.text = "\n".join([
		"Move: %s %s %s %s   Jump: %s (hold = higher)   Attack: %s   Dash: %s   Tentacles: %s and %s" % [
			k.call("move_left"), k.call("move_right"), k.call("move_up"), k.call("move_down"),
			k.call("jump"), k.call("attack"), k.call("dash"), k.call("tentacle_1"), k.call("tentacle_2")],
		"Dash and tentacle go in the direction you hold (8-way). Dash costs 15 ink; HOLD dash to go further and steer (up to 50).",
		"Tentacle: tap to yank an enemy in or grapple a wall; HOLD to keep hold of an enemy (they wriggle free quickly). Hold a weak one (pink bar) to eat it; chewing takes a moment.",
		"Eating heals and refills lots of ink; slashing enemies refills a little. Yellow critters: tentacle them for a snack of ink.",
		"Heal: hold %s on the ground, a wall or a ceiling (33 ink per mask)." % k.call("heal"),
		"Two tentacles, one key each, working separately: hold two things, grapple with one while carrying with the other, swing hand over hand.",
		"Limbs (pips next to the ink bar): up to 2 actions at once (slash, tentacle 1, tentacle 2).",
		"Float: keep holding jump while falling to sink slowly. Slashing or getting hit stops it; press jump again to float on.",
		"Enemy weights: tiny (throw them), small, normal (heavy, fights back), large/huge (can't grab: you latch on, let go to push off).",
		"Throw the tentacle at an angle into the floor, a wall or a ceiling for a burst of speed along it.",
		"Pebbles: hold a tentacle on one to carry it, %s to throw it (one per press), or slash it to knock it flying. Both hurt enemies." % k.call("throw"),
		"Hold up/down while attacking to aim (also into the floor/ceiling you're on; on a wall, hold toward it to slash it). Down-slash bounces off enemies and spikes.",
		"Cling: walk or jump into a wall, or hold up against a ceiling. Up/down to climb, jump to leap off or let go of a ceiling.",
		"Hold down at a ledge edge to hang off its side; keep holding to wrap underneath. Hold up at a ceiling's end to wrap back up.",
		"Teal rings: tentacle them to hang, jump to launch. Hook two points (one per tentacle) to hang between them; a hooked arm's key lets go and re-throws it. Planks: down + jump drops through.",
		"%s cling [%s]   %s dash [%s]   %s tentacle [%s]   %s float [%s]   %s hitboxes   %s restart   %s reload settings.cfg   %s hide this" % [
			k.call("debug_toggle_cling"), on_off.call("wall_cling"),
			k.call("debug_toggle_dash"), on_off.call("dash"),
			k.call("debug_toggle_tentacle"), on_off.call("tentacle"),
			k.call("debug_toggle_float"), on_off.call("float"),
			k.call("debug_toggle_hitboxes"),
			k.call("debug_restart"), k.call("debug_reload_settings"), k.call("debug_toggle_help")],
	])
