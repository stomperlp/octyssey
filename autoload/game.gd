extends Node
## Global game state (autoloaded as "Game"): what you've unlocked, what's in your
## arms, hit-stop, restarting and travelling between levels. Controls live in
## settings.cfg (see Settings), debug keys in Debug.

signal unlocked(what: StringName)  ## just gained it while playing
signal unlocks_changed  ## gained, lost or reset something
signal loadout_changed

const FADE_TIME := 0.22

## Small enemies at or below this health can be eaten. Set by the player
## from its nail damage (see Player.eat_threshold_mult).
var eat_threshold := 5.0

## What each limb carries (see Tools): the 4 arms, then the 4 legs, which are
## placeholders for now. Kept while travelling between levels.
var loadout: Array[StringName] = []

## The gate we last came through, and the level it's in. Dying or restarting
## there puts you back at that gate instead of at the Player node's spot.
var arrival_level := ""
var arrival_gate := ""

var _owned: Array[StringName] = []
var _carry := {}  # health and ink taken along through a gate
var _travelling := false
var _hit_stop_active := false
var _fade: ColorRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_reset_unlocks()
	_reset_loadout()
	Settings.reloaded.connect(_reset_unlocks)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.04, 0.07, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	add_child((load("res://ui/tool_menu.tscn") as PackedScene).instantiate())


# ---------------------------------------------------------------- unlocks

## Do you have this ability or tool? (See Unlocks for what there is.)
func has(what: StringName) -> bool:
	return what in _owned


## You gained an ability or a tool. Every way of getting one ends up here.
func unlock(what: StringName) -> void:
	if not has(what):
		set_unlocked(what, true)
		unlocked.emit(what)


## Give or take something without any fuss, for the debug panel and tests.
func set_unlocked(what: StringName, on: bool) -> void:
	if not Unlocks.exists(what):
		push_error("There's no ability or tool called \"%s\" (see Unlocks)" % what)
		return
	if on == has(what):
		return
	if on:
		_owned.append(what)
	else:
		_owned.erase(what)
	if Unlocks.fits_arm(what):
		if on:
			_find_arm_for(what)
		elif what in loadout:
			equip(loadout.find(what), Tools.NONE)
	unlocks_changed.emit()


func _reset_unlocks() -> void:
	for what in Unlocks.all():
		set_unlocked(what, Settings.get_value("tools" if Unlocks.fits_arm(what) else "abilities", what, true))


# ---------------------------------------------------------------- arms

## Put a tool in an arm slot. There's one of each tool, so if another arm has it
## the two swap. Tools.NONE leaves the arm bare.
func equip(slot: int, tool: StringName) -> void:
	if slot < 0 or slot >= Tools.ARM_SLOTS or loadout[slot] == tool:
		return
	if tool != Tools.NONE and not has(tool):
		return
	var other := loadout.find(tool) if tool != Tools.NONE else -1
	if other >= 0:
		loadout[other] = loadout[slot]
	loadout[slot] = tool
	loadout_changed.emit()


func _reset_loadout() -> void:
	loadout.resize(Tools.ARM_SLOTS + Tools.LEG_SLOTS)
	loadout.fill(Tools.NONE)
	for slot in Tools.ARM_SLOTS:
		equip(slot, _starting_tool(slot))


## A tool you just got goes into the arm settings.cfg has it in, or else into the
## first bare one.
func _find_arm_for(tool: StringName) -> void:
	if loadout.is_empty() or tool in loadout:
		return
	for slot in Tools.ARM_SLOTS:
		if _starting_tool(slot) == tool and loadout[slot] == Tools.NONE:
			equip(slot, tool)
			return
	var bare := loadout.find(Tools.NONE)
	if bare < Tools.ARM_SLOTS:
		equip(bare, tool)


func _starting_tool(slot: int) -> StringName:
	var arms: Array = Settings.get_value("loadout", "arms", [])
	var tool := StringName(str(arms[slot])) if slot < arms.size() else Tools.NONE
	if not Tools.INFO.has(tool):
		push_warning("settings.cfg: unknown tool \"%s\" for arm %d" % [tool, slot + 1])
		return Tools.NONE
	return tool


# ---------------------------------------------------------------- levels

func is_travelling() -> bool:
	return _travelling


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


# ---------------------------------------------------------------- hit-stop

## Freezes the game for a split second so hits feel weighty.
func hit_stop(duration: float) -> void:
	if _hit_stop_active:
		return
	_hit_stop_active = true
	Engine.time_scale = 0.05
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0
	_hit_stop_active = false
