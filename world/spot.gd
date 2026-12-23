class_name Spot
extends Area2D
## Somewhere you can stand and press up: a Gate, a SavePoint, a TalkSpot. Handles the
## prompt and the key; what happens then is up to _use.
## The origin is on the floor, in the middle.

@export var label := ""  ## what the prompt says

var on := true:
	set(value):
		on = value
		_refresh()

var _player: Player
var _standing := false

@onready var _prompt: Label = $Prompt


func _ready() -> void:
	collision_layer = 0
	collision_mask = Player.LAYER_PLAYER
	body_entered.connect(func(body: Node2D) -> void: _set_player(body as Player))
	body_exited.connect(func(_body: Node2D) -> void: _set_player(null))
	Settings.reloaded.connect(_refresh)
	_refresh()


func _physics_process(_delta: float) -> void:
	# (Where you stood a moment ago: with arms planted on the ground, up also leans you off it)
	var stood := _standing
	_standing = is_instance_valid(_player) and _player.is_on_floor() and _player.state == Player.State.NORMAL and not _player.in_scene
	if on and is_instance_valid(_player) and not _player.in_scene and (stood or _standing) and Input.is_action_just_pressed("move_up"):
		_use(_player)


func _use(_by: Player) -> void:
	pass


## Where the octopus stands when it turns up here.
func arrival_position(body_height: float) -> Vector2:
	return global_position + Vector2(0.0, -body_height * 0.5 - 0.5)


func _set_player(player: Player) -> void:
	_player = player
	_refresh()


func _refresh() -> void:
	if not is_node_ready():
		return
	_prompt.visible = on and _player != null
	var level := owner as Level
	_prompt.text = "[%s] %s" % [Settings.keys_text("move_up"), "" if level != null and level.wordless else label]
	_prompt.pivot_offset = Vector2(_prompt.size.x * 0.5, _prompt.size.y)
	_prompt.scale = Vector2.ONE * GuiScale.amount()
