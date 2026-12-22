class_name Npc
extends TalkSpot
## Someone to talk to (connect to `talked`, like any TalkSpot). Looks at you, and can say
## short things without stopping the game (bark).
## The one drawn in npc.tscn is a placeholder: a texture on the Art node replaces it.

const BARK_TIME := 2.4

@export var npc_name := "Someone"

var _t := 0.0
var _bark_t := 0.0

@onready var _visual: Node2D = $Visual
@onready var _bark: Label = $Bark


func _ready() -> void:
	super()
	$Visual/Body.visible = ($Visual/Art as Sprite2D).texture == null
	_bark.visible = false


func _process(delta: float) -> void:
	_t += delta
	_visual.scale.y = 1.0 + 0.03 * sin(_t * 2.5)
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player != null and absf(player.global_position.x - global_position.x) > 8.0:
		_visual.scale.x = signf(player.global_position.x - global_position.x)
	_bark_t -= delta
	_bark.visible = _bark_t > 0.0


func bark(text: String) -> void:
	_bark.text = text
	_bark_t = BARK_TIME
	_bark.pivot_offset = Vector2(_bark.size.x * 0.5, _bark.size.y)
	_bark.scale = Vector2.ONE * GuiScale.amount()


func bark_any(texts: Array) -> void:
	bark(texts.pick_random())
