class_name Trinket
extends Item
## A trinket to pull in with a bare tentacle, once per saved game. `gives` says which one
## (see Trinkets). It turns slowly and glints, so you notice it from far away.

const TINT := Color(0.65, 0.95, 1.0)

@export var gives := Trinkets.SHELL
@export var light_reach := 130.0  ## how far it glows in a dark room

var _t := randf() * TAU

@onready var _visual: Node2D = $Visual
@onready var _glint: Polygon2D = $Visual/Glint


func _ready() -> void:
	super()
	if not Trinkets.INFO.has(gives):
		push_error("%s gives \"%s\", which isn't a trinket (see Trinkets)" % [name, gives])
	if Trinkets.has(gives):
		reachable = false
		queue_free()
		return
	add_child(Glow.light(light_reach, TINT, 0.8))


func _process(delta: float) -> void:
	_t += delta
	_visual.position.y = sin(_t * 1.8) * 3.0
	_visual.rotation = sin(_t * 0.9) * 0.15
	var glint := maxf(0.0, sin(_t * 2.4))
	_glint.scale = Vector2.ONE * glint * glint * 1.3


func _take(by: Player) -> void:
	Trinkets.find(gives)
	Puff.pop(by.get_parent(), by.global_position, TINT, 20, Vector2(10, 8))
	by.shake(2.0)
	Game.said.emit("%s\n%s" % [Trinkets.INFO[gives]["name"], (Trinkets.INFO[gives]["text"] as String).trim_prefix("[Placeholder] ")])
	queue_free()
