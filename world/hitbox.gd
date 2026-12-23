class_name Hitbox
extends RefCounted
## An area that hits something right now. Whatever hits is in the group GROUP and has
## hitboxes() -> Array[Hitbox]: all of them that are live in this moment. The overlay (F6,
## see HitboxDebug) draws exactly those.

enum Kind { HURTS_YOU, YOURS, TENTACLE }

const GROUP := &"hitboxes"

var kind := Kind.HURTS_YOU
var shape: Shape2D
var place := Transform2D.IDENTITY  ## in the level


func _init(what: Shape2D, where: Transform2D, which := Kind.HURTS_YOU) -> void:
	shape = what
	place = where
	kind = which


static func of(node: CollisionShape2D, which := Kind.HURTS_YOU) -> Hitbox:
	return Hitbox.new(node.shape, node.global_transform, which)


static func box(middle: Vector2, size: Vector2, turned := 0.0) -> Hitbox:
	var rect := RectangleShape2D.new()
	rect.size = size
	return Hitbox.new(rect, Transform2D(turned, middle))


## From one point to another, this thick on each side.
static func beam(from: Vector2, to: Vector2, radius: float) -> Hitbox:
	return box((from + to) * 0.5, Vector2(from.distance_to(to), radius * 2.0), (to - from).angle())


func touches(body: CollisionShape2D) -> bool:
	return not body.disabled and shape.collide(place, body.shape, body.global_transform)


## Does it get the octopus? Everything that hurts it asks this. (`player` can be null.)
func hits(player: Player) -> bool:
	return is_instance_valid(player) and not player.is_hidden() and touches(player.hurtbox)


## Is there rock between them, so that nothing gets through? (Head and feet count too.)
static func walled_off(from: Vector2, player: Player) -> bool:
	if not is_instance_valid(player):
		return true
	var ray := PhysicsRayQueryParameters2D.create(from, from, Player.SOLID)
	for part: float in [0.0, -0.4, 0.4]:
		ray.to = player.global_position + Vector2(0.0, player.body_size.y * part)
		if player.get_world_2d().direct_space_state.intersect_ray(ray).is_empty():
			return false
	return true
