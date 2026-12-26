extends Node
## Global game state (autoloaded as "Game"): what you've unlocked, what's in your
## arms, what became of the bosses, hit-stop, restarting, travelling between
## levels and saving. Controls live in settings.cfg (see Settings), debug keys in Debug.

signal unlocked(what: StringName)  ## just gained it while playing
signal unlocks_changed  ## gained, lost or reset something
signal loadout_changed
signal pearls_changed
signal materials_changed
signal achieved(what: StringName)
signal said(text: String)  ## a short note for the player
signal leaving  ## off to another room or the title screen: close your menus

const FADE_TIME := 0.22
const TITLE := "res://ui/title_screen.tscn"
const FIRST_LEVEL := "res://levels/mothers_cave.tscn"
const SAVE_FORMAT := 2  # 1: from before arms had to be gained

## Small enemies at or below this health can be eaten. Set by the player
## from its nail damage (see Player.eat_threshold_mult).
var eat_threshold := 5.0

## What each limb carries (see Tools): the 4 arms, then the 4 legs, which are
## placeholders for now. Kept while travelling between levels.
var loadout: Array[StringName] = []

## The save hole you last rested at. Dying puts you back there.
var rest_level := ""
var rest_gate := ""
var _rest_room := ""  # what that room is called

## The gate (or save hole) you last came out of, and the level it's in. Restarting that
## level puts you there instead of at the Player node's spot.
var arrival_level := ""
var arrival_gate := ""

## How fast the game runs. Only for testing (see Debug).
var speed := 1.0:
	set(value):
		speed = value
		if not _hit_stop_active:
			Engine.time_scale = speed

## You're in a stored moment of another saved game (see restore): nothing is saved.
var saving_off := false

var pearls := 0  ## what you pay with (see earn_pearls)
var materials := {}  ## what to make things from (see Materials): how much of each

var _owned: Array[StringName] = []
var _fates := {}  # boss -> what became of it (see fate)
var _facts := {}  # everything else to know next time (see remember)
var _carry := {}  # health and ink taken along through a gate
var _put_at := Vector2.INF  # turn up right here instead of at a gate (see restore)
var _travelling := false
var _restarting := false
var _real_game := false  # started from the title screen
var _played := 0.0  # seconds
var games_started := 0  ## goes up whenever another game begins: a new one, or a saved one
var _looking := false  # for achievements, at the end of this frame
var _unsaved_for := -1.0  # seconds since the last save, or -1 if there was none
var _hit_stop_active := false
var _fade: ColorRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	reset_unlocks()
	_reset_loadout()
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.04, 0.07, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	layer.add_child(FpsCounter.new())
	for menu: CanvasLayer in [GameMenu.new(), PauseMenu.new(), SettingsMenu.new()]:
		menu.name = (menu.get_script() as Script).get_global_name()
		add_child.call_deferred(menu)  # (they need Debug, which comes after us)


func _process(delta: float) -> void:
	if _real_game and not get_tree().paused:
		_played += delta
		if _unsaved_for >= 0.0:
			_unsaved_for += delta


# ---------------------------------------------------------------- unlocks

## Do you have this ability or tool? (See Unlocks for what there is.)
func has(what: StringName) -> bool:
	return what in _owned


## You gained an ability or a tool. Every way of getting one ends up here.
func unlock(what: StringName) -> void:
	if not has(what):
		set_unlocked(what, true)
		unlocked.emit(what)
		_look_for_achievements()


## How good a tool you have: 0 not yet, 1 once you have it, more after each upgrade.
func tool_level(tool: StringName) -> int:
	return recall("level %s" % tool, 1) if has(tool) else 0


## One level better. Made at a Bench, see Recipes.
func upgrade(tool: StringName) -> void:
	remember("level %s" % tool, tool_level(tool) + 1)
	unlocks_changed.emit()
	said.emit("%s\n%s" % [Unlocks.title(tool), Tools.upgrade_text(tool, tool_level(tool))])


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
	elif not loadout.is_empty():
		_empty_missing_arms()
	unlocks_changed.emit()


## Back to what you start a new game with (see settings.cfg). A room that's run on its
## own, for testing, starts with everything.
func reset_unlocks() -> void:
	if not _real_game:
		unlock_everything()
		set_unlocked(Abilities.PEARL, false)
		return
	for what in Unlocks.all():
		set_unlocked(what, Settings.get_value("tools" if Unlocks.fits_arm(what) else "abilities", what, false))


## For testing. (Not the pearl: that's a choice.)
func unlock_everything() -> void:
	for what in Unlocks.all():
		if what != Abilities.PEARL:
			set_unlocked(what, true)


# ---------------------------------------------------------------- bosses

## What became of a boss. 0 (nothing yet) until something sets it. What the numbers
## mean is up to the boss, see Eel.Fate.
func fate(boss: StringName) -> int:
	return _fates.get(boss, 0)


## Saved right away, with everything else: there's no taking it back by quitting. So
## whatever you get out of it has to be yours before this.
func set_fate(boss: StringName, what: int) -> void:
	_fates[boss] = what
	save_progress()
	_look_for_achievements()


func forget_fates() -> void:
	_fates.clear()


# ---------------------------------------------------------------- pearls and materials

## PearlShower.pay does this with some glitter.
func earn_pearls(amount: int) -> void:
	pearls = maxi(pearls + amount, 0)
	pearls_changed.emit()


## Pays with them. False, and nothing's gone, if you don't have enough.
func spend_pearls(amount: int) -> bool:
	if pearls < amount:
		return false
	earn_pearls(-amount)
	return true


## How much of this you have (see Materials).
func material(what: StringName) -> int:
	return materials.get(what, 0)


## Also uses it up, if it's a negative amount.
func gain_material(what: StringName, amount: int) -> void:
	materials[what] = maxi(material(what) + amount, 0)
	materials_changed.emit()


# ---------------------------------------------------------------- what else to remember

## Small things a room or a character needs to know next time: a high score, whether
## you've met. Saved like everything else.
func remember(what: StringName, value: Variant) -> void:
	_facts[what] = value
	_look_for_achievements()


func recall(what: StringName, otherwise: Variant) -> Variant:
	return _facts.get(what, otherwise)


## How many of the things to remember start with this.
func count_facts(start: String) -> int:
	return _facts.keys().filter(func(what: StringName) -> bool: return what.begins_with(start)).size()


## Only a game started from the title screen keeps it for good.
func achieve(what: StringName) -> void:
	if not Achievements.has(what):
		Achievements.earn(what, _real_game)
		achieved.emit(what)


## Something changed that one may depend on, see Achievements.progress. Only in a real game:
## a room run on its own has everything from the start.
func _look_for_achievements() -> void:
	if _looking or not _counts_for_achievements():
		return
	_looking = true
	(func() -> void:
		_looking = false
		if _counts_for_achievements():
			for what in Achievements.due():
				achieve(what)).call_deferred()


func _counts_for_achievements() -> bool:
	return _real_game and not saving_off


# ---------------------------------------------------------------- arms

## How many arms you can use so far.
func arm_count() -> int:
	return Tools.FIRST_ARMS + int(has(Abilities.THIRD_ARM)) + int(has(Abilities.FOURTH_ARM))


## An arm is gone (only while testing): its tool moves to a bare one, if there is one.
func _empty_missing_arms() -> void:
	for slot in range(arm_count(), Tools.ARM_SLOTS):
		var tool := loadout[slot]
		if tool != Tools.NONE:
			loadout[slot] = Tools.NONE
			_find_arm_for(tool)
			loadout_changed.emit()


## Put a tool in an arm slot. There's one of each tool, so if another arm has it
## the two swap. Tools.NONE leaves the arm bare.
func equip(slot: int, tool: StringName) -> void:
	if slot < 0 or slot >= arm_count() or loadout[slot] == tool:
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
## first bare one. But never into the last bare one: you'd have nothing left to grab with.
func _find_arm_for(tool: StringName) -> void:
	if loadout.is_empty() or tool in loadout:
		return
	var bare := range(arm_count()).filter(func(slot: int) -> bool: return loadout[slot] == Tools.NONE)
	if bare.size() <= 1:
		return
	var meant := bare.filter(func(slot: int) -> bool: return _starting_tool(slot) == tool)
	equip(bare[0] if meant.is_empty() else meant[0], tool)


func _starting_tool(slot: int) -> StringName:
	var arms: Array = Settings.get_value("loadout", "arms", [])
	var tool := StringName(str(arms[slot])) if slot < arms.size() else Tools.NONE
	if not Tools.INFO.has(tool):
		push_warning("settings.cfg: unknown tool \"%s\" for arm %d" % [tool, slot + 1])
		return Tools.NONE
	return tool


# ---------------------------------------------------------------- levels

## Playing, rather than on the title screen?
func is_playing() -> bool:
	return get_tree().get_first_node_in_group("player") != null


## May a menu open now? Only while you're playing, and one thing at a time: no second menu,
## dialog or bench on top, and not on the way to another room.
func can_pause() -> bool:
	return is_playing() and not get_tree().paused and not is_travelling()


func is_travelling() -> bool:
	return _travelling or _restarting


func restart() -> void:
	if is_travelling() or not is_playing():
		return
	_restarting = true
	leaving.emit()
	_carry.clear()  # start over with full health
	Engine.time_scale = speed
	await get_tree().process_frame
	if get_tree().current_scene != null and get_tree().reload_current_scene() == OK:
		await get_tree().scene_changed
	get_tree().paused = false
	_restarting = false


## Back to the save hole you last rested at, or to the very start if you never did. You
## keep what you've found. (One room run on its own just starts over.)
func die() -> void:
	if is_travelling():
		return
	if rest_level == "" and not _real_game:
		restart()
		return
	_carry.clear()  # with full health
	if rest_level == "":
		_go(FIRST_LEVEL)
	else:
		_go(rest_level, rest_gate)


## Through a gate: fade out, switch level, come out of `gate` over there.
func travel(level_path: String, gate: String, player: Player) -> void:
	if is_travelling():
		return
	if not ResourceLoader.exists(level_path):
		push_error("This gate's target_level isn't set or doesn't exist: \"%s\"" % level_path)
		return
	_carry = {"health": player.health, "ink": player.ink}
	_go(level_path, gate)


func _go(scene: String, gate := "") -> void:
	_travelling = true
	leaving.emit()
	get_tree().paused = true
	Background.ask_for(scene)  # big rooms take a moment, so start right away
	await _fade_to(1.0)
	arrival_level = ResourceUID.ensure_path(scene)
	arrival_gate = gate
	Engine.time_scale = speed
	if get_tree().change_scene_to_packed(Background.fetch(scene) as PackedScene) == OK:
		await get_tree().scene_changed
	get_tree().paused = false
	_travelling = false
	_fade_to(0.0)


## The screen goes black for a moment, and meanwhile `what` happens.
func blink(what: Callable) -> void:
	if is_travelling():
		return
	_travelling = true
	get_tree().paused = true
	await _fade_to(1.0)
	what.call()
	get_tree().paused = false
	_travelling = false
	_fade_to(0.0)


## Called by a level once it's ready: moves the player to the gate they came
## through. False if they didn't come through one.
func arrive(level: Node, player: Player) -> bool:
	_look_for_achievements()  # (another room, or a save from before there were some of them)
	if not _carry.is_empty():
		player.health = mini(_carry["health"], player.max_health)
		player.ink = _carry["ink"]
		_carry.clear()
	if _put_at != Vector2.INF:
		player.arrive_at(_put_at)
		_put_at = Vector2.INF
		return true
	if arrival_gate == "" or level.scene_file_path != arrival_level:
		return false
	var gate := level.find_child(arrival_gate) as Spot
	if gate == null:  # (or a save hole that's gone by now: start at the beginning of the room)
		push_error("%s has no Gate or SavePoint called \"%s\"" % [arrival_level, arrival_gate])
	else:
		player.arrive_at(gate.arrival_position(player.body_size.y))
		if gate is SavePoint:
			(gate as SavePoint).take_in.call_deferred(player)  # you wake up inside
	return gate != null


func _fade_to(alpha: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", alpha, FADE_TIME)
	await tween.finished


# ---------------------------------------------------------------- starting and saving

## `save`: the arm to save it in (see SaveFile). 0: the first free one, or if there's none
## the one you're playing.
func new_game(save := 0) -> void:
	if is_travelling():
		return
	if save == 0:
		save = SaveFile.first_free()
	if save == 0:
		said.emit("All eight arms are taken.\nDelete a saved game first.")
		return
	SaveFile.use(save)
	_unsaved_for = -1.0
	_take_over({})
	reset_unlocks()
	_reset_loadout()
	loadout_changed.emit()
	_go(FIRST_LEVEL)


## Picks up at the save hole you last used. False if there's no save to go by.
## `save`: which one, or 0 for the one you played last.
func continue_game(save := 0) -> bool:
	if save == 0:
		save = SaveFile.latest()
	if save == 0 or is_travelling():
		return false
	SaveFile.use(save)
	var data := SaveFile.read()
	if data.is_empty():
		return false
	_unsaved_for = 0.0
	_take_over(data)
	_equip_from(data)
	var level: String = data.get("level", "")
	if ResourceLoader.exists(level):
		rest_level = level
		rest_gate = data.get("gate", "")
		_rest_room = data.get("room", "")
		_go(rest_level, rest_gate)
	else:
		_go(FIRST_LEVEL)
	return true


## What has happened so far in the game that starts now, as it's in the save. Nothing
## stays behind from the one before. (What you own comes after this, see _equip_from.)
func _take_over(data: Dictionary) -> void:
	_real_game = true
	saving_off = false
	_recall_all(data)


func _recall_all(data: Dictionary) -> void:
	games_started += 1
	_played = data.get("played", 0)
	_fates = data.get("fates", {})
	_facts = data.get("facts", {})
	materials = data.get("materials", {})
	materials_changed.emit()
	pearls = data.get("pearls", 0)
	pearls_changed.emit()
	_carry.clear()
	_forget_rest()


## What you own, as it's in the save.
func _equip_from(data: Dictionary) -> void:
	var owned: Array = data.get("owned", [])
	if data.get("format", 1) < 2:
		owned = owned + [Abilities.THIRD_ARM, Abilities.FOURTH_ARM]
	for what in Unlocks.all():
		set_unlocked(what, what in owned)
	var arms: Array = data.get("arms", [])
	loadout.fill(Tools.NONE)
	for slot in mini(arms.size(), Tools.ARM_SLOTS):
		equip(slot, StringName(str(arms[slot])))
	loadout_changed.emit()


## Everything since the last save is gone.
func to_title() -> void:
	if is_travelling():
		return
	_real_game = false
	saving_off = false
	_forget_rest()
	_go(TITLE)


func _forget_rest() -> void:
	rest_level = ""
	rest_gate = ""
	_rest_room = ""


## You rest here: this is where you come back to, and everything is saved. A boss's room
## does this by itself right before the fight.
func save_at(spot: Spot) -> Error:
	var level := spot.owner as Level
	rest_level = level.scene_file_path
	rest_gate = spot.name
	_rest_room = level.title
	arrival_level = rest_level
	arrival_gate = rest_gate
	return save_progress()


## Writes down what you have and what has happened. You still come back to the hole you
## last rested at. Only a game started from the title screen is saved: a test, or one room
## run from the editor, leaves your saves alone.
func save_progress() -> Error:
	if not _real_game or rest_level == "":
		return ERR_UNAVAILABLE
	if saving_off:
		return ERR_LOCKED
	var err := SaveFile.write(_everything())
	if err == OK:
		_unsaved_for = 0.0
	else:
		said.emit("Couldn't save! (%s)" % error_string(err))
	return err


## All there is to know about the game so far.
func _everything() -> Dictionary:
	return {
		"format": SAVE_FORMAT,
		"owned": _owned,
		"arms": loadout.slice(0, Tools.ARM_SLOTS),
		"fates": _fates,
		"facts": _facts,
		"materials": materials,
		"pearls": pearls,
		"level": rest_level,
		"gate": rest_gate,
		"room": _rest_room,
		"played": int(_played),
		"saved_at": Time.get_unix_time_from_system(),
	}


## This very moment, wherever you are, for testing (see Debug.store). The room itself isn't
## in it: that starts over.
func snapshot() -> Dictionary:
	var player := get_tree().get_first_node_in_group("player") as Player
	var level := get_tree().current_scene as Level
	var moment := _everything()
	moment.merge({
		"title": level.title,
		"scene": level.scene_file_path,
		"at": player.global_position,
		"health": player.health,
		"ink": player.ink,
		"came_from": arrival_gate if arrival_level == level.scene_file_path else "",
		"save": SaveFile.slot if _real_game else 0,
	})
	return moment.duplicate(true)


## Back to a snapshot. It goes on from there: in your saved game too, if that's where it was
## taken. A moment from another one doesn't touch the saved game you're in.
func restore(moment: Dictionary) -> void:
	if is_travelling() or not ResourceLoader.exists(moment["scene"]):
		return
	moment = moment.duplicate(true)
	saving_off = _real_game and moment["save"] != SaveFile.slot
	_recall_all(moment)
	_equip_from(moment)
	rest_level = moment["level"]
	rest_gate = moment["gate"]
	_rest_room = moment["room"]
	_carry = {"health": moment["health"], "ink": moment["ink"]}
	_put_at = moment["at"]
	_go(moment["scene"], moment["came_from"])


## For the pause menu.
func last_saved_text() -> String:
	if not _real_game:
		return "This room was started on its own: nothing is saved."
	if saving_off:
		return "Nothing is saved: this moment is from another saved game."
	if _unsaved_for < 0.0:
		return "Not saved yet."
	return "Last saved %s ago." % time_text(_unsaved_for)


## Seconds played in this saved game (pauses don't count).
func played() -> float:
	return _played


func time_text(seconds: float) -> String:
	var minutes := int(seconds / 60.0)
	if minutes < 1:
		return "less than a minute"
	return "%d min" % minutes if minutes < 60 else "%d h %02d min" % [minutes / 60, minutes % 60]


# ---------------------------------------------------------------- hit-stop

## Freezes the game for a split second so hits feel weighty.
func hit_stop(duration: float) -> void:
	if _hit_stop_active or not Settings.get_value("general", "hit_freeze", true):
		return
	_hit_stop_active = true
	Engine.time_scale = 0.05 * speed
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = speed
	_hit_stop_active = false


## The same but longer and not as still: for a moment that should sink in.
func slow_motion(slow: float, duration: float) -> void:
	if not Settings.get_value("general", "hit_freeze", true):
		return
	while _hit_stop_active:  # the hit that caused it comes first
		await get_tree().process_frame
	if is_travelling():
		return
	_hit_stop_active = true
	Engine.time_scale = slow * speed
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = speed
	_hit_stop_active = false
