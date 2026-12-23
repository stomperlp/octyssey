class_name Rock
extends Pebble
## A big rock that came down from the ceiling (see FallingRock) and now lies around.
## Carry and throw it, or slash it, like a pebble. It hits much harder, but breaks:
## one throw and it's gone. It's the only thing that breaks
## strong walls (see Breakable). The eel sends them flying as it swims through (kick), and
## then they hurt you.

const SIZE := 15.0  # matches the circle in rock.tscn
const HURT_SPEED := 150.0  # kicked ones hurt while they're at least this fast
const BREAK_SPEED := 90.0  # a thrown one breaks when it runs into something this hard

@export var damage := 1  ## to the player, when it has been kicked

var _kicked := false
var _kick_t := 0.0
var _broken := false
var _player_query := PhysicsShapeQueryParameters2D.new()


func _ready() -> void:
	super()
	add_to_group("rocks")
	mass = 2.0
	_set_thrown(false)
	_player_query.shape = ($CollisionShape2D as CollisionShape2D).shape
	_player_query.collision_mask = Player.LAYER_PLAYER


func hitboxes() -> Array[Hitbox]:
	if _kicked and linear_velocity.length() >= HURT_SPEED:
		return [Hitbox.of($CollisionShape2D as CollisionShape2D)]
	return super()


func throw_speed_mult() -> float:
	return 1.1


func half_size() -> Vector2:
	return Vector2(SIZE, SIZE)


func drawn_rect(_side := 0) -> Rect2:
	return Rect2(-SIZE, -SIZE, SIZE * 2.0, SIZE * 2.0)


func grab() -> void:
	_kicked = false
	super()


## Something big ran into it.
func kick(velocity: Vector2) -> void:
	if _held or _thrown or _broken or _kick_t > 0.0:
		return
	_kick_t = 0.25
	_kicked = true
	linear_velocity = velocity
	angular_velocity = 9.0 * signf(velocity.x)


func _set_thrown(on: bool) -> void:
	super(on)
	# Flies flat, and scraping along the floor doesn't stop it. Too heavy for the water to
	# slow it much
	gravity_scale = 0.3 if on else 0.55
	linear_damp = 0.6 if on else 1.7
	physics_material_override.friction = 0.0 if on else 0.8


func _physics_process(delta: float) -> void:
	_kick_t -= delta
	var was_thrown := _thrown
	super(delta)
	if was_thrown and not _thrown and not _held:
		shatter()  # ran out of speed without hitting anything
	elif _kicked:
		if linear_velocity.length() < HURT_SPEED:
			_kicked = _kick_t > 0.0
			return
		_player_query.transform = global_transform
		for hit in get_world_2d().direct_space_state.intersect_shape(_player_query, 1):
			if hit["collider"] is Player:
				(hit["collider"] as Player).take_damage(damage, global_position)
				shatter()


func _integrate_forces(body: PhysicsDirectBodyState2D) -> void:
	if _thrown:
		for i in body.get_contact_count():
			if _flight_velocity.dot(body.get_contact_local_normal(i)) < -BREAK_SPEED:
				shatter.call_deferred()


func _on_body_entered(body: Node) -> void:
	if _thrown and not _broken and body is Breakable:
		(body as Breakable).strike(Breakable.Kind.STRONG)
		shatter.call_deferred()
	elif _thrown and not _broken and body.has_method("take_hit"):
		body.call("take_hit", throw_damage, _flight_velocity.normalized())
		shatter.call_deferred()


func shatter() -> void:
	if _broken:
		return
	_broken = true
	Puff.scatter($Bits)
	queue_free()
