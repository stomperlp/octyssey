class_name Torpedo
extends Attacker
## Torpedo ray, buried in the sand: only its eyes stick out. Get close and it charges up: a ring
## grows around it. Then everything inside the ring gets a shock. Afterwards it's worn out.

const RING := Color(0.75, 0.95, 1.0)

var _up := 0.0  # how far it has come out of the sand

@onready var _reach: float = (hitbox.shape as CircleShape2D).radius
@onready var _ring: Line2D = $Ring


func _walk_speed() -> float:
	return 0.0


func _pose(delta: float) -> void:
	visual.scale.x = _dir
	_up = lerpf(_up, 0.0 if phase == Phase.READY and not _held else 1.0, 1.0 - exp(-10.0 * delta))
	visual.position.y = lerpf(9.0, 0.0, _up)
	visual.self_modulate.a = lerpf(0.25, 1.0, _up)
	_bar_root.visible = _up > 0.4
	_ring.visible = is_attacking()
	if not _ring.visible:
		return
	var size := _reach * (smoothstep(0.0, 1.0, _progress()) if phase == Phase.WINDUP else 1.0)
	var points := PackedVector2Array()
	for i in 41:
		var jag := randf_range(-7.0, 7.0) if phase == Phase.STRIKE else 0.0
		points.append(Vector2.from_angle(TAU * i / 40.0) * (size + jag))
	_ring.points = points
	_ring.width = 7.0 if phase == Phase.STRIKE else 2.0
	_ring.default_color = Color(RING, 1.0 if phase == Phase.STRIKE else 0.55)
