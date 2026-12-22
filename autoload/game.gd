extends Node
## Global game state (autoloaded as "Game"): unlocked abilities, debug keys,
## hit-stop and restarting. Controls live in settings.cfg (see Settings).

signal abilities_changed
signal help_toggled
signal hitboxes_toggled
signal loadout_changed

## Abilities the octopus has unlocked. Starting values come from settings.cfg;
## the debug keys (F1/F2/F4 by default) toggle them while testing.
var abilities := {
	"wall_cling": true,
	"dash": true,
	"tentacle": true,
	"float": true,
}

## Small enemies at or below this health can be eaten. Set by the player
## from its nail damage (see Player.eat_threshold_mult).
var eat_threshold := 5.0

const FADE_TIME := 0.22

## The gate we last came through, and the level it's in. Dying or restarting
## there puts you back at that gate instead of at the Player node's spot.
var arrival_level := ""
var arrival_gate := ""

var _carry := {}  # health and ink taken along through a gate
var _travelling := false
var _fade: ColorRect
## What each limb carries (see Tools): the 4 arms, then the 4 legs, which are
## placeholders for now. Kept while travelling between levels.
var loadout: Array[StringName] = []

var _hit_stop_active := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_abilities()
	Settings.reloaded.connect(_load_abilities)
	_load_loadout()
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.04, 0.07, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	add_child((load("res://ui/tool_menu.tscn") as PackedScene).instantiate())


func has_ability(ability: String) -> bool:
	return abilities.get(ability, false)


func toggle_ability(ability: String) -> void:
	abilities[ability] = not has_ability(ability)
	abilities_changed.emit()


## Freezes the game for a split second so hits feel weighty.
func hit_stop(duration: float) -> void:
	if _hit_stop_active:
		return
	_hit_stop_active = true
	Engine.time_scale = 0.05
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0
	_hit_stop_active = false


func is_travelling() -> bool:
	return _travelling


## Put a tool in an arm slot. There's one of each tool, so if another arm has it
## the two swap. Tools.NONE leaves the arm bare.
func equip(slot: int, tool: StringName) -> void:
	if slot < 0 or slot >= Tools.ARM_SLOTS or loadout[slot] == tool:
		return
	var other := loadout.find(tool) if tool != Tools.NONE else -1
	if other >= 0:
		loadout[other] = loadout[slot]
	loadout[slot] = tool
	loadout_changed.emit()


func restart() -> void:
	if _travelling:
		return
	_carry.clear()  # start over with full health
	Engine.time_scale = 1.0
	get_tree().reload_current_scene.call_deferred()


## Through a gate: fade out, switch level, come out of `gate` over there.
func travel(level_path: String, gate: String, player: Player) -> void:
	if _travelling:
		return
	if not ResourceLoader.exists(level_path):
		push_error("This gate's target_level isn't set or doesn't exist: \"%s\"" % level_path)
		return
	_travelling = true
	_carry = {"health": player.health, "ink": player.ink}
	get_tree().paused = true
	await _fade_to(1.0)
	arrival_level = ResourceUID.ensure_path(level_path)
	arrival_gate = gate
	Engine.time_scale = 1.0
	if get_tree().change_scene_to_file(level_path) == OK:
		await get_tree().scene_changed
	get_tree().paused = false
	_travelling = false
	_fade_to(0.0)


## Called by a level once it's ready: moves the player to the gate they came
## through, if they came through one.
func arrive(level: Node, player: Player) -> void:
	if arrival_gate == "" or level.scene_file_path != arrival_level:
		return
	var gate := level.find_child(arrival_gate) as Gate
	if gate == null:
		push_error("%s has no Gate called \"%s\"" % [arrival_level, arrival_gate])
	else:
		player.arrive_at(gate.arrival_position(player.body_size.y))
	if not _carry.is_empty():
		player.health = _carry["health"]
		player.ink = _carry["ink"]
		_carry.clear()


func _fade_to(alpha: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", alpha, FADE_TIME)
	await tween.finished


func _load_loadout() -> void:
	loadout.resize(Tools.ARM_SLOTS + Tools.LEG_SLOTS)
	loadout.fill(Tools.NONE)
	var start: Array = Settings.get_value("loadout", "arms", ["shield", "slash", "", ""])
	for i in mini(start.size(), Tools.ARM_SLOTS):
		var tool := StringName(str(start[i]))
		if Tools.INFO.has(tool):
			loadout[i] = tool
		else:
			push_warning("settings.cfg: unknown tool \"%s\" for arm %d" % [tool, i + 1])


func _load_abilities() -> void:
	for ability in abilities.keys():
		abilities[ability] = Settings.get_value("abilities", ability, true)
	abilities_changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("debug_toggle_cling"):
		toggle_ability("wall_cling")
	elif event.is_action_pressed("debug_toggle_dash"):
		toggle_ability("dash")
	elif event.is_action_pressed("debug_toggle_tentacle"):
		toggle_ability("tentacle")
	elif event.is_action_pressed("debug_toggle_float"):
		toggle_ability("float")
	elif event.is_action_pressed("debug_toggle_help"):
		help_toggled.emit()
	elif event.is_action_pressed("debug_toggle_hitboxes"):
		hitboxes_toggled.emit()
	elif event.is_action_pressed("debug_reload_settings"):
		Settings.load_settings()
	elif event.is_action_pressed("debug_restart"):
		restart()
