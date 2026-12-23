class_name Item
extends StaticBody2D
## Something to take with you: Scrap, Pearls, a Trinket, a Keepsake, or an ability or a
## tool (Pickup). Not solid, and walking over it does nothing: a bare tentacle has to grab
## it, and reels it in. Once taken it's gone for good in that saved game. A boss can hold
## on to it until it's beaten (`kept`, give_up). The origin is in its middle.
##
## A new kind of item says what you get in _take. If it isn't remembered by its place in
## the world, but by what it is, it also has its own was_taken and _remember.

signal taken

const FLIGHT_TIME := 0.95
const FLIGHT_HEIGHT := 40.0  # above the higher end

@export var icon: Texture2D  ## shown in the arm's slot when grabbed; empty = drawn from its shapes

var hold_point := Vector2.ZERO  # where the arm wants it
var kept := false:  ## not there yet: something has to give it up first
	set(value):
		kept = value
		if is_node_ready():
			_refresh()
var reachable: bool:  ## can a tentacle grab it?
	get:
		return collision_layer == Player.LAYER_ITEMS

var _held := false
var _flying := false
var _held_t := 0.0
var _adrift := false  # dropped, on its way back
var _drift := Vector2.ZERO
var _home := Vector2.ZERO


func _ready() -> void:
	collision_mask = 0
	_home = position
	_refresh()
	if was_taken():
		_leave()


func _physics_process(delta: float) -> void:
	if _held:
		_held_t += delta
		global_position += Water.reel(hold_point - global_position, _held_t, delta)
	elif _adrift:
		_drift = Water.home_in(_drift, _home - position, delta)
		position += _drift * delta
		if _drift.length() < 1.0 and position.distance_to(_home) < 1.0:
			position = _home
			_adrift = false


## Do you have it already? Then it isn't here any more.
func was_taken() -> bool:
	return Once.done("took", self)


func _remember() -> void:
	Once.remember("took", self)


## What it's worth to whoever pulled it in.
func _take(_by: Player) -> void:
	pass


func take(by: Player) -> void:
	release_hold()
	_remember()
	_take(by)
	taken.emit()
	_leave()


func _leave() -> void:
	collision_layer = 0
	queue_free()


func _refresh() -> void:
	visible = not kept and not was_taken()
	collision_layer = Player.LAYER_ITEMS if visible and not _flying else 0


## Comes flying out of `from` and lands where it was placed. It can't be grabbed on the way.
func give_up(from: Vector2) -> void:
	kept = false
	_flying = true
	_home = position
	_refresh()
	global_position = from
	var start := position
	# Thrown out, slowed down by the water, then it sinks
	create_tween().tween_property(self, "position:x", _home.x, FLIGHT_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	var sinking := create_tween().set_trans(Tween.TRANS_SINE)
	sinking.tween_property(self, "position:y", minf(start.y, _home.y) - FLIGHT_HEIGHT, FLIGHT_TIME * 0.33).set_ease(Tween.EASE_OUT)
	sinking.tween_property(self, "position:y", _home.y, FLIGHT_TIME * 0.67).set_ease(Tween.EASE_IN_OUT)
	sinking.tween_callback(_land)


func _land() -> void:
	_flying = false
	_refresh()


## The note at the bottom: what it is, and a few words about it. (Those are left out in a
## room where nothing's explained, see Level.wordless.)
func _announce(info: Dictionary) -> void:
	var level := owner as Level
	Game.said.emit(info["name"] if level != null and level.wordless else "%s\n%s" % [info["name"], info["text"]])


# ---------------------------------------------------------------- tentacle API

func grab() -> void:
	_held = true
	_held_t = 0.0
	_adrift = false
	hold_point = global_position


## Dropped on the way: it drifts back to where it was.
func release_hold() -> void:
	_held = false
	_adrift = true
	_drift = Vector2.ZERO


func is_held() -> bool:
	return _held


func half_size() -> Vector2:
	return ($CollisionShape2D as CollisionShape2D).shape.get_rect().size * 0.5


## Comes straight to you instead of being carried around, like food does.
func can_be_eaten() -> bool:
	return true
