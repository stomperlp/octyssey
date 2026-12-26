class_name SavePoint
extends Spot
## A hole in the wall where you can rest: the one with a pearl in it. There are two kinds:
##   big (golden)      anyone fits in
##   small (violet)    only once you can squeeze
## Press up in front of it: you slip in, which heals you, fills up your ink, draws what you've
## seen on the map and saves the game. You stay inside until you move. Dying or closing the game brings you back here.
## The pearl is bright at the one you used last, and dark while it's switched off or too
## small for you.
## Drop save_point.tscn into a level, with its origin on the floor below the hole.
## To give it a look, put a texture on the Art node: the plain hole disappears.

const RIM := Color(1.0, 0.8, 0.4)
const RIM_SMALL := Color(0.72, 0.5, 1.0)
const SMALL_SCALE := 0.65

@export var small := false  ## you need Squeeze for this one

var _time := 0.0
var _flare := 0.0
var _guest: Player  # who rested here last

@onready var _glow: Node2D = $Visual/Glow
@onready var _pearl: Node2D = $Visual/Glow/Pearl
@onready var _hole: Hole = $Hole


func _ready() -> void:
	super()
	if small:
		_make_small()
	$Visual/Dot.visible = ($Visual/Art as Sprite2D).texture == null
	_hole.get_node("Visual/Dot").set("visible", false)  # we have our own


func _process(delta: float) -> void:
	_time += delta
	_flare = move_toward(_flare, 0.0, delta * 1.2)
	var bright := 0.2 if not on else 0.7 if not fits() else (1.25 if is_yours() else 0.8) + (0.25 if _player != null else 0.0) + _flare * 1.5
	_glow.modulate = Color(bright, bright, bright)
	_pearl.visible = not _is_inside()
	_pearl.scale = Vector2.ONE * (1.0 + 0.06 * sin(_time * 2.0) + _flare * 0.6)


func _make_small() -> void:
	for part: Node2D in [$Visual, _hole]:
		part.scale = Vector2.ONE * SMALL_SCALE
		part.position.y = -22.0
	($Visual/Glow/Rim as Line2D).default_color = RIM_SMALL
	($Visual/Glow/Pearl/Shine as Polygon2D).color = Color(RIM_SMALL, 0.22)
	($Visual/Glow/Pearl/Ball as Polygon2D).color = RIM_SMALL.lightened(0.45)


func fits() -> bool:
	return not small or Game.has(Abilities.SQUEEZE)


## The one you'll come back to.
func is_yours() -> bool:
	return Game.rest_gate == name and owner != null and Game.rest_level == owner.scene_file_path


func _is_inside() -> bool:
	return is_instance_valid(_guest) and _guest.hole() == _hole


## You wake up in here.
func take_in(by: Player) -> void:
	_guest = by
	by.wait_in(_hole)


func _use(by: Player) -> void:
	if not fits():
		Game.said.emit("Too tight for you")
		return
	take_in(by)
	by.heal(by.max_health)
	by.add_ink(by.max_ink)
	_flare = 1.0
	Puff.pop(get_parent(), _glow.global_position, RIM_SMALL if small else RIM, 18, Vector2(12, 12))
	WorldMap.draw_all()
	match Game.save_at(self):
		OK:
			Game.said.emit("Saved")
		ERR_LOCKED:
			Game.said.emit("Rested (not saved: this moment is from another saved game)")
		ERR_UNAVAILABLE:
			Game.said.emit("Rested (not saved: this room was started on its own)")
		var err:
			Game.said.emit("Couldn't save! (%s)" % error_string(err))
