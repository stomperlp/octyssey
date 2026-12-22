class_name Gate
extends Area2D
## A door to another level: stand in front of it and press up.
## Drop gate.tscn into a level (its origin is the middle of the doorstep, so put
## it right on the floor) and set these in the Inspector:
##   target_level   the scene it leads to
##   target_gate    name of the Gate node you come out of over there
##   label          what the prompt calls the place
## Doors work one way each: for a round trip, put a gate in both levels that
## point at each other.

const GLOW_IDLE := Color(0.7, 0.7, 0.7)
const GLOW_NEAR := Color(1.5, 1.5, 1.5)
const GLOW_SHUT := Color(0.12, 0.12, 0.15)

@export_file("*.tscn") var target_level := ""
@export var target_gate := "Gate"
@export var label := ""

## Shut: it stays dark and won't let you through (during a boss fight).
var shut := false:
	set(value):
		shut = value
		_prompt.visible = _player != null and not shut

var _player: Player
var _time := 0.0

@onready var _glow: Node2D = $Visual/Glow
@onready var _prompt: Label = $Prompt


func _ready() -> void:
	collision_layer = 0
	collision_mask = Player.LAYER_PLAYER
	body_entered.connect(func(body: Node2D) -> void: _set_player(body as Player))
	body_exited.connect(func(_body: Node2D) -> void: _set_player(null))
	Settings.reloaded.connect(_refresh_prompt)
	_glow.modulate = GLOW_IDLE
	_prompt.visible = false
	_refresh_prompt()


func _physics_process(delta: float) -> void:
	_time += delta
	_glow.scale = Vector2.ONE * (1.0 + 0.04 * sin(_time * 2.5))
	_glow.modulate = _glow.modulate.lerp(GLOW_SHUT if shut else GLOW_NEAR if _player != null else GLOW_IDLE, minf(1.0, 8.0 * delta))
	if not shut and is_instance_valid(_player) and _player.is_on_floor() and _player.state == Player.State.NORMAL \
			and Input.is_action_just_pressed("move_up"):
		Game.travel(target_level, target_gate, _player)


## Where the octopus stands when it comes out of this door.
func arrival_position(body_height: float) -> Vector2:
	return global_position + Vector2(0.0, -body_height * 0.5 - 0.5)


func _set_player(player: Player) -> void:
	_player = player
	_prompt.visible = player != null and not shut


func _refresh_prompt() -> void:
	_prompt.text = "[%s] %s" % [Settings.keys_text("move_up"), label if label != "" else "Enter"]
