class_name Spot
extends Area2D
## Somewhere you can stand and press up: a Gate, a SavePoint, a LoreNote, a Bench, or
## somebody to talk to (TalkSpot). Handles the prompt and the key; what happens then is up
## to _use. With two within reach, only the nearer one counts.
## The origin is on the floor, in the middle.

@export var label := ""  ## what the prompt says

var on := true  ## off, there's no prompt and up does nothing (during a fight, for example)

var _player: Player  # standing here, or null
var _standing := false

@onready var _prompt: Label = $Prompt


func _ready() -> void:
	add_to_group("spots")
	collision_layer = 0
	collision_mask = Player.LAYER_PLAYER
	body_entered.connect(func(body: Node2D) -> void: _player = body as Player)
	body_exited.connect(func(_body: Node2D) -> void: _player = null)
	Settings.reloaded.connect(_write_prompt)
	_prompt.visible = false
	_write_prompt()


func _physics_process(_delta: float) -> void:
	# (Where you stood a moment ago: with arms planted on the ground, up also leans you off it)
	var stood := _standing
	_standing = is_instance_valid(_player) and _player.is_on_floor() and _player.state == Player.State.NORMAL and not _player.in_scene and not Debug.flying
	var here := _you_are_here()
	_prompt.visible = on and here
	if here and (stood or _standing) and Input.is_action_just_pressed("move_up") and not _player.looking:
		if on:
			_prompt.visible = false  # (a talk stops the game with it still there)
			_use(_player)
		else:
			_refuse()


func _use(_by: Player) -> void:
	pass


## You tried, but it's off.
func _refuse() -> void:
	pass


## Where the octopus stands when it turns up here.
func arrival_position(body_height: float) -> Vector2:
	return global_position + Vector2(0.0, -body_height * 0.5 - 0.5)


## At this one, rather than at another next to it? (In a cutscene you're nowhere.)
func _you_are_here() -> bool:
	return is_instance_valid(_player) and not _player.in_scene and _nearest() == self


## Of all those the octopus is at right now. Ones that are off don't get in the way.
func _nearest() -> Spot:
	var best: Spot = null
	for spot: Spot in get_tree().get_nodes_in_group("spots"):
		if spot._player != _player:
			continue
		if best == null or (spot._distance() < best._distance() if spot.on == best.on else spot.on):
			best = spot
	return best


func _distance() -> float:
	return absf(_player.global_position.x - global_position.x)


func _write_prompt() -> void:
	var level := owner as Level
	_prompt.text = "[%s] %s" % [Settings.keys_text("move_up"), "" if level != null and level.wordless else label]
	_fit(_prompt)


## Floating texts follow the GUI size too, growing up from where they are.
func _fit(text: Label) -> void:
	text.pivot_offset = Vector2(text.size.x * 0.5, text.size.y)
	text.scale = Vector2.ONE * GuiScale.amount()
