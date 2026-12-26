class_name Hud
extends CanvasLayer
## Health masks, the ink meter, pearls, scrap metal, the four arms, notes (what you just gained,
## "Saved") and achievements.

const MASK_FULL := Color(0.95, 0.95, 1.0)
const MASK_SAFE := Color(1.0, 0.82, 0.35)  # nothing can hurt you (see Debug)
const MASK_EMPTY := Color(0.3, 0.32, 0.4)
const MOST_MASKS := 6  # that fit next to the arms
const INK_WIDTH := 160.0
const INK_SECTION := 50.0  # the bar has a mark every this much ink: enough to heal once
const INK_COLOR := Color(0.32, 0.12, 0.45)
const INK_BACK := Color(0.03, 0.02, 0.05, 0.85)
const INK_DENIED := Color(0.9, 0.25, 0.3)
const NOTE_TIME := 6.0
const NOTE_LOW := Vector2(240, 556)
const NOTE_HIGH := Vector2(240, 130)  # so it doesn't cover the octopus
const LOW_DOWN := 500.0  # that far down the screen it would
const ARM_SLOT_SCENE := preload("res://ui/arm_slot.tscn")

var _masks: Array[ColorRect] = []
var _new_achievements: Array[StringName] = []  # the ones being shown, and those that wait
var _ink_back: ColorRect
var _ink_fill: ColorRect
var _heal_key := Label.new()  # lights up when there's ink to heal with and something to heal
var _player: Player
var _health := 0
var _max_health := 0
var _ink := 0.0
var _ink_flash := 0.0
var _dash_cost := 0.0
var _arm_slots: Array[ArmSlot] = []
var _pearls := Label.new()
var _scrap := Label.new()
var _note: Label
var _note_tween: Tween


func _ready() -> void:
	_note = Label.new()
	_note.position = NOTE_LOW
	_note.size = Vector2(800, 60)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_font_size_override("font_size", 18)
	_note.add_theme_constant_override("outline_size", 5)
	_note.add_theme_color_override("font_outline_color", Color.BLACK)
	_note.modulate.a = 0.0
	var low := CanvasLayer.new()
	low.layer = layer
	add_child(low)
	low.add_child(_note)
	GuiScale.add(low, Vector2(640, 720))
	GuiScale.add(self)
	var pearl := PearlShower.picture()
	pearl.position = Vector2(28, 88)
	add_child(pearl)
	_pearls.position = Vector2(42, 76)
	_pearls.add_theme_font_size_override("font_size", 16)
	add_child(_pearls)
	_pearls.visibility_changed.connect(func() -> void: pearl.visible = _pearls.visible)
	_pearls.text = str(Game.pearls)
	_pearls.visible = Game.pearls > 0
	var piece := Scrap.picture()
	piece.position = Vector2(108, 88)
	add_child(piece)
	_scrap.position = Vector2(124, 76)
	_scrap.add_theme_font_size_override("font_size", 16)
	for number: Label in [_pearls, _scrap, _heal_key]:  # readable whatever is behind it
		number.add_theme_constant_override("outline_size", 6)
		number.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.09))
	add_child(_scrap)
	_scrap.visibility_changed.connect(func() -> void: piece.visible = _scrap.visible)
	_on_materials_changed()
	piece.visible = _scrap.visible
	Game.materials_changed.connect(_on_materials_changed)
	Game.pearls_changed.connect(_on_pearls_changed)
	Game.unlocked.connect(_on_unlocked)
	Game.achieved.connect(_on_achieved)
	Game.said.connect(_show_note.bind(2.0))
	Debug.invulnerable_toggled.connect(func() -> void: _on_health_changed(_health, _max_health))
	Settings.reloaded.connect(_refresh_arms)
	Game.loadout_changed.connect(_refresh_arms)
	Game.unlocks_changed.connect(_refresh_arms)
	set_process(false)  # only runs while the ink bar is flashing


func bind(player: Player) -> void:
	_player = player
	player.tools_changed.connect(_refresh_arms)
	player.health_changed.connect(_on_health_changed)
	_on_health_changed(player.health, player.max_health)

	# Ink meter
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
	for i in range(1, ceili(player.max_ink / INK_SECTION)):
		var tick := ColorRect.new()
		tick.name = "InkMark%d" % i
		tick.color = INK_BACK
		tick.position = Vector2(20 + INK_WIDTH * i * INK_SECTION / player.max_ink - 1.0, 58)
		tick.size = Vector2(2, 10)
		add_child(tick)
	_dash_cost = player.dash_ink_cost
	_heal_key.position = Vector2(20 + INK_WIDTH - 24, 72)  # next to the scrap
	_heal_key.size = Vector2(24, 26)
	_heal_key.pivot_offset = _heal_key.size * 0.5
	_heal_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heal_key.add_theme_font_size_override("font_size", 20)
	_heal_key.add_theme_color_override("font_color", MASK_FULL)
	var beat := _heal_key.create_tween().set_loops()
	beat.tween_property(_heal_key, "scale", Vector2.ONE * 1.2, 0.35).set_trans(Tween.TRANS_SINE)
	beat.tween_property(_heal_key, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_SINE)
	_heal_key.visible = false
	add_child(_heal_key)
	# One slot per arm: its tool, its key and what it has grabbed (see ArmSlot)
	for i in Tools.ARM_SLOTS:
		var slot := ARM_SLOT_SCENE.instantiate() as ArmSlot
		slot.position = Vector2(196 + i * 52, 12)
		add_child(slot)
		_arm_slots.append(slot)
	_refresh_arms()
	player.arms_changed.connect(_on_arms_changed)
	player.arm_grab_changed.connect(_on_arm_grab_changed)
	_on_arms_changed(0)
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
	_ink = current
	_offer_healing()
	# Dim when there isn't enough left for a dash
	_ink_fill.color = INK_COLOR if current >= _dash_cost else INK_COLOR.darkened(0.5)


func _on_arms_changed(busy: int) -> void:
	for i in _arm_slots.size():
		_arm_slots[i].set_busy(busy & (1 << i) != 0)


func _on_arm_grab_changed(arm: int, thing: Node2D, carried: bool) -> void:
	_arm_slots[arm].set_grabbed(thing, carried)


func _on_pearls_changed() -> void:
	_pearls.text = str(Game.pearls)
	_pearls.visible = Game.pearls > 0
	_pearls.modulate = Color(1.6, 1.5, 1.0)
	create_tween().tween_property(_pearls, "modulate", Color.WHITE, 0.6)


func _on_materials_changed() -> void:
	var much := Game.material(Materials.SCRAP)
	_scrap.text = str(much)
	_scrap.visible = much > 0
	_scrap.modulate = Color(1.6, 1.3, 0.9)
	create_tween().tween_property(_scrap, "modulate", Color.WHITE, 0.6)


func _refresh_arms() -> void:
	for i in _arm_slots.size():
		_arm_slots[i].visible = i < Game.arm_count()
		_arm_slots[i].set_tool(Game.loadout[i], Settings.keys_text(Player.ARM_ACTIONS[i]).get_slice("/", 0), _player.carrying.tools_out.has(Game.loadout[i]))


## The key for it, under the ink, like the ones under the arms.
func _offer_healing() -> void:
	_heal_key.text = Settings.keys_text("heal").get_slice("/", 0)
	_heal_key.visible = _health < _max_health and _ink >= INK_SECTION


func _on_health_changed(current: int, maximum: int) -> void:
	_health = current
	_max_health = maximum
	_offer_healing()
	while _masks.size() < mini(maximum, MOST_MASKS):
		var mask := ColorRect.new()
		mask.size = Vector2(22, 28)
		mask.position = Vector2(20 + _masks.size() * 30, 20)
		add_child(mask)
		_masks.append(mask)
	while _masks.size() > maximum:
		(_masks.pop_back() as ColorRect).queue_free()
	for i in _masks.size():
		var color := MASK_EMPTY if i >= current else MASK_SAFE if Debug.invulnerable else MASK_FULL
		if _masks[i].color != color and is_inside_tree():
			# Pop the mask that changed
			_masks[i].pivot_offset = _masks[i].size * 0.5
			_masks[i].scale = Vector2(1.35, 1.35)
			create_tween().tween_property(_masks[i], "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_masks[i].color = color


## Says what you just gained and how to use it, then fades away.
func _on_unlocked(what: StringName) -> void:
	if (get_parent() as Level).wordless:
		_show_note(Unlocks.title(what), 2.0)  # what's around you shows what it's for
		return
	var text := "%s\n%s" % [Unlocks.title(what), Unlocks.how_to(what)]
	if Unlocks.fits_arm(what) and what not in Game.loadout:
		text += "\nPut it in an arm: %s" % Settings.keys_text("menu")
	_show_note(text, NOTE_TIME)


func _on_achieved(what: StringName) -> void:
	_new_achievements.append(what)
	if _new_achievements.size() == 1:
		_show_achievements.call_deferred()  # (all that come at once)


## Slides in at the bottom right for a while. Then the ones that came meanwhile.
func _show_achievements() -> void:
	var names := _new_achievements.map(func(what: StringName) -> String: return Achievements.INFO[what]["name"])
	var shown := _new_achievements.size()
	var layer := CanvasLayer.new()
	layer.layer = layer.layer + 1
	add_child(layer)
	GuiScale.add(layer, GuiScale.SCREEN)
	var panel := PanelContainer.new()
	panel.name = "Achievement"
	panel.theme = SettingsMenu.THEME
	panel.add_theme_stylebox_override("panel", SettingsMenu.THEME.get_stylebox("pressed", "Button"))
	var label := Label.new()
	if shown > 1:
		label.text = "%d achievements\n%s" % [shown, "\n".join(names)]
	else:
		label.text = "Achievement: %s" % names[0]
		if not (get_parent() as Level).wordless:
			label.text += "\n%s" % Achievements.INFO[_new_achievements[0]]["text"]
	panel.add_child(label)
	layer.add_child(panel)
	var spot := GuiScale.SCREEN - panel.get_combined_minimum_size() - Vector2(20, 20)
	panel.position = Vector2(GuiScale.SCREEN.x, spot.y)
	var tween := create_tween()
	tween.tween_property(panel, "position:x", spot.x, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_interval(NOTE_TIME)
	tween.tween_property(panel, "modulate:a", 0.0, 0.6)
	tween.tween_callback(layer.queue_free)
	tween.tween_callback(func() -> void:
		_new_achievements = _new_achievements.slice(shown)
		if not _new_achievements.is_empty():
			_show_achievements())


func _show_note(text: String, how_long: float) -> void:
	_note.text = text
	var player := (get_parent() as Level).player
	var in_the_way := player != null and player.get_global_transform_with_canvas().origin.y > LOW_DOWN
	_note.position = NOTE_HIGH if in_the_way else NOTE_LOW
	if _note_tween != null:
		_note_tween.kill()
	_note_tween = create_tween()
	_note_tween.tween_property(_note, "modulate:a", 1.0, 0.3)
	_note_tween.tween_interval(how_long)
	_note_tween.tween_property(_note, "modulate:a", 0.0, 0.8)
