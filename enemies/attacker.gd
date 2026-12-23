class_name Attacker
extends Crawler
## Base for enemies with a real attack. Every attack goes through the same steps,
## so the player can learn to read them:
##   READY    walks up to you and keeps its distance
##   WINDUP   the tell: stops, picks a direction and sticks to it. The weapon
##            glints for the last `tell_time` seconds before the strike.
##   STRIKE   the only part where the attack itself hurts
##   RECOVER  worn out: this is your opening
##
## Rules shared by all of them:
##   - slashing it mid-windup hurts it but doesn't stop the attack; getting
##     enough tentacles on it to pick it up does. Fewer only slow the attack down
##   - the player's shield stops the strike and leaves it dazed for `blocked_stun`
##   - only the strike hurts, never its body, so you can slip past it or stay
##     close to punish it without a surprise hit (contact_damage is unused)
##   - only one attacker nearby strikes at a time
##
## The AttackHitbox node is the exact area that hurts (drawn facing right,
## mirrored when it faces left). The hitbox overlay shows it while it's live.
## Floating ones swim to a spot near you instead of walking (see _hover_spot), and
## override _swim_velocity instead of the _speed functions (see Lancer and Puffer).
## To make a new one: extend this and override the _windup/_strike/_recover_speed
## and _pose functions (see Snapper).

enum Phase { READY, WINDUP, STRIKE, RECOVER }

const GLINT_COLOR := Color(1.0, 0.95, 0.6)

@export_group("Attack")
@export var attack_damage := 1
@export var attack_range := Vector2(95, 50)  ## starts an attack when you're this close (sideways, up/down)
@export var windup_time := 0.5
@export var tell_time := 0.15  ## the weapon glints this long before the strike
@export var strike_time := 0.12
@export var recover_time := 0.6
@export var blocked_stun := 0.9  ## recovery after hitting the player's shield
@export var attack_cooldown := 0.5  ## rest between recovering and the next windup
@export var cooldown_jitter := 0.3  ## up to this much extra rest, so the rhythm isn't robotic

@export_group("Chase")
@export var aggro_range := Vector2(360, 120)  ## how far it notices you (sideways, up/down)
@export var chase_speed := 85.0
@export var keep_distance := 70.0  ## backs off if you're closer than this while it's resting
@export var out_of_reach_distance := 150.0  ## ...or this, while you're perched too high or low to attack

var phase := Phase.READY
var attacks_started := 0  # for tests and tuning
var _phase_t := 0.0
var _phase_len := 0.0
var _cooldown_t := 0.0
var _player: Player
var _strike_query := PhysicsShapeQueryParameters2D.new()
var _sight_query := PhysicsRayQueryParameters2D.new()
var _glint: Polygon2D
var _hitbox_x := 0.0

@onready var weapon: Node2D = $Visual/Weapon
@onready var weapon_tip: Node2D = $Visual/Weapon/Tip
@onready var hitbox: CollisionShape2D = $AttackHitbox/CollisionShape2D


func _ready() -> void:
	super()
	add_to_group("attackers")
	_hitbox_x = hitbox.position.x
	hitbox.disabled = true
	_strike_query.shape = hitbox.shape
	_strike_query.collision_mask = Player.LAYER_PLAYER
	_sight_query.collision_mask = Player.LAYER_WORLD | Player.LAYER_SLICK
	# Four-pointed star that pops at the weapon's tip right before the strike
	_glint = Polygon2D.new()
	_glint.color = GLINT_COLOR
	_glint.polygon = PackedVector2Array([Vector2(0, -15), Vector2(2.5, -2.5), Vector2(15, 0), Vector2(2.5, 2.5),
		Vector2(0, 15), Vector2(-2.5, 2.5), Vector2(-15, 0), Vector2(-2.5, -2.5)])
	_glint.visible = false
	add_child(_glint)


# ---------------------------------------------------------------- attack steps

func _think(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
	if is_attacking() and (_held or _thrown or _stagger_t > 0.0 or _knock_t > 0.0):
		interrupt()
	delta *= grip_mult()  # tentacles on us slow everything down
	_phase_t += delta
	match phase:
		Phase.READY:
			_cooldown_t -= delta
			if _cooldown_t <= 0.0 and _can_start_attack():
				_dir = _player_side()
				attacks_started += 1
				_enter(Phase.WINDUP, windup_time)
		Phase.WINDUP:
			if _phase_t >= _phase_len:
				_enter(Phase.STRIKE, strike_time)
				_on_strike()
		Phase.STRIKE:
			_strike_hits()
			if _phase_t >= _phase_len:
				_end_strike(recover_time)
		Phase.RECOVER:
			if _phase_t >= _phase_len:
				_enter(Phase.READY, 0.0)
				_cooldown_t = attack_cooldown + randf() * cooldown_jitter


func is_attacking() -> bool:
	return phase == Phase.WINDUP or phase == Phase.STRIKE


## Knocked out of an attack (grabbed, bounced): it has to start over.
func interrupt() -> void:
	_end_strike(recover_time * 0.5)


func _enter(new_phase: Phase, length: float) -> void:
	phase = new_phase
	_phase_t = 0.0
	_phase_len = length
	hitbox.position.x = _hitbox_x * _dir
	hitbox.disabled = phase != Phase.STRIKE


func _end_strike(rest: float) -> void:
	_enter(Phase.RECOVER, rest)


## How far through the current step we are, 0 to 1.
func _progress() -> float:
	return clampf(_phase_t / _phase_len, 0.0, 1.0) if _phase_len > 0.0 else 1.0


## Asks the physics engine directly, so the strike hurts from its very first frame.
func _strike_hits() -> void:
	_strike_query.transform = hitbox.global_transform
	for hit in get_world_2d().direct_space_state.intersect_shape(_strike_query, 2):
		if hit["collider"] is Player:
			(hit["collider"] as Player).take_damage(attack_damage, global_position, self)


func _can_start_attack() -> bool:
	if _held or _thrown or _stagger_t > 0.0 or _knock_t > 0.0 or not (floats or is_on_floor()):
		return false
	return _player_within(attack_range) and not _other_attacking()


func _other_attacking() -> bool:
	for other: Attacker in get_tree().get_nodes_in_group("attackers"):
		if other != self and other.is_attacking() and other.global_position.distance_to(global_position) < 500.0:
			return true
	return false


# ---------------------------------------------------------------- senses

func _player_side() -> int:
	return 1 if _player.global_position.x >= global_position.x else -1


## In range and not behind a wall.
func _player_within(reach: Vector2) -> bool:
	if not is_instance_valid(_player) or _player.is_hidden():
		return false
	var to := _player.global_position - global_position
	if absf(to.x) > reach.x or absf(to.y) > reach.y:
		return false
	_sight_query.from = global_position
	_sight_query.to = _player.global_position
	return get_world_2d().direct_space_state.intersect_ray(_sight_query).is_empty()


func _blocked_toward(dir: int) -> bool:
	var facing := _dir
	_dir = dir
	var blocked := _blocked_ahead()
	_dir = facing
	return blocked


# ---------------------------------------------------------------- moving

## Speed along the way it's facing; negative backs away.
func _walk_speed() -> float:
	match phase:
		Phase.WINDUP:
			return _windup_speed()
		Phase.STRIKE:
			return _strike_speed()
		Phase.RECOVER:
			return _recover_speed()
	if not is_on_floor() or not _player_within(aggro_range):
		return super()  # patrol
	_dir = _player_side()
	var gap := absf(_player.global_position.x - global_position.x)
	var nearest := keep_distance
	var furthest := attack_range.x * 0.85
	if absf(_player.global_position.y - global_position.y) > attack_range.y:
		# Can't get at you up there: give ground so you have room to come down
		nearest = out_of_reach_distance
		furthest = maxf(furthest, nearest + 30.0)
	if gap < nearest:
		return 0.0 if _blocked_toward(-_dir) else -chase_speed * 0.6
	if gap > furthest:
		return 0.0 if _blocked_ahead() else chase_speed
	return 0.0


## Floating: swims to its spot near the player, or hangs around where it was left.
func _swim_velocity() -> Vector2:
	if not _player_within(aggro_range):
		return super()
	_dir = _player_side()
	_home = global_position  # lost you? Then this is where it stays
	var to := _hover_spot() - global_position
	return (to * 2.5).limit_length(chase_speed) + Vector2(0.0, _bob())


## Floating: where it waits for its next attack.
func _hover_spot() -> Vector2:
	return _player.global_position + Vector2(-_player_side() * keep_distance, -50.0)


func _windup_speed() -> float:
	return 0.0


func _strike_speed() -> float:
	return 0.0


func _recover_speed() -> float:
	return 0.0


## The strike has just begun.
func _on_strike() -> void:
	pass


# ---------------------------------------------------------------- being hit

## Mid-attack it takes the damage but stands its ground.
func take_hit(damage: int, dir: Vector2) -> void:
	var braced := is_attacking()
	var keep_velocity := velocity
	var keep_knock := _knock_t
	super(damage, dir)
	if braced:
		velocity = keep_velocity
		_knock_t = keep_knock


func blocked(shield_pos: Vector2) -> void:
	super(shield_pos)
	_dir = -_dir  # still facing the player, just shoved back
	_end_strike(blocked_stun)


func hitboxes() -> Array[Hitbox]:
	var live := super()
	if not hitbox.disabled:
		live.append(Hitbox.of(hitbox))
	return live


func _contact_hurts() -> bool:
	return false


# ---------------------------------------------------------------- looks

func _animate(delta: float) -> void:
	_pose(delta)
	var until_strike := _phase_len - _phase_t
	var telling := phase == Phase.WINDUP and until_strike <= tell_time
	weapon.modulate = Color.WHITE
	if telling:
		weapon.modulate = Color(2.6, 2.3, 1.4)
	elif phase == Phase.WINDUP:
		weapon.modulate = Color.WHITE.lerp(Color(1.6, 0.9, 0.7), _progress())  # heats up
	_glint.visible = telling
	if telling:
		var t := 1.0 - until_strike / tell_time
		_glint.global_position = weapon_tip.global_position
		_glint.rotation = t * 1.2
		_glint.scale = Vector2.ONE * sin(minf(t * 1.3, 1.0) * PI * 0.75) * 1.2


## Override: place the body and weapon for the current phase. Draw everything
## facing right and set visual.scale.x to _dir to mirror it.
func _pose(_delta: float) -> void:
	visual.scale.x = _dir
