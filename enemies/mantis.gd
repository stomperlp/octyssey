class_name Mantis
extends Attacker
## Mantis shrimp: walks up to you and punches, faster than you can react. So watch the clubs:
## it winds up for a good while first. The punch is so hard that it cracks breakable walls
## as well, if you get it to miss you in the right place.

var _wall_query := PhysicsShapeQueryParameters2D.new()


func _on_strike() -> void:
	Puff.pop(get_parent(), hitbox.global_position, Color(0.8, 0.95, 1.0), 14, Vector2(18, 12))
	_wall_query.shape = hitbox.shape
	_wall_query.transform = hitbox.global_transform
	_wall_query.collision_mask = Player.LAYER_BREAKABLE
	for found in get_world_2d().direct_space_state.intersect_shape(_wall_query, 4):
		if found["collider"] is Breakable:
			(found["collider"] as Breakable).strike(Breakable.Kind.NORMAL)


func _pose(delta: float) -> void:
	visual.scale.x = _dir
	var arm := 0.0
	match phase:
		Phase.WINDUP:
			arm = -26.0 * smoothstep(0.0, 0.7, _progress()) + sin(_phase_t * 70.0) * _progress()
		Phase.STRIKE:
			arm = 34.0
		Phase.RECOVER:
			arm = lerpf(20.0, 0.0, _progress())
	weapon.position.x = lerpf(weapon.position.x, 12.0 + arm, 1.0 - exp(-(60.0 if phase == Phase.STRIKE else 16.0) * delta))
