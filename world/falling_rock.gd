class_name FallingRock
extends Node2D
## A rock that comes loose from the ceiling. Dust trickles down and a shadow grows
## where it'll land, then it falls. Blocks in its way stop it, so they're shelter,
## and so is the shield held up. Then it lies there to be picked up (see Rock), unless
## it hit you or there are plenty already: then it shatters.

const RADIUS := 16.0
const ROCK_SCENE := preload("res://world/rock.tscn")

@export var warn_time := 0.85
@export var fall_gravity := 1000.0
@export var top_speed := 520.0
@export var damage := 1
@export var throw_damage := 12  ## what it does to enemies when you throw it afterwards

var wait := 0.0  # before the warning starts
var most_rocks := 5  # more than this lying around and it shatters
var falling := false
var _t := 0.0
var _speed := 0.0
var _land_y := 0.0
var _query := PhysicsShapeQueryParameters2D.new()

@onready var _visual: Node2D = $Visual
@onready var _shadow: Node2D = $Shadow
@onready var _dust: CPUParticles2D = $Dust


func _ready() -> void:
	add_to_group("falling_rocks")
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	_query.shape = circle
	_query.collision_mask = Player.LAYER_PLAYER
	_visual.visible = false
	_shadow.visible = false
	_dust.emitting = false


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
		return
	_speed = minf(_speed + fall_gravity * delta, top_speed)
	position.y += _speed * delta
	_visual.rotation += 3.0 * delta
	_shadow.global_position.y = _land_y
	_query.transform = Transform2D(0.0, global_position)
	for hit in get_world_2d().direct_space_state.intersect_shape(_query, 1):
		if hit["collider"] is Player:
			(hit["collider"] as Player).take_damage(damage, global_position + Vector2(0.0, -20.0))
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
	scatter($Bits)
	queue_free()


## Sends a burst of bits flying that outlives whatever they came from.
static func scatter(bits: CPUParticles2D) -> void:
	var room := bits.get_parent().get_parent()
	bits.reparent(room)
	bits.emitting = true
	bits.get_tree().create_timer(1.0).timeout.connect(bits.queue_free)
