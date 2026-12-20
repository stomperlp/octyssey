extends Node
## Global game state (autoloaded as "Game"): unlocked abilities, debug keys,
## hit-stop and restarting. Controls live in settings.cfg (see Settings).

signal abilities_changed
signal help_toggled
signal hitboxes_toggled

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

var _hit_stop_active := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_abilities()
	Settings.reloaded.connect(_load_abilities)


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


func restart() -> void:
	Engine.time_scale = 1.0
	get_tree().reload_current_scene.call_deferred()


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
