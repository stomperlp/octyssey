class_name Puffer
extends Attacker
## Pufferfish that floats just out of reach of a plain slash. Drifts up to you,
## swells, and bursts into a ball of spikes that hurts all around. Then it runs
## out of air and sinks down to you, limp: your opening.
##
## It weighs nothing, so everything pushes it around:
##   - a slash bats it away, also mid-attack; spiky, it hurts enemies it hits
##   - down-slash it for a bounce, spikes and all: a stepping stone over pits
##   - tentacles grab it easily, but slip off its spikes. Carry it and you sink
##     slower
##   - the shield bounces it off and lets the air out

const PUFFED := 2.1  # how much bigger it gets
const BAT_SPEED := 430.0
const BAT_TIME := 0.6

@export var drift_speed := 60.0  ## comes at you this fast while swelling
@export var sink_speed := 75.0  ## how fast it comes down once it's out of air
@export var bat_damage := 5  ## to enemies it's knocked into while spiky

var _size := 1.0
var _batted_t := 0.0
var _batted: Array[Object] = []
var _enemy_query := PhysicsShapeQueryParameters2D.new()

@onready var _tail: Polygon2D = $Visual/Tail
@onready var _fin: Polygon2D = $Visual/Fin


func _ready() -> void:
	super()
	_enemy_query.shape = hitbox.shape
	_enemy_query.collision_mask = Player.LAYER_ENEMIES
	_enemy_query.exclude = [get_rid()]


## Above you and a bit to the side.
func _hover_spot() -> Vector2:
	return _player.global_position + Vector2(-_player_side() * keep_distance, -68.0)


func _swim_velocity() -> Vector2:
	match phase:
		Phase.WINDUP:
			return (_player.global_position - global_position).limit_length(drift_speed)
		Phase.STRIKE:
			return Vector2.ZERO
		Phase.RECOVER:
			var above := is_instance_valid(_player) and _player.global_position.y > global_position.y + 2.0
			var tired := smoothstep(1.0, 0.75, _progress())
			return Vector2(0.0, sink_speed * tired) if above else Vector2.ZERO
	return super()


func _swim_response() -> float:
	return 2.6 if is_attacking() else 5.0


func is_wary() -> bool:
	return phase == Phase.STRIKE or super()  # too prickly to hold


func take_hit(damage: int, dir: Vector2) -> void:
	var puffing := is_attacking()
	super(damage, dir)
	if puffing and not _held:
		velocity = dir * BAT_SPEED * (1.0 if phase == Phase.STRIKE else 0.55)
		_batted_t = BAT_TIME
		_batted.clear()


## Whatever comes after it only counts for the next attack.
func _end_strike(rest: float) -> void:
	_batted_t = 0.0
	super(rest)


func hitboxes() -> Array[Hitbox]:
	var live := super()
	if phase == Phase.STRIKE and _batted_t > 0.0:
		live.append(Hitbox.of(hitbox, Hitbox.Kind.YOURS))
	return live


func _strike_hits() -> void:
	super()
	_batted_t -= get_physics_process_delta_time()
	if _batted_t <= 0.0:
		return
	_enemy_query.transform = hitbox.global_transform
	for hit in get_world_2d().direct_space_state.intersect_shape(_enemy_query, 6):
		var other: Object = hit["collider"]
		if other in _batted or not other.has_method("take_hit"):
			continue
		_batted.append(other)
		other.call("take_hit", bat_damage, velocity.normalized())
		velocity *= -0.4  # bounces off


func _pose(delta: float) -> void:
	var size := 1.0
	var shiver := 0.0
	var spin := 0.0
	match phase:
		Phase.WINDUP:
			# Gulps of air, faster and faster
			size = lerpf(1.0, 1.5, _progress()) + sin(_phase_t * lerpf(14.0, 34.0, _progress())) * 0.07
			shiver = sin(_phase_t * 75.0) * 1.5 * _progress()
		Phase.STRIKE:
			var pop := minf(_phase_t / 0.07, 1.0)
			size = PUFFED * (1.0 + 0.16 * sin(pop * PI)) if pop < 1.0 else PUFFED + sin(_phase_t * 22.0) * 0.04
			spin = velocity.x * 0.0016
		Phase.RECOVER:
			size = lerpf(0.8, 1.0, smoothstep(0.7, 1.0, _progress()))
			spin = sin(_phase_t * 9.0) * 0.25 * (1.0 - _progress())
	_size = size if phase == Phase.STRIKE else lerpf(_size, size, minf(1.0, 16.0 * delta))
	var flat := 0.82 if phase == Phase.RECOVER else 1.0
	visual.scale = Vector2(_size * _dir, _size * flat)
	visual.position = Vector2(shiver, 0.0)
	visual.rotation = lerpf(visual.rotation, spin, minf(1.0, 12.0 * delta))
	# Spikes lie flat until it bursts
	weapon.scale = Vector2.ONE * (1.0 if phase == Phase.STRIKE else 0.62 + 0.2 * clampf(_size - 1.0, 0.0, 1.0))
	var flap := sin(_bob_t * (7.0 if phase == Phase.READY else 14.0))
	_tail.scale.y = 1.0 + flap * 0.25
	_fin.rotation = flap * 0.45
