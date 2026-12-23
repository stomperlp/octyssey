class_name FallingRock
extends Node2D
## A rock that comes loose from the ceiling. Dust trickles down and a shadow grows
## where it'll land, then it falls. Blocks in its way stop it, so they're shelter,
## and so is the shield held up. Then it lies there to be picked up (see Rock), unless
## it hit you or there are plenty already: then it shatters.

const RADIUS := 16.0
const ROCK_SCENE := preload("res://world/rock.tscn")

@export var warn_time := 0.85
@export var top_speed := 430.0  ## it sinks this fast in the end...
@export var fall_gravity := 1700.0  ## ...and this is how quickly it gets there (see Water)
@export var damage := 1
@export var throw_damage := 12  ## what it does to enemies when you throw it afterwards

var wait := 0.0  # before the warning starts
var most_rocks := 5  # more than this lying around and it shatters
var falling := false
var _t := 0.0
var _speed := 0.0
var _land_y := 0.0
var _shape := CircleShape2D.new()

@onready var _visual: Node2D = $Visual
@onready var _shadow: Node2D = $Shadow
@onready var _dust: CPUParticles2D = $Dust
@onready var _bubbles := Puff.trail(self)  # behind it, on the way down


func _ready() -> void:
	add_to_group("falling_rocks")
	add_to_group(Hitbox.GROUP)
	_shape.radius = RADIUS
	_visual.visible = false
	_shadow.visible = false
	_dust.emitting = false


## What hits right now, see Hitbox.
func hitboxes() -> Array[Hitbox]:
	return [Hitbox.new(_shape, Transform2D(0.0, global_position))] if falling else []


func _physics_process(delta: float) -> void:
	if wait > 0.0:
		wait -= delta
		return
	_t += delta
	if not falling:
		if not _shadow.visible:
			_find_landing()
			_visual.visible = true
			_shadow.visible = true
			_dust.emitting = true
		_visual.position.x = sin(_t * 70.0) * 1.5
		_visual.position.y = minf(_t / warn_time, 1.0) * 8.0 - 8.0
		_shadow.scale = Vector2.ONE * lerpf(0.3, 1.0, minf(_t / warn_time, 1.0))
		if _t >= warn_time:
			falling = true
			_dust.emitting = false
			_bubbles.emitting = true
		return
	_speed = Water.sink(_speed, top_speed, fall_gravity, delta)
	position.y += _speed * delta
	_visual.rotation = 0.35 * sin((_t - warn_time) * 6.0)  # rocks from side to side
	_shadow.global_position.y = _land_y
	var player := get_tree().get_first_node_in_group("player") as Player
	if hitboxes()[0].hits(player):
		player.take_damage(damage, global_position + Vector2(0.0, -20.0))
		_shatter()
		return
	if global_position.y + RADIUS >= _land_y:
		_land()


func _find_landing() -> void:
	var ray := PhysicsRayQueryParameters2D.create(global_position + Vector2(0.0, 18.0), global_position + Vector2(0.0, 2000.0),
		Player.LAYER_WORLD | Player.LAYER_SLICK)
	var ground := get_world_2d().direct_space_state.intersect_ray(ray)
	_land_y = (ground["position"] as Vector2).y if not ground.is_empty() else global_position.y + 2000.0
	_shadow.global_position.y = _land_y


func _land() -> void:
	Water.stir(self, 90.0, 110.0)
	Puff.bubbles(get_parent(), global_position, 8, Vector2(RADIUS, RADIUS))
	Puff.silt(get_parent(), global_position + Vector2(0.0, RADIUS), 12, Vector2(RADIUS, 2))
	var lying := get_tree().get_nodes_in_group("rocks").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	if lying.size() >= most_rocks:
		_shatter()
		return
	var rock := ROCK_SCENE.instantiate() as Rock
	rock.throw_damage = throw_damage
	rock.damage = damage
	rock.position = Vector2(position.x, position.y + _land_y - global_position.y - RADIUS)
	get_parent().add_child.call_deferred(rock)
	queue_free()


func _shatter() -> void:
	Puff.scatter($Bits)
	queue_free()
