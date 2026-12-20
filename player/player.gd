class_name Player
extends CharacterBody2D
## The octopus. All tuning values are exported: select the Player in the
## editor (player.tscn) and tweak them in the Inspector.
## Placeholder art lives under the Visual node; replace its children with
## your own sprites later.

signal health_changed(current: int, maximum: int)
signal ink_changed(current: float, maximum: float)
signal ink_denied  ## tried to dash without enough ink
signal limbs_changed(used: int, maximum: int)

enum State { NORMAL, CLING, CEILING, DASH, GRAPPLE, HANG, LATCH, HEALING, HURT, FROZEN }
enum Tentacle { IDLE, EXTEND, ATTACHED, HOLD, RETRACT }

# Physics layers (bit values)
const LAYER_WORLD := 1  # solid ground: stand, climb and grapple on every side
const LAYER_PLAYER := 2
const LAYER_ENEMIES := 4
const LAYER_HAZARDS := 8
const LAYER_HOOKS := 16  # tentacle-only anchors: not solid, can't be stood on
const LAYER_ONEWAY := 32  # planks: stand on from above only, tentacle passes through
const LAYER_SNACKS := 64  # background critters: tentacle-only, eaten for ink
const LAYER_SLICK := 128  # slick surfaces: solid, but you only grip them with the tentacle planted
const LAYER_PROPS := 256  # pebbles and other things you can carry and throw

const ATTACK_REACH := Vector2(42, 44)  # how far the slash sits from the body
const SLASH_FADE_TIME := 0.12
## One input action per tentacle arm; each arm works on its own.
const TENTACLE_ACTIONS: Array[StringName] = [&"tentacle_1", &"tentacle_2"]
const EAT_BITE_TIME := 0.22  # a chomp (squash + flash) this often while eating


## One tentacle arm. Each has its own key, cooldown and target, so the octopus
## can hold two things at once, grapple with one arm while carrying with the
## other, and so on. Both arms can grapple at once: hook onto two points and you
## hang between them (Terraria-style). Latching and slick grip move the whole
## body, so only one arm owns those at a time (see _latch_arm and _grip_arm).
class Arm:
	var index := 0
	var action: StringName
	var state := 0  # Player.Tentacle
	var dir := Vector2.RIGHT
	var length := 0.0
	var anchor := Vector2.ZERO
	var normal := Vector2.ZERO
	var held: Node2D = null
	var hold_t := 0.0
	var grab_order := 0  # throw key throws whatever was grabbed first
	var cd := 0.0
	var buffer_t := 0.0
	var eat_t := 0.0  # how long the thing at our mouth has been chewed on
	var grappling := false  # attached to a hook/surface and hauling (or holding) the body
	var on_hook := false  # grappled to a hook ring rather than a surface
	var slick := false  # grappled to a slick surface
	var line: Line2D
	var wave_t := 0.0

@export_group("Run")
@export var run_speed := 300.0
## Water resistance: speed eases toward the target instead of snapping.
## Higher = snappier. (Roughly: 3 / response = seconds to reach full speed.)
@export var ground_response := 9.0
@export var ground_stop_response := 10.0
@export var air_response := 4.0
@export var air_stop_response := 2.5  ## low = glide further when you let go mid-air
@export var overspeed_decel_ground := 500.0  ## how fast extra speed (e.g. a tentacle slap) fades while you keep running
@export var overspeed_decel_air := 250.0

@export_group("Jump (water)")
@export var jump_height := 150.0  ## pixels at full hold
@export var jump_time_to_apex := 0.5  ## seconds; higher = floatier
@export var fall_gravity_mult := 1.3  ## full sinking gravity, reached after fall_ramp_time
@export var fall_start_mult := 0.25  ## gravity right as a fall begins: you start sinking slowly...
@export var fall_ramp_time := 0.5  ## ...and it builds up to full over this many seconds
@export var water_drag := 2.5  ## eases you into top sinking speed instead of a hard stop
@export var apex_gravity_mult := 0.6  ## floatier at the top while holding jump
@export var apex_threshold := 70.0
@export var rise_drag := 1.5  ## water slows you as you rise (jump strength is raised to compensate)
@export var jump_cut_mult := 0.35  ## upward speed kept when jump is released early
@export var max_fall_speed := 480.0  ## hard cap on sinking speed
@export var coyote_time := 0.1  ## can still jump this long after leaving a ledge
@export var jump_buffer_time := 0.12  ## jump pressed slightly before landing still counts

@export_group("Wall & ceiling cling")
@export var climb_up_speed := 200.0
@export var climb_down_speed := 300.0
@export var ceiling_speed := 180.0
@export var cling_max_rise_speed := 120.0  ## only grab walls near the top of a jump or when falling
@export var wall_jump_push := 340.0
@export var wall_jump_lock := 0.16  ## reduced air control right after a wall jump
@export var ledge_pop_velocity := 230.0
@export var wrap_grace := 0.3  ## after wrapping round a corner, held input won't make you let go
@export var ledge_regrab_block := 0.4  ## after walking off a ledge, grabbing its side needs down held

@export_group("Dash")
@export var dash_windup := 0.08  ## brief gather before the burst
@export var dash_speed := 700.0
@export var dash_time := 0.17  ## a tapped dash; holding the button extends it
@export var dash_cooldown := 0.4
@export var dash_end_carry := 0.3  ## share of dash speed kept vertically after an up/down dash
@export var dash_steer_accel := 2600.0  ## how hard a held dash bends toward the pressed direction
@export var dash_turn_brake := 1400.0  ## speed lost per second while pressing against the dash
@export var dash_speed_recover := 4.0  ## how quickly speed lost in a sharp turn comes back

@export_group("Limbs & attack")
## How many limb actions (slash, each tentacle, and more later) can be in use
## at once. An octopus has 8 arms; 2 while testing. 1 = strictly one at a time.
@export_range(1, 8) var max_limbs := 2
@export var attack_cooldown := 0.35  ## a slash keeps its limb busy this long
@export var tentacle_cooldown := 0.35  ## a tentacle that misses keeps its limb busy this long
## Press slash/tentacle up to this early and it fires the moment it's allowed.
@export var action_buffer_time := 0.1
@export var attack_active_time := 0.1
@export var attack_damage := 4
@export var ink_per_hit := 8.0  ## ink gained each time a slash hits an enemy
## Small enemies can be eaten at or below this many times the nail damage.
@export_range(1.0, 1.5, 0.05) var eat_threshold_mult := 1.25
@export var pogo_height := 110.0
@export var recoil_speed := 280.0
@export var pebble_hit_speed := 800.0  ## a slash sends a pebble flying this fast (it hurts what it hits)

@export_group("Tentacle")
@export var tentacle_range := 110.0  ## the slash reaches about 74 px
@export var tentacle_speed := 1800.0  ## how fast it shoots out
@export var tentacle_radius := 6.0  ## hit radius at the octopus (and for surfaces/hooks all the way)
@export var tentacle_cone_radius := 20.0  ## for creatures/snacks the hit area widens to this at full range
@export var tentacle_recovery := 0.05  ## tentacle limb frees up this soon after a yank lands or you let go
@export var grapple_speed := 850.0
@export var grapple_max_time := 0.3
@export var hang_offset := 20.0  ## how far below a hook you dangle
@export var slick_traction := 0.3  ## on top of slick surfaces you speed up/stop this much slower
@export var enemy_pull_gap := 40.0  ## pulled enemies stop this far from you
@export var latch_stagger_time := 1.2  ## LARGE enemies are dazed this long when you latch on
@export var latch_iframes := 0.8  ## HUGE enemies: invulnerable this long as you latch on
@export var latch_max_time := 3.0  ## you push off automatically after this long
@export var push_off_velocity := Vector2(170, 300)  ## letting go of a large/huge enemy kicks you off it

@export_group("Float")
@export var float_fall_speed := 55.0  ## hold jump while falling to sink this slowly (no time limit)
@export var tentacle_boost_speed := 560.0  ## slap the ground at a down-angle to fling yourself forward
@export var hold_distance := 46.0  ## held enemies dangle this far in front (inside slash range)
@export var hold_break_time := 1.2  ## enemies too healthy to eat wriggle free after this long (if they don't set their own struggle_time)
@export var eat_reach := 16.0
@export var eat_time := 0.9  ## seconds an enemy takes to eat once it's at your mouth (snacks are one gulp)
@export var throw_speed := 720.0  ## how hard the throw key flings what you're carrying

@export_group("Heal")
@export var heal_ink_cost := 33.0  ## ink per mask healed
@export var heal_time := 0.75  ## seconds of holding the heal button per mask

@export_group("Ink")
@export var max_ink := 100.0
@export var dash_ink_cost := 15.0  ## spent the moment you dash
@export var dash_max_ink := 50.0  ## holding dash keeps draining ink up to this much per dash
@export var dash_hold_drain_start := 30.0  ## ink/s when you start holding...
@export var dash_hold_drain_accel := 120.0  ## ...and how much faster it drains each second held

@export_group("Health")
@export var max_health := 5
@export var invuln_time := 1.0
@export var hurt_knockback := Vector2(250, -230)
@export var hurt_stun_time := 0.22

var state := State.NORMAL
var facing := 1
var health := 0
var ink := 0.0

var _gravity := 0.0
var _jump_velocity := 0.0
var _coyote_t := 0.0
var _jump_buffer_t := 0.0
var _can_cut_jump := false
var _wall_lock_t := 0.0
var _wall_dir := 0
var _detach_block_t := 0.0
var _control_lock_t := 0.0  # horizontal input ignored (recoil, ledge pop)
var _drop_t := 0.0  # dropping through a plank
var _can_air_dash := true
var _dash_windup_left := 0.0
var _dash_from := State.NORMAL
var _dash_t := 0.0
var _dash_cd := 0.0
var _dash_dir := Vector2.RIGHT
var _dash_vel := Vector2.ZERO
var _dash_spent := 0.0
var _dash_hold_t := 0.0
var _left_ledge_t := 0.0
var _left_ledge_dir := 0
var _fall_t := 0.0
var _heal_t := 0.0
var _heal_return := State.NORMAL  # surface we were on when we started healing
var _slick_grip := false  # tentacle planted: slick surfaces count as grippy
var _grip_lost_t := 0.0
var _surf_boost := Vector2.ZERO  # extra speed along the wall/ceiling you're clinging to (from a slap)
var _latch_target: Node2D = null  # large/huge enemy we're latched onto
var _latch_arrived := false
var _latch_t := 0.0
var _arms: Array[Arm] = []
var _latch_arm: Arm = null  # the arm latched onto a large/huge enemy
var _grip_arm: Arm = null  # the arm planted on a slick surface
var _grab_counter := 0
var _floating := false
var _float_blocked := false  # a slash or a hit cancels the glide until jump is pressed again
var _last_air_speed := 0.0
var _dust_ramp: Gradient
var _pogo_velocity := 0.0

# Physics queries are built once and reused (no per-frame allocations)
var _attack_shape := RectangleShape2D.new()
var _attack_query := PhysicsShapeQueryParameters2D.new()
var _tent_shape := CircleShape2D.new()
var _tent_query := PhysicsShapeQueryParameters2D.new()
var _hazard_shape := RectangleShape2D.new()
var _hazard_query := PhysicsShapeQueryParameters2D.new()
var _body_shape := RectangleShape2D.new()
var _body_query := PhysicsShapeQueryParameters2D.new()
var _ray_query := PhysicsRayQueryParameters2D.new()
var _snack_query := PhysicsShapeQueryParameters2D.new()
var _cone_shape := ConvexPolygonShape2D.new()
var _cone_query := PhysicsShapeQueryParameters2D.new()
var _attack_cd := 0.0
var _limbs_shown := -1
var _attack_buffer_t := 0.0
var _attack_t := 0.0
var _attack_dir := Vector2.RIGHT
var _attack_hit_ids: Array[int] = []
var _attack_connected := false
var _slash_t := 0.0
var _grapple_hook := false  # arriving at the grapple target means hanging there (hook, or two arms)
var _grapple_target := Vector2.ZERO
var _grapple_t := 0.0
var _invuln_t := 0.0
var _stun_t := 0.0
var _frozen_t := 0.0
var _safe_pos := Vector2.ZERO
var _safe_check_t := 0.0
var _was_on_floor := false
var _shake := 0.0
var _ink_texture: Texture2D
var _ink_ramp: Gradient
var _ink_trail: CPUParticles2D

@onready var visual: Node2D = $Visual
@onready var eye: Node2D = $Visual/Eye
@onready var slash: Polygon2D = $Slash
@onready var tentacle_line: Line2D = $Tentacle
@onready var camera: Camera2D = $Camera2D
@onready var body_size: Vector2 = (($CollisionShape2D as CollisionShape2D).shape as RectangleShape2D).size


func _ready() -> void:
	collision_layer = LAYER_PLAYER
	add_to_group("player")
	collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_SLICK
	_gravity = 2.0 * jump_height / (jump_time_to_apex * jump_time_to_apex)
	_jump_velocity = _launch_speed_for_height(jump_height)
	_pogo_velocity = _launch_speed_for_height(pogo_height)
	_setup_queries()
	health = max_health
	ink = max_ink
	Game.eat_threshold = attack_damage * eat_threshold_mult
	_safe_pos = global_position
	slash.visible = false
	_setup_ink()
	_setup_arms()


func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	if Input.is_action_just_pressed("jump"):
		_jump_buffer_t = jump_buffer_time
		_float_blocked = false
	# Input queue: remember a slash/tentacle press for a few frames
	if Input.is_action_just_pressed("attack"):
		_attack_buffer_t = action_buffer_time
	for arm in _arms:
		if Input.is_action_just_pressed(arm.action):
			arm.buffer_t = action_buffer_time

	_floating = false
	match state:
		State.NORMAL:
			_state_normal(delta)
		State.CLING:
			_state_cling()
		State.CEILING:
			_state_ceiling()
		State.DASH:
			_state_dash(delta)
		State.GRAPPLE:
			_state_grapple(delta)
		State.HANG:
			_state_hang(delta)
		State.LATCH:
			_state_latch(delta)
		State.HEALING:
			_state_healing(delta)
		State.HURT:
			_state_hurt(delta)
		State.FROZEN:
			_state_frozen(delta)

	var pre_move_velocity := velocity
	move_and_slide()
	_corner_forgiveness(pre_move_velocity)
	_apply_leash()
	_after_move(delta)
	_update_attack(delta)
	_update_tentacles(delta)
	_update_visuals(delta)
	var limbs := limbs_in_use()
	if limbs != _limbs_shown:
		_limbs_shown = limbs
		limbs_changed.emit(limbs, max_limbs)


# ---------------------------------------------------------------- states

func _state_normal(delta: float) -> void:
	var on_floor := is_on_floor()
	var ix := _input_x()
	var iy := _input_y()
	var can_cling := Game.has_ability("wall_cling")
	var slick_floor := on_floor and not _slick_grip and _on_slick_floor()
	if on_floor:
		_coyote_t = coyote_time
		_can_air_dash = true

	# Horizontal movement, with water resistance (slippery on slick tops)
	if _control_lock_t <= 0.0:
		var target := ix * run_speed * _holder_speed_mult()
		if ix != 0 and absf(velocity.x) > run_speed and (velocity.x > 0.0) == (ix > 0):
			# Faster than running (slap, dash carry): let the extra speed fade gently
			var decel := overspeed_decel_ground if on_floor else overspeed_decel_air
			if slick_floor:
				decel *= slick_traction
			velocity.x = move_toward(velocity.x, target, decel * delta)
		else:
			var response: float
			if on_floor:
				response = ground_response if ix != 0 else ground_stop_response
			else:
				response = air_response if ix != 0 else air_stop_response
			if _wall_lock_t > 0.0:
				response *= 0.2
			if slick_floor:
				response *= slick_traction
			velocity.x = lerpf(velocity.x, target, 1.0 - exp(-response * delta))
	if ix != 0 and _attack_t <= 0.0:
		facing = ix

	if on_floor and _jump_buffer_t <= 0.0 and can_cling:
		# Hold down at the edge of a ledge to climb over and hang off its side
		if _down_held() and _try_ledge_hang():
			return
		# Walk straight onto a wall
		if ix != 0 and is_on_wall() and _touching_wall(ix):
			_enter_cling(ix)
			return

	# Down + jump on a plank: drop through it
	if on_floor and iy > 0 and _jump_buffer_t > 0.0 and _standing_on_oneway():
		_jump_buffer_t = 0.0
		collision_mask = LAYER_WORLD | LAYER_SLICK
		_drop_t = 0.25
		velocity.y = 60.0

	# Jumping
	if _jump_buffer_t > 0.0 and _coyote_t > 0.0:
		_do_jump()
	if _can_cut_jump and not Input.is_action_pressed("jump") and velocity.y < 0.0:
		velocity.y *= jump_cut_mult
		_can_cut_jump = false

	_apply_gravity(delta)
	# Float: hold jump while falling to sink slowly, for as long as you like
	if on_floor:
		_float_blocked = false
	if not on_floor and velocity.y > float_fall_speed and Input.is_action_pressed("jump") and Game.has_ability("float") and not _float_blocked:
		velocity.y = move_toward(velocity.y, float_fall_speed, 2500.0 * delta)
		_floating = true

	if not on_floor and can_cling:
		# Hold up against a ceiling to stick to it
		if iy < 0 and _touching_ceiling():
			_enter_ceiling()
			return
		# Hold toward a wall to grab it
		# (Just walked off a ledge? Grabbing its side wall behind you needs down held,
		# so steering back against the drift doesn't snag you onto it.)
		var regrab_blocked := _left_ledge_t > 0.0 and ix == -_left_ledge_dir and iy <= 0
		if ix != 0 and _wall_lock_t <= 0.0 and velocity.y > -cling_max_rise_speed and not regrab_blocked and _touching_wall(ix):
			_enter_cling(ix)
			return

	if Input.is_action_just_pressed("dash") and _try_dash():
		return
	if on_floor and _try_heal():
		return
	if _attack_buffer_t > 0.0:
		_try_attack()
	_try_tentacles()


func _state_cling() -> void:
	var ix := _input_x()
	var iy := _input_y()
	# Holding toward the wall counts as climbing up it, so you can walk up walls
	var climb := iy if iy != 0 else (-1 if ix == _wall_dir else 0)
	# Look away from the wall, or at it while you press toward it (slashes go that way too)
	if _attack_t <= 0.0:
		facing = _wall_dir if ix == _wall_dir else -_wall_dir
	velocity.x = _wall_dir * 10.0  # press gently into the wall to stay flush
	if climb < 0:
		velocity.y = -climb_up_speed
	elif climb > 0:
		velocity.y = climb_down_speed
	else:
		velocity.y = 0.0
	velocity.y += _surf_boost.y
	_surf_boost = _surf_boost.move_toward(Vector2.ZERO, overspeed_decel_ground * get_physics_process_delta_time())

	if _jump_buffer_t > 0.0:
		# Wall jump: leap away from the wall
		_jump_buffer_t = 0.0
		state = State.NORMAL
		velocity = Vector2(-_wall_dir * wall_jump_push, -_jump_velocity * 0.95)
		_wall_lock_t = wall_jump_lock
		_can_cut_jump = true
		_squash(Vector2(0.75, 1.25))
		return
	if Input.is_action_just_pressed("dash") and _try_dash():
		return
	if _try_heal():
		return
	if _attack_buffer_t > 0.0:
		_try_attack()
	_try_tentacles()

	if ix == -_wall_dir and _detach_block_t <= 0.0:
		state = State.NORMAL
		return
	if is_on_floor() and climb >= 0:
		state = State.NORMAL
		return
	# Inner corner: climb up into a ceiling
	if iy < 0 and ix == 0 and _touching_ceiling():
		_enter_ceiling()
		facing = -_wall_dir
		return
	if not _touching_wall(_wall_dir):
		if iy > 0 and _try_wrap_under():
			return
		state = State.NORMAL
		if climb < 0 or _surf_boost.y < -50.0:
			# Climbed past the top of the wall: hop up onto the ledge
			velocity = Vector2(_wall_dir * 150.0, -ledge_pop_velocity)
			_control_lock_t = 0.15


func _state_ceiling() -> void:
	var ix := _input_x()
	var iy := _input_y()
	velocity = Vector2(ix * ceiling_speed + _surf_boost.x, -10.0)  # press gently into the ceiling
	_surf_boost = _surf_boost.move_toward(Vector2.ZERO, overspeed_decel_ground * get_physics_process_delta_time())
	if ix != 0:
		facing = ix

	# Let go: only jump releases a ceiling
	if _jump_buffer_t > 0.0:
		_jump_buffer_t = 0.0
		state = State.NORMAL
		velocity = Vector2(ix * run_speed * 0.5, 60.0)
		return
	if Input.is_action_just_pressed("dash") and _try_dash():
		return
	if _try_heal():
		return
	if _attack_buffer_t > 0.0:
		_try_attack()
	_try_tentacles()

	# Inner corner: crawl into a wall
	if ix != 0 and _touching_wall(ix):
		_enter_cling(ix)
		return
	if not _touching_ceiling():
		# Ceiling ended: hold up to wrap round onto the side, otherwise drop
		if iy < 0 and ix != 0 and _try_wrap_up(ix):
			return
		state = State.NORMAL


func _state_dash(delta: float) -> void:
	if _dash_windup_left > 0.0:
		# Gather: brake to a hover, then burst
		_dash_windup_left -= delta
		velocity = velocity.move_toward(Vector2.ZERO, 4000.0 * delta)
		if _dash_windup_left <= 0.0:
			_launch_dash()
		return
	# Holding the button keeps the dash going, draining ink faster the longer you hold
	var draining := Input.is_action_pressed("dash") and _dash_spent < dash_max_ink and ink > 0.0
	if draining:
		var rate := dash_hold_drain_start + dash_hold_drain_accel * _dash_hold_t
		var amount := minf(rate * delta, minf(dash_max_ink - _dash_spent, ink))
		add_ink(-amount)
		_dash_spent += amount
		_dash_hold_t += delta
	else:
		_dash_t -= delta
	# Steer with momentum: holding a direction bends the dash toward it. The turn
	# is gentle at full speed and tightens as you slow; pressing against the dash
	# bleeds speed, and the speed builds back up once you're heading the way you want.
	var spd := _dash_vel.length()
	var against := 0.0
	if Input.is_action_pressed("dash"):
		var want := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if want != Vector2.ZERO:
			var desired := want.normalized()
			var strength := minf(want.length(), 1.0)
			var turn := _dash_dir.angle_to(desired)
			if absf(turn) > PI - 0.05:
				# Dead-straight reversal: swing round upward
				turn = PI if _dash_dir.rotated(0.1).y < _dash_dir.rotated(-0.1).y else -PI
			var max_turn := dash_steer_accel * strength / maxf(spd, 200.0) * delta
			_dash_dir = _dash_dir.rotated(clampf(turn, -max_turn, max_turn))
			against = maxf(0.0, -desired.dot(_dash_dir)) * strength
	if against > 0.0:
		spd = maxf(spd - dash_turn_brake * against * delta, 150.0)
	else:
		spd = lerpf(spd, dash_speed, minf(1.0, dash_speed_recover * delta))
	_dash_vel = _dash_dir * spd
	if absf(_dash_dir.x) > 0.2:
		facing = 1 if _dash_dir.x > 0.0 else -1
	velocity = _dash_vel
	if _dash_t <= 0.0:
		state = State.NORMAL
		velocity = Vector2(_dash_dir.x * run_speed, _dash_dir.y * dash_speed * dash_end_carry)


func _state_grapple(delta: float) -> void:
	_grapple_t += delta
	var to_target := _grapple_target - global_position
	var dir := to_target.normalized()

	if _jump_buffer_t > 0.0:
		# Jump out of a grapple
		_jump_buffer_t = 0.0
		_release_grapple()
		velocity = Vector2(velocity.x * 0.7, -_jump_velocity * 0.85)
		_can_cut_jump = true
		_squash(Vector2(0.75, 1.25))
		return
	_try_tentacles()  # the other arm can hook on mid-pull

	if _grapple_hook:
		if to_target.length() < 6.0:
			_enter_hang()
		elif _grapple_t >= grapple_max_time:
			if _grapple_arms().size() >= 2:
				_enter_hang()  # strung between two points: hang as close as we got
			else:
				_release_grapple()
				velocity *= 0.35
		elif to_target.length() <= grapple_speed * delta:
			velocity = to_target / delta  # land exactly on the hang point
		else:
			velocity = dir * grapple_speed
		return

	var arrived := to_target.length() < 4.0
	if _grapple_t > 0.02:
		for i in get_slide_collision_count():
			if get_slide_collision(i).get_normal().dot(dir) < -0.5:
				arrived = true
	if arrived or _grapple_t >= grapple_max_time:
		_grapple_arrive()
		return
	velocity = dir * grapple_speed


## Dangling from a hook, or strung between two grapple points. Jump to launch
## off, tap down to let go. The free arm's key lashes it out too (hook on and
## you hang between both); a hooked arm's key makes it let go and lash out
## again, so you can go hand over hand.
func _state_hang(delta: float) -> void:
	var ix := _input_x()
	if ix != 0:
		facing = ix
	velocity = (_grapple_target - global_position) / delta * 0.3  # hold position
	_can_air_dash = true

	if _jump_buffer_t > 0.0:
		_jump_buffer_t = 0.0
		_release_grapple()
		velocity = Vector2(ix * run_speed, -_jump_velocity)
		_can_cut_jump = true
		_squash(Vector2(0.75, 1.25))
		return
	if Input.is_action_just_pressed("move_down"):
		_release_grapple()
		velocity = Vector2.ZERO
		return
	if Input.is_action_just_pressed("dash") and _try_dash():
		_cancel_tentacles()
		return
	for arm in _arms:
		if arm.buffer_t <= 0.0:
			continue
		if arm.grappling:
			_release_grapple_arm(arm)
			arm.state = Tentacle.IDLE
			arm.cd = 0.0  # swinging hook to hook stays fluid
		_try_tentacle(arm)
		return
	if _attack_buffer_t > 0.0:
		_try_attack()


## Hold the heal button while anchored (ground, wall or ceiling): every
## heal_time seconds, spend heal_ink_cost ink for one mask. Let go or get hit
## to stop; an interrupted heal costs nothing.
func _state_healing(delta: float) -> void:
	if not Input.is_action_pressed("heal"):
		state = _heal_return
		return
	match _heal_return:
		State.CLING:
			velocity = Vector2(_wall_dir * 10.0, 0.0)
		State.CEILING:
			velocity = Vector2(0.0, -10.0)
		_:
			velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
			_apply_gravity(delta)
			if not is_on_floor():
				state = State.NORMAL  # knocked off the ground
				return
	_heal_t += delta
	if _heal_t >= heal_time:
		_heal_t = 0.0
		add_ink(-heal_ink_cost)
		heal(1)
		_squash(Vector2(1.2, 0.85))
		_spawn_ink_burst(Vector2.UP)
		if ink < heal_ink_cost or health >= max_health:
			state = _heal_return


func _try_heal() -> bool:
	if not Input.is_action_pressed("heal") or health >= max_health:
		return false
	if _attack_t > 0.0 or _arms.any(func(a: Arm) -> bool: return a.state != Tentacle.IDLE):
		return false
	if ink < heal_ink_cost:
		if Input.is_action_just_pressed("heal"):
			ink_denied.emit()
		return false
	_heal_return = state
	state = State.HEALING
	_heal_t = 0.0
	return true


## Latched onto a LARGE/HUGE enemy: get pulled onto its side, then ride along
## while you hold that arm's tentacle key (slash away with your other limb).
## Let go or jump to push off it for some height.
func _state_latch(delta: float) -> void:
	if not is_instance_valid(_latch_target) or _latch_target.is_queued_for_deletion() or _latch_arm == null:
		_end_latch(false)
		return
	_latch_t += delta
	var e := _latch_target
	var half: Vector2 = e.call("half_size") if e.has_method("half_size") else Vector2(20, 20)
	var side := 1.0 if global_position.x >= e.global_position.x else -1.0
	facing = -int(side)  # face the enemy so slashes land
	var rel_y := clampf(global_position.y - e.global_position.y, -half.y, half.y)
	var target := e.global_position + Vector2(side * (half.x + body_size.x * 0.5 + 2.0), rel_y)
	_latch_arm.anchor = e.global_position
	var to := target - global_position
	if not _latch_arrived:
		if to.length() < 8.0 or _latch_t > grapple_max_time:
			_latch_arrived = true
		velocity = to.normalized() * grapple_speed if to.length() > grapple_speed * delta else to / delta
	else:
		var enemy_velocity: Vector2 = e.get("velocity") if e is CharacterBody2D else Vector2.ZERO
		velocity = to / delta * 0.5 + enemy_velocity
	_can_air_dash = true

	if _jump_buffer_t > 0.0 or not Input.is_action_pressed(_latch_arm.action) or _latch_t > latch_max_time:
		_jump_buffer_t = 0.0
		_end_latch(true)
		return
	if Input.is_action_just_pressed("dash"):
		_end_latch(false)
		_try_dash()
		return
	if _attack_buffer_t > 0.0:
		_try_attack()


func _start_latch(arm: Arm, enemy: Node2D) -> void:
	_end_slick_grip()  # the other arm can't stay planted while this one hauls you off
	if _grapple_arms().size() > 0:
		_release_grapple()
	_latch_target = enemy
	_latch_arrived = false
	_latch_t = 0.0
	_latch_arm = arm
	arm.state = Tentacle.ATTACHED
	arm.anchor = enemy.global_position
	_grapple_target = enemy.global_position
	state = State.LATCH
	_can_cut_jump = false
	if enemy.has_method("stagger"):
		enemy.call("stagger", latch_stagger_time)  # only LARGE ones get dazed
	if enemy.get("weight") == Crawler.Weight.HUGE:
		_invuln_t = maxf(_invuln_t, latch_iframes)
	Game.hit_stop(0.05)
	shake(3.0)


## Let go of a large/huge enemy; `push` kicks you off it for some height.
func _end_latch(push: bool) -> void:
	var away := float(-facing)
	if is_instance_valid(_latch_target):
		away = 1.0 if global_position.x >= _latch_target.global_position.x else -1.0
	_latch_target = null
	state = State.NORMAL
	if _latch_arm != null:
		if _latch_arm.state == Tentacle.ATTACHED:
			_latch_arm.state = Tentacle.RETRACT
		_latch_arm.cd = tentacle_recovery
		_latch_arm = null
	if push:
		velocity = Vector2(away * push_off_velocity.x, -push_off_velocity.y)
		facing = int(away)
		_control_lock_t = 0.12
		_squash(Vector2(0.75, 1.25))


## Heavy things you're holding slow you down (two heavy things, even more).
func _holder_speed_mult() -> float:
	var mult := 1.0
	for arm in _arms:
		if arm.state == Tentacle.HOLD and is_instance_valid(arm.held):
			var m: Variant = arm.held.get("holder_speed_mult")
			if m != null:
				mult *= m
	return mult


func _state_hurt(delta: float) -> void:
	_stun_t -= delta
	_apply_gravity(delta)
	if _stun_t <= 0.0:
		state = State.NORMAL


func _state_frozen(delta: float) -> void:
	velocity = Vector2.ZERO
	_frozen_t -= delta
	if _frozen_t <= 0.0:
		global_position = _safe_pos
		state = State.NORMAL
		_invuln_t = maxf(_invuln_t, 0.5)
		camera.reset_smoothing()


# ---------------------------------------------------------------- movement actions

func _do_jump() -> void:
	velocity.y = -_jump_velocity
	_jump_buffer_t = 0.0
	_coyote_t = 0.0
	_can_cut_jump = true
	_squash(Vector2(0.75, 1.25))


func _enter_cling(dir: int) -> void:
	state = State.CLING
	_wall_dir = dir
	velocity = Vector2.ZERO
	_surf_boost = Vector2.ZERO
	_can_air_dash = true
	_can_cut_jump = false
	facing = -dir


func _enter_ceiling() -> void:
	state = State.CEILING
	velocity = Vector2.ZERO
	_surf_boost = Vector2.ZERO
	_can_air_dash = true
	_can_cut_jump = false


func _enter_hang() -> void:
	state = State.HANG
	velocity = Vector2.ZERO
	_can_air_dash = true
	_can_cut_jump = false


## Standing at a ledge edge holding down: move over the edge onto the wall below it.
func _try_ledge_hang() -> bool:
	var half := body_size * 0.5
	var feet_y := global_position.y + half.y
	for d: int in [facing, -facing]:
		# Cast back toward us just under the floor surface: hits the ledge's side face
		var from := Vector2(global_position.x + d * (half.x + 8.0), feet_y + 2.0)
		var to := Vector2(global_position.x - d * half.x, feet_y + 2.0)
		var hit := _ray(from, to)
		if hit.is_empty():
			continue
		var edge_x: float = (hit["position"] as Vector2).x
		var target := Vector2(edge_x + d * (half.x + 0.5), feet_y + half.y + 1.0)
		if _free_at(target):
			global_position = target
			_enter_cling(-d)
			_detach_block_t = wrap_grace
			return true
	return false


## Climbing down a wall that ends (e.g. a platform's side): wrap under onto its underside.
func _try_wrap_under() -> bool:
	var half := body_size * 0.5
	var tx := global_position.x + _wall_dir * (body_size.x + 1.0)
	var from := Vector2(tx, global_position.y)
	var hit := _ray(from, from + Vector2(0.0, -(half.y + 12.0)))
	if hit.is_empty():
		return false
	var target := Vector2(tx, (hit["position"] as Vector2).y + half.y + 0.5)
	if not _free_at(target):
		return false
	var dir := _wall_dir
	global_position = target
	_enter_ceiling()
	facing = dir
	_detach_block_t = wrap_grace
	return true


## Crawling along a ceiling that ends: wrap up onto the side face above it.
func _try_wrap_up(d: int) -> bool:
	var half := body_size * 0.5
	var underside_y := global_position.y - half.y
	var probe := Vector2(global_position.x, underside_y - 4.0)
	var hit := _ray(probe, probe + Vector2(-d * (half.x + 12.0), 0.0))
	if hit.is_empty():
		return false
	var target := Vector2((hit["position"] as Vector2).x + d * (half.x + 0.5), underside_y - half.y - 1.0)
	if not _free_at(target):
		return false
	global_position = target
	_enter_cling(-d)
	_detach_block_t = wrap_grace
	return true


## 8-way aim from the stick/keys, adjusted for the surface we're on (`ctx`).
## Aiming into your own surface is flattened, except diagonals when
## `allow_surface_diag` (the tentacle uses those to slap-boost along it).
func _aim_direction(ctx: State, allow_surface_diag := false) -> Vector2:
	var dir := Vector2(_input_x(), _input_y())
	var diagonal := dir.x != 0.0 and dir.y != 0.0
	match ctx:
		State.CLING:
			if int(dir.x) == _wall_dir and not (allow_surface_diag and diagonal):
				dir.x = 0.0
			if dir == Vector2.ZERO:
				dir = Vector2(-_wall_dir, 0)
		State.CEILING:
			if dir.y < 0.0 and not (allow_surface_diag and diagonal):
				dir.y = 0.0
	if is_on_floor() and dir.y > 0.0 and not (allow_surface_diag and diagonal):
		dir.y = 0.0
	if dir == Vector2.ZERO:
		dir = Vector2(facing, 0)
	return dir.normalized()


func _try_dash() -> bool:
	if not Game.has_ability("dash") or _dash_cd > 0.0:
		return false
	var grounded := state == State.NORMAL and is_on_floor()
	if not grounded and not _can_air_dash:
		return false
	if ink < dash_ink_cost:
		ink_denied.emit()
		_dash_cd = 0.2  # don't spam the denial
		return false
	if not grounded:
		_can_air_dash = false
	add_ink(-dash_ink_cost)
	_dash_spent = dash_ink_cost
	_dash_hold_t = 0.0
	for arm in _arms:
		if arm.state == Tentacle.HOLD:
			_release_held(arm)
	_dash_from = state
	state = State.DASH
	_dash_windup_left = dash_windup
	_dash_t = dash_time
	_dash_cd = dash_cooldown + dash_windup
	_can_cut_jump = false
	_attack_t = 0.0
	_squash(Vector2(0.8, 0.8))  # gather in
	if dash_windup <= 0.0:
		_launch_dash()
	return true


## End of the wind-up: aim (you can adjust during the gather), burst, spray ink.
func _launch_dash() -> void:
	_dash_dir = _aim_direction(_dash_from)
	_dash_vel = _dash_dir * dash_speed
	if _dash_dir.x != 0.0:
		facing = 1 if _dash_dir.x > 0.0 else -1
	_squash(Vector2(1.35, 0.7) if absf(_dash_dir.x) >= absf(_dash_dir.y) else Vector2(0.7, 1.35))
	_spawn_ink_burst(-_dash_dir)
	shake(2.0)


func _standing_on_oneway() -> bool:
	return is_on_floor() and _free_at(global_position + Vector2(0.0, 3.0))


# ---------------------------------------------------------------- nail attack

## Limbs in use right now: each action holds one from when it starts until it
## can be used again. Add new limb actions here.
func limbs_in_use() -> int:
	var n := 0
	if _attack_cd > 0.0:
		n += 1  # slash
	for arm in _arms:
		if arm.state != Tentacle.IDLE or arm.cd > 0.0:
			n += 1  # each tentacle
	return n


func _limb_free() -> bool:
	return limbs_in_use() < max_limbs


func _try_attack() -> void:
	if _attack_cd > 0.0 or not _limb_free():
		return  # slash recovering, or every limb is busy
	_attack_buffer_t = 0.0
	_attack_cd = attack_cooldown
	_float_blocked = true  # slashing cancels the glide (press jump again to glide on)
	_attack_t = attack_active_time
	_attack_hit_ids.clear()
	_attack_connected = false
	var iy := _input_y()
	if iy < 0:
		_attack_dir = Vector2.UP  # also into a ceiling you're hanging from
	elif iy > 0 and (not is_on_floor() or _down_held()):
		_attack_dir = Vector2.DOWN  # on the ground, a deliberate down slashes into the floor
	else:
		_attack_dir = Vector2(facing, 0)
	_show_slash()


func _attack_size() -> Vector2:
	return Vector2(64, 40) if _attack_dir.x != 0.0 else Vector2(48, 60)


## Checks the slash area every frame it is active, hitting each target once.
func _update_attack(delta: float) -> void:
	if _attack_t <= 0.0:
		return
	_attack_t -= delta
	_attack_shape.size = _attack_size()
	_attack_query.transform = Transform2D(0.0, global_position + _attack_dir * ATTACK_REACH)
	for hit in get_world_2d().direct_space_state.intersect_shape(_attack_query, 16):
		var target: Object = hit["collider"]
		if target == null:
			continue
		var id := target.get_instance_id()
		if id in _attack_hit_ids:
			continue
		_attack_hit_ids.append(id)
		# Something you've got hold of (carried, or latched onto) doesn't push you
		# back: no recoil, no pogo
		var holder := _arm_holding(target)
		var grabbed := holder != null or (target == _latch_target and state == State.LATCH)
		if target.has_method("take_hit"):
			target.call("take_hit", attack_damage, _attack_dir)
			_on_attack_connected(true, not grabbed)
		elif target.has_method("slash_hit"):
			# Pebbles: knocked flying like a throw (but not one you're carrying)
			if holder != null:
				continue
			var launch := _attack_dir * pebble_hit_speed
			if _attack_dir.x != 0.0:
				launch.y -= 60.0
			target.call("slash_hit", launch)
			_on_attack_connected(false, not grabbed)
			Game.hit_stop(0.03)
			shake(2.0)
		elif target is Node and (target as Node).is_in_group("pogo"):
			_on_attack_connected(false, true)


## Nothing you carry can stretch an arm past its reach: if it's stuck (on a
## wall, or just too heavy to keep up), you stop at arm's length until you let go.
func _apply_leash() -> void:
	for arm in _arms:
		if arm.state != Tentacle.HOLD or not is_instance_valid(arm.held):
			continue
		var from_held := global_position - arm.held.global_position
		var over := from_held.length() - tentacle_range
		if over <= 0.0:
			continue
		var out := from_held.normalized()
		move_and_collide(-out * over)
		var away := velocity.dot(out)
		if away > 0.0:
			velocity -= out * away


## The arm carrying `target`, or null.
func _arm_holding(target: Object) -> Arm:
	for arm in _arms:
		if arm.state == Tentacle.HOLD and arm.held == target:
			return arm
	return null


func _on_attack_connected(hit_enemy: bool, push_back: bool) -> void:
	if push_back and _attack_dir == Vector2.DOWN:
		if not _attack_connected:
			# Pogo: bounce off whatever we hit below us
			state = State.NORMAL
			velocity.y = -_pogo_velocity
			_can_air_dash = true
			_can_cut_jump = false
	elif push_back and _attack_dir.x != 0.0 and hit_enemy:
		velocity.x = -_attack_dir.x * recoil_speed
		_control_lock_t = 0.08
	_attack_connected = true
	if hit_enemy:
		add_ink(ink_per_hit)
		Game.hit_stop(0.05)
		shake(4.0)


# ---------------------------------------------------------------- tentacle

## Builds one Arm per tentacle key, each with its own Line2D (the second is a
## copy of the Tentacle node in player.tscn, drawn a little darker).
func _setup_arms() -> void:
	var taper := Curve.new()  # thick at the octopus, thin at the tip
	taper.add_point(Vector2(0.0, 1.0))
	taper.add_point(Vector2(1.0, 0.35))
	tentacle_line.width_curve = taper
	tentacle_line.visible = false
	for i in TENTACLE_ACTIONS.size():
		var arm := Arm.new()
		arm.index = i
		arm.action = TENTACLE_ACTIONS[i]
		arm.wave_t = i * 2.3  # out of step, so two arms don't ripple in unison
		if i == 0:
			arm.line = tentacle_line
		else:
			arm.line = tentacle_line.duplicate() as Line2D
			arm.line.name = "Tentacle%d" % (i + 1)
			arm.line.default_color = tentacle_line.default_color.darkened(0.2 * i)
			add_child(arm.line)
			move_child(arm.line, tentacle_line.get_index() + i)
		_arms.append(arm)


## Fires every arm whose key was pressed (or buffered).
func _try_tentacles() -> void:
	for arm in _arms:
		if arm.buffer_t > 0.0:
			_try_tentacle(arm)


## Lash out a tentacle: hooks enemies and drags them in, or grapples you to a
## surface or hook. Passes through planks.
func _try_tentacle(arm: Arm) -> void:
	if not Game.has_ability("tentacle") or arm.cd > 0.0 or arm.state != Tentacle.IDLE or not _limb_free():
		return
	arm.buffer_t = 0.0
	arm.cd = tentacle_cooldown
	_eat_touching_snacks()
	arm.state = Tentacle.EXTEND
	arm.dir = _aim_direction(state, true)
	arm.length = 0.0
	if arm.dir.x != 0.0 and state == State.NORMAL:
		facing = 1 if arm.dir.x > 0.0 else -1


func _update_tentacles(delta: float) -> void:
	if Input.is_action_just_pressed("throw"):
		_throw_held()
	for arm in _arms:
		_update_arm(arm, delta)


func _update_arm(arm: Arm, delta: float) -> void:
	match arm.state:
		Tentacle.IDLE:
			arm.line.visible = false
			return
		Tentacle.EXTEND:
			if state not in [State.NORMAL, State.CLING, State.CEILING, State.GRAPPLE, State.HANG]:
				arm.state = Tentacle.RETRACT
			else:
				var new_len := minf(arm.length + tentacle_speed * delta, tentacle_range)
				# Surfaces and hooks: precise narrow sweep
				var hit := _tentacle_cast(arm.dir, new_len)
				var reach := new_len
				if not hit.is_empty():
					reach = global_position.distance_to(hit["point"])
				# Creatures and snacks: forgiving cone, up to the first surface (no grabbing through walls)
				var creature := _cone_target(arm.dir, reach)
				if creature != null:
					arm.length = global_position.distance_to(creature.global_position)
					if creature.has_method("is_grabbable") and not creature.call("is_grabbable"):
						_start_latch(arm, creature)  # too big to grab: pull yourself onto it instead
					elif creature.has_method("grab") and (
							Input.is_action_pressed(arm.action) or not creature.has_method("pull_toward")):
						# Still holding the key (or it's a snack): keep hold of it
						arm.held = creature
						arm.held.call("grab")
						arm.hold_t = 0.0
						arm.eat_t = 0.0
						_grab_counter += 1
						arm.grab_order = _grab_counter
						arm.state = Tentacle.HOLD
						Game.hit_stop(0.04)
					else:
						creature.call("pull_toward", global_position, enemy_pull_gap)
						Game.hit_stop(0.04)
						arm.state = Tentacle.RETRACT
						arm.cd = minf(arm.cd, tentacle_recovery)  # limb frees up quickly
				elif hit.is_empty():
					arm.length = new_len
					if new_len >= tentacle_range:
						arm.state = Tentacle.RETRACT  # a whiff keeps the full delay
				else:
					var point: Vector2 = hit["point"]
					var collider: Object = hit["collider"]
					arm.length = reach
					if collider is CollisionObject2D and ((collider as CollisionObject2D).collision_layer & LAYER_HOOKS) != 0:
						_start_grapple(arm, point, hit["normal"], collider as Node2D)
					elif arm.dir.x != 0.0 and arm.dir.y != 0.0 and arm.dir.dot(hit["normal"]) < -0.3:
						_tentacle_slap(arm, hit["normal"])
					else:
						_start_grapple(arm, point, hit["normal"], null)
						arm.slick = collider is CollisionObject2D and (
							(collider as CollisionObject2D).collision_layer & LAYER_SLICK) != 0
		Tentacle.ATTACHED:
			if _slick_grip and arm == _grip_arm:
				_update_slick_grip(delta)
			arm.length = global_position.distance_to(arm.anchor)
		Tentacle.HOLD:
			_update_hold(arm, delta)
		Tentacle.RETRACT:
			arm.length -= tentacle_speed * 3.0 * delta  # purely visual; doesn't block slashing
			if arm.length <= 0.0:
				arm.state = Tentacle.IDLE
	_draw_tentacle(arm)


## The tentacle's cone, in local space along +x: narrow at the octopus,
## widening toward the tip.
func _cone_points(length: float) -> PackedVector2Array:
	var r1 := lerpf(tentacle_radius, tentacle_cone_radius, clampf(length / tentacle_range, 0.0, 1.0))
	return PackedVector2Array([
		Vector2(0.0, -tentacle_radius), Vector2(length, -r1),
		Vector2(length, r1), Vector2(0.0, tentacle_radius)])


## Nearest enemy or snack inside a tentacle's cone, out to `length`. Skips
## anything already held (by the other arm).
func _cone_target(dir: Vector2, length: float) -> Node2D:
	if length < 1.0:
		return null
	_cone_shape.points = _cone_points(length)
	_cone_query.transform = Transform2D(dir.angle(), global_position)
	var best: Node2D = null
	var best_d := INF
	for hit in get_world_2d().direct_space_state.intersect_shape(_cone_query, 16):
		var c := hit["collider"] as Node2D
		if c == null or not (c.has_method("grab") or c.has_method("pull_toward")):
			continue
		if c.has_method("is_held") and c.call("is_held"):
			continue
		var d := global_position.distance_squared_to(c.global_position)
		if d < best_d:
			best_d = d
			best = c
	return best


## Sweeps a small circle along the aim line; returns the first surface/hook it touches.
func _tentacle_cast(dir: Vector2, length: float) -> Dictionary:
	var query := _tent_query
	query.transform = Transform2D(0.0, global_position)
	query.motion = dir * length
	var space := get_world_2d().direct_space_state
	var fractions := space.cast_motion(query)
	if fractions[1] >= 1.0:
		return {}
	query.transform = Transform2D(0.0, global_position + dir * length * fractions[1])
	query.motion = Vector2.ZERO
	var info := space.get_rest_info(query)
	if info.is_empty():
		return {}
	return {
		"collider": instance_from_id(info["collider_id"]),
		"point": info["point"],
		"normal": info["normal"],
	}


## Tentacle thrown at an angle into a surface (floor, wall or ceiling): push
## off it for a burst of speed along that surface.
func _tentacle_slap(arm: Arm, normal: Vector2) -> void:
	var along := (arm.dir - normal * arm.dir.dot(normal)).normalized()
	if normal.y < -0.7:
		# Floor: run boost
		var dir := 1.0 if along.x > 0.0 else -1.0
		velocity.x = dir * maxf(velocity.x * dir, tentacle_boost_speed)
		if not is_on_floor():
			velocity.y = minf(velocity.y, -150.0)  # a little lift when slapping from the air
		facing = int(dir)
	elif state == State.CLING and absf(normal.x) > 0.7:
		_surf_boost = along * tentacle_boost_speed  # climb boost
	elif state == State.CEILING and normal.y > 0.7:
		_surf_boost = along * tentacle_boost_speed  # crawl boost
		facing = 1 if along.x > 0.0 else -1
	else:
		# In the water next to a wall/ceiling: fling along it
		var current := velocity.dot(along)
		velocity += along * (maxf(current, tentacle_boost_speed) - current)
	arm.state = Tentacle.RETRACT
	_squash(Vector2(1.3, 0.8))
	shake(1.5)


## `hook` is set when grabbing a hook ring (we dangle below it), null for surfaces.
func _start_grapple(arm: Arm, point: Vector2, normal: Vector2, hook: Node2D) -> void:
	_end_slick_grip()  # the other arm lets go of the slick surface as this one pulls you away
	arm.state = Tentacle.ATTACHED
	arm.grappling = true
	arm.on_hook = hook != null
	arm.slick = false
	arm.anchor = hook.global_position if hook else point
	arm.normal = normal
	_retarget_grapple()
	state = State.GRAPPLE
	_grapple_t = 0.0
	_attack_t = 0.0
	_can_cut_jump = false


## Arms currently grappled onto a hook or surface.
func _grapple_arms() -> Array[Arm]:
	var out: Array[Arm] = []
	for arm in _arms:
		if arm.grappling and arm.state == Tentacle.ATTACHED:
			out.append(arm)
	return out


## Where the grapple is taking you. One arm: under its hook, or onto its
## surface. Two arms: the point halfway between them, where you hang.
func _retarget_grapple() -> void:
	var g := _grapple_arms()
	if g.size() >= 2:
		_grapple_target = (g[0].anchor + g[1].anchor) * 0.5
		_grapple_hook = true
	elif g.size() == 1:
		_grapple_hook = g[0].on_hook
		_grapple_target = g[0].anchor + Vector2(0.0, hang_offset) if g[0].on_hook else g[0].anchor


## One grappled arm lets go. If the other is still hooked on, it takes over
## and pulls you toward its own hang point.
func _release_grapple_arm(arm: Arm) -> void:
	arm.grappling = false
	if arm.state == Tentacle.ATTACHED:
		arm.state = Tentacle.RETRACT
	if _grapple_arms().is_empty():
		state = State.NORMAL
	else:
		_retarget_grapple()
		state = State.GRAPPLE
		_grapple_t = 0.0


func _grapple_arrive() -> void:
	var g := _grapple_arms()
	var arm: Arm = g[0] if g.size() > 0 else null
	var n := arm.normal if arm != null else Vector2.ZERO
	if arm != null and arm.slick and Input.is_action_pressed(arm.action):
		# Tentacle planted on a slick surface: grip it for as long as you hold that key
		state = State.NORMAL
		arm.grappling = false
		_slick_grip = true
		_grip_arm = arm
		_grip_lost_t = 0.0
	else:
		_release_grapple()
	if Game.has_ability("wall_cling"):
		if absf(n.x) > 0.7:
			var wall_dir := -1 if n.x > 0.0 else 1
			if _touching_wall(wall_dir) and not is_on_floor():
				_enter_cling(wall_dir)
				_detach_block_t = wrap_grace
				return
		elif n.y > 0.7 and _touching_ceiling():
			_enter_ceiling()
			return
	velocity *= 0.35


## The throw key flings one carried thing per press (whatever was grabbed
## first), in the aimed direction.
func _throw_held() -> void:
	var pick: Arm = null
	for arm in _arms:
		if arm.state != Tentacle.HOLD or not is_instance_valid(arm.held) or not arm.held.has_method("throw"):
			continue
		if arm.held.has_method("can_be_thrown") and not arm.held.call("can_be_thrown"):
			continue
		if pick == null or arm.grab_order < pick.grab_order:
			pick = arm
	if pick == null:
		return
	var dir := _aim_direction(state)
	pick.held.call("throw", dir * throw_speed + Vector2(0.0, -60.0))
	pick.held = null
	pick.state = Tentacle.RETRACT
	pick.cd = tentacle_recovery
	_squash(Vector2(1.2, 0.85))


## Holding something with a tentacle. Weak small enemies get reeled in and
## eaten (restores ink); healthier ones and pebbles are carried where you point
## until you let go of that arm's key or they wriggle free.
func _update_hold(arm: Arm, delta: float) -> void:
	var held := arm.held
	if not is_instance_valid(held) or held.is_queued_for_deletion():
		arm.held = null
		arm.state = Tentacle.RETRACT
		return
	var edible: bool = held.call("can_be_eaten")
	# Something edible keeps being reeled in even if you let go of the key.
	# (You keep hold while grappling, hanging or latched with the other arm.)
	var can_hold := state in [State.NORMAL, State.CLING, State.CEILING, State.GRAPPLE, State.HANG, State.LATCH]
	if not can_hold or (not edible and not Input.is_action_pressed(arm.action)):
		_release_held(arm)
		return
	arm.hold_t += delta
	if edible:
		var mouth := global_position + Vector2(facing * 6.0, 4.0)
		held.set("hold_point", mouth)
		if held.global_position.distance_to(mouth) < eat_reach or arm.eat_t > 0.0:
			# Chew on it for a while (getting hit makes you drop it); snacks go down in one gulp
			var need := eat_time if held.has_method("pull_toward") else 0.0
			var before := arm.eat_t
			arm.eat_t += delta
			if arm.eat_t >= need:
				_eat(arm, held)
				return
			if int(arm.eat_t / EAT_BITE_TIME) != int(before / EAT_BITE_TIME) or before == 0.0:
				_squash(Vector2(1.15, 0.88))  # chomp
				if held.has_method("chomped"):
					held.call("chomped")
	else:
		# Hold it wherever you point: in front, overhead, below or diagonally
		var hold_dir := Vector2(_input_x(), _input_y())
		if hold_dir == Vector2.ZERO:
			hold_dir = Vector2(facing, 0)
		var offset := hold_dir.normalized() * hold_distance
		if hold_dir.y == 0.0:
			offset.y += 6.0  # level with the ground-hugging enemies
		if _holding_count() > 1:
			# Two things carried: spread them apart so they don't sit on top of each other
			offset += offset.orthogonal().normalized() * (10.0 if arm.index == 0 else -10.0)
		held.set("hold_point", global_position + offset)
		var limit := hold_break_time
		var own_limit: Variant = held.get("struggle_time")
		if own_limit != null:
			limit = own_limit
		if arm.hold_t >= limit and held.has_method("pull_toward"):  # only creatures wriggle free
			if held.has_method("break_free"):
				held.call("break_free", self)  # heavy ones hit you as they break loose
			_release_held(arm)
			return
	arm.length = global_position.distance_to(held.global_position)


func _holding_count() -> int:
	var n := 0
	for arm in _arms:
		if arm.state == Tentacle.HOLD and is_instance_valid(arm.held):
			n += 1
	return n


## Using the tentacle also scoops up any snacks the octopus is touching,
## not just ones out along the tentacle.
func _eat_touching_snacks() -> void:
	_snack_query.transform = Transform2D(0.0, global_position)
	for hit in get_world_2d().direct_space_state.intersect_shape(_snack_query, 8):
		var snack: Object = hit["collider"]
		if snack == null or not snack.has_method("get_eaten") or snack.call("is_held"):
			continue
		var ink_gain: float = snack.get("ink_value")
		heal(snack.call("get_eaten"))
		add_ink(ink_gain)
		_squash(Vector2(1.2, 0.85))


## Shapes for the hitbox debug overlay: the queries that aren't nodes.
func debug_queries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _attack_t > 0.0 or _slash_t > 0.0:
		out.append({"type": "rect", "kind": "slash", "shape": _attack_shape,
			"xform": Transform2D(0.0, global_position + _attack_dir * ATTACK_REACH)})
	for arm in _arms:
		match arm.state:
			Tentacle.EXTEND:
				out.append({"type": "line", "kind": "probe", "from": global_position,
					"to": global_position + arm.dir * tentacle_range})
				out.append({"type": "sweep", "kind": "tentacle", "from": global_position,
					"to": global_position + arm.dir * maxf(arm.length, 0.1), "radius": tentacle_radius})
				var xf := Transform2D(arm.dir.angle(), global_position)
				out.append({"type": "poly", "kind": "snack", "points": xf * _cone_points(maxf(arm.length, 1.0))})
			Tentacle.ATTACHED:
				out.append({"type": "line", "kind": "tentacle", "from": global_position, "to": arm.anchor})
				if arm.grappling:
					out.append({"type": "circle", "kind": "tentacle", "at": _grapple_target, "radius": 6.0})
			Tentacle.HOLD:
				if is_instance_valid(arm.held):
					out.append({"type": "line", "kind": "tentacle", "from": global_position, "to": arm.held.global_position})
					out.append({"type": "circle", "kind": "snack" if arm.held.call("can_be_eaten") else "tentacle",
						"at": global_position + Vector2(facing * 6.0, 4.0), "radius": eat_reach})
	# Safe-ground check used for hazard respawns
	out.append({"type": "rect", "kind": "probe", "shape": _hazard_shape, "xform": Transform2D(0.0, global_position)})
	return out


func _eat(arm: Arm, enemy: Node2D) -> void:
	var ink_gain: float = enemy.get("ink_value")
	var healed: int = enemy.call("get_eaten")
	heal(healed)
	add_ink(ink_gain)
	arm.held = null
	arm.state = Tentacle.IDLE
	arm.length = 0.0
	_squash(Vector2(1.3, 0.8))
	_spawn_ink_burst(Vector2.UP)
	Game.hit_stop(0.06)
	shake(3.0)


func _release_held(arm: Arm) -> void:
	if is_instance_valid(arm.held):
		arm.held.call("release_hold")
	arm.held = null
	arm.state = Tentacle.RETRACT
	arm.cd = tentacle_recovery  # short beat before this limb is free again


func heal(amount: int) -> void:
	if amount > 0 and health < max_health:
		health = mini(health + amount, max_health)
		health_changed.emit(health, max_health)


func add_ink(amount: float) -> void:
	ink = clampf(ink + amount, 0.0, max_ink)
	ink_changed.emit(ink, max_ink)


func _release_grapple() -> void:
	state = State.NORMAL
	for arm in _arms:
		if arm.grappling:
			arm.grappling = false
			if arm.state == Tentacle.ATTACHED:
				arm.state = Tentacle.RETRACT


## Keep the tentacle planted while you crawl over a slick surface; let go when
## that arm's key is released, you get knocked off, or you leave the surface.
func _update_slick_grip(delta: float) -> void:
	if not Input.is_action_pressed(_grip_arm.action) or state not in [State.NORMAL, State.CLING, State.CEILING]:
		_end_slick_grip()
		return
	var contact := _slick_contact_dir()
	if contact == Vector2.ZERO:
		_grip_lost_t += delta
		if _grip_lost_t > 0.1:
			_end_slick_grip()
		return
	_grip_lost_t = 0.0
	# The tentacle's tip sticks to the surface next to you: a little down a wall,
	# or a little behind you on a floor/ceiling, so you can see it holding on
	var along := Vector2(0.0, 14.0) if contact.x != 0.0 else Vector2(-facing * 16.0, 0.0)
	_grip_arm.anchor = global_position + contact * (body_size * 0.5 + Vector2(3, 3)) + along


func _end_slick_grip() -> void:
	_slick_grip = false
	if _grip_arm != null and _grip_arm.state == Tentacle.ATTACHED:
		_grip_arm.state = Tentacle.RETRACT
		_grip_arm.cd = minf(_grip_arm.cd, tentacle_recovery)
	_grip_arm = null


## Which way a slick surface is touching us (down, left, right, up), or zero.
func _slick_contact_dir() -> Vector2:
	for dir: Vector2 in [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
		if _surface_kind(dir * 2.0) == 2:
			return dir
	return Vector2.ZERO


func _cancel_tentacles() -> void:
	_slick_grip = false
	_grip_arm = null
	_latch_target = null
	_latch_arm = null
	for arm in _arms:
		arm.grappling = false
		if arm.state == Tentacle.HOLD:
			_release_held(arm)
		elif arm.state != Tentacle.IDLE:
			arm.state = Tentacle.RETRACT


# ---------------------------------------------------------------- damage

func take_damage(amount: int, source_pos: Vector2) -> void:
	if _invuln_t > 0.0 or state == State.FROZEN:
		return
	health -= amount
	health_changed.emit(health, max_health)
	_invuln_t = invuln_time
	_float_blocked = true  # getting hit knocks you out of a glide too
	Game.hit_stop(0.1)
	shake(8.0)
	_cancel_tentacles()
	if health <= 0:
		_die()
		return
	var away := 1.0 if global_position.x >= source_pos.x else -1.0
	velocity = Vector2(away * hurt_knockback.x, hurt_knockback.y)
	state = State.HURT
	_stun_t = hurt_stun_time
	_attack_t = 0.0


## Spikes and other hazards: lose a mask and go back to the last safe ground.
func hit_hazard() -> void:
	if state == State.FROZEN:
		return
	_cancel_tentacles()
	if _invuln_t <= 0.0:
		health -= 1
		health_changed.emit(health, max_health)
		if health <= 0:
			_die()
			return
	state = State.FROZEN
	_frozen_t = 0.35
	velocity = Vector2.ZERO
	_attack_t = 0.0
	shake(6.0)


func _die() -> void:
	Game.restart()


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


# ---------------------------------------------------------------- helpers

func _tick_timers(delta: float) -> void:
	_coyote_t -= delta
	_jump_buffer_t -= delta
	_wall_lock_t -= delta
	_detach_block_t -= delta
	_control_lock_t -= delta
	_dash_cd -= delta
	_attack_cd -= delta
	_attack_buffer_t -= delta
	for arm in _arms:
		arm.cd -= delta
		arm.buffer_t -= delta
	_left_ledge_t -= delta
	_invuln_t -= delta
	if _drop_t > 0.0:
		_drop_t -= delta
		if _drop_t <= 0.0:
			collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_SLICK


func _apply_gravity(delta: float) -> void:
	var g := _gravity
	if velocity.y > 0.0:
		# Sinking: starts gentle and builds up, like settling through water
		_fall_t += delta
		var ramp := smoothstep(0.0, 1.0, _fall_t / fall_ramp_time)
		g *= lerpf(fall_start_mult, fall_gravity_mult, ramp)
	else:
		_fall_t = 0.0
		if absf(velocity.y) < apex_threshold and Input.is_action_pressed("jump"):
			g *= apex_gravity_mult
	velocity.y += g * delta
	if velocity.y > 0.0:
		velocity.y -= velocity.y * water_drag * delta
	else:
		velocity.y -= velocity.y * rise_drag * delta
	velocity.y = minf(velocity.y, max_fall_speed)


## Polish: clipping a ceiling corner by a few pixels while jumping slides you
## past it instead of bonking; dashing into a low lip steps you up onto it.
func _corner_forgiveness(pre: Vector2) -> void:
	if state == State.NORMAL and pre.y < -100.0 and is_on_ceiling() and _input_y() >= 0:
		for off in range(1, 11):
			for side: int in [-1, 1]:
				var nudged := global_position + Vector2(side * off, -3.0)
				if _free_at(nudged):
					global_position.x = nudged.x
					velocity.y = pre.y
					return
	elif state == State.DASH and is_on_wall() and absf(_dash_dir.x) > 0.7 and _dash_windup_left <= 0.0:
		var dir := signf(_dash_dir.x)
		for up in range(2, 13, 2):
			var stepped := global_position + Vector2(dir * 3.0, -up)
			if _free_at(stepped):
				global_position = stepped
				velocity = _dash_vel
				return


func _after_move(delta: float) -> void:
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		_squash(Vector2(1.25, 0.8))
		_can_cut_jump = false
		if _last_air_speed > 260.0:
			_spawn_dust()  # hard landing: puff of silt
	if not on_floor:
		_last_air_speed = maxf(velocity.y, 0.0)
	# Walked (not jumped) off a ledge: remember which way, see ledge_regrab_block
	if _was_on_floor and not on_floor and state == State.NORMAL and velocity.y >= 0.0 and absf(velocity.x) > 1.0:
		_left_ledge_t = ledge_regrab_block
		_left_ledge_dir = 1 if velocity.x > 0.0 else -1
	if on_floor:
		_left_ledge_t = 0.0
	_was_on_floor = on_floor

	# Remember the last safe ground so hazards can send us back there
	if on_floor and state == State.NORMAL:
		_safe_check_t -= delta
		if _safe_check_t <= 0.0:
			_safe_check_t = 0.1
			if not _hazard_nearby():
				_safe_pos = global_position


func _setup_queries() -> void:
	_attack_query.shape = _attack_shape
	_attack_query.collision_mask = LAYER_ENEMIES | LAYER_HAZARDS | LAYER_PROPS
	_attack_query.collide_with_areas = true
	_attack_query.collide_with_bodies = true
	_tent_shape.radius = tentacle_radius
	_tent_query.shape = _tent_shape
	_tent_query.collision_mask = LAYER_WORLD | LAYER_HOOKS | LAYER_SLICK
	_cone_query.shape = _cone_shape
	_cone_query.collision_mask = LAYER_ENEMIES | LAYER_SNACKS | LAYER_PROPS
	_hazard_shape.size = body_size + Vector2(48, 16)
	_hazard_query.shape = _hazard_shape
	_hazard_query.collision_mask = LAYER_HAZARDS
	_hazard_query.collide_with_areas = true
	_hazard_query.collide_with_bodies = false
	_body_shape.size = body_size
	_body_query.shape = _body_shape
	_body_query.collision_mask = LAYER_WORLD | LAYER_SLICK
	_ray_query.collision_mask = LAYER_WORLD
	_snack_query.shape = _body_shape
	_snack_query.collision_mask = LAYER_SNACKS


## Launch speed that reaches `height` px against gravity plus rise drag.
## (Rising with drag k: h(v) = v/k - g/k^2 * ln(1 + k v / g); solved by bisection.)
func _launch_speed_for_height(height: float) -> float:
	if rise_drag <= 0.001:
		return sqrt(2.0 * _gravity * height)
	var k := rise_drag
	var lo := 0.0
	var hi := 10000.0
	for i in 40:
		var v := (lo + hi) * 0.5
		var h := v / k - _gravity / (k * k) * log(1.0 + k * v / _gravity)
		if h < height:
			lo = v
		else:
			hi = v
	return (lo + hi) * 0.5


func _hazard_nearby() -> bool:
	_hazard_query.transform = Transform2D(0.0, global_position)
	return not get_world_2d().direct_space_state.intersect_shape(_hazard_query, 1).is_empty()


## True if our body would fit at `pos` without overlapping solid ground.
func _free_at(pos: Vector2) -> bool:
	_body_query.transform = Transform2D(0.0, pos)
	return get_world_2d().direct_space_state.intersect_shape(_body_query, 1).is_empty()


func _ray(from: Vector2, to: Vector2) -> Dictionary:
	_ray_query.from = from
	_ray_query.to = to
	return get_world_2d().direct_space_state.intersect_ray(_ray_query)


## What's in the way of a tiny move: 0 nothing, 1 grippy, 2 slick.
func _surface_kind(motion: Vector2) -> int:
	var col := move_and_collide(motion, true)
	if col == null:
		return 0
	var obj := col.get_collider() as CollisionObject2D
	if obj != null and (obj.collision_layer & LAYER_SLICK) != 0:
		return 2
	return 1


## Grippable wall/ceiling: normal ground, or slick ground while the tentacle is
## planted. Planks are one-way, so they never count here.
func _touching_wall(dir: int) -> bool:
	var kind := _surface_kind(Vector2(dir * 2.0, 0.0))
	return kind == 1 or (kind == 2 and _slick_grip)


func _touching_ceiling() -> bool:
	var kind := _surface_kind(Vector2(0.0, -2.0))
	return kind == 1 or (kind == 2 and _slick_grip)


func _on_slick_floor() -> bool:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y < -0.7:
			var obj := c.get_collider() as CollisionObject2D
			return obj != null and (obj.collision_layer & LAYER_SLICK) != 0
	return false


func _input_x() -> int:
	var x := Input.get_axis("move_left", "move_right")
	if absf(x) < 0.3:
		return 0
	return 1 if x > 0.0 else -1


## Down as a deliberate press: on a stick it must be the main direction,
## so walking with a slightly tilted stick doesn't count.
func _down_held() -> bool:
	var y := Input.get_axis("move_up", "move_down")
	var x := Input.get_axis("move_left", "move_right")
	return y > 0.5 and y >= absf(x) * 0.9


func _input_y() -> int:
	var y := Input.get_axis("move_up", "move_down")
	if absf(y) < 0.3:
		return 0
	return 1 if y > 0.0 else -1


# ---------------------------------------------------------------- visuals

func _squash(amount: Vector2) -> void:
	visual.scale = amount


func _show_slash() -> void:
	var size := _attack_size()
	var center := _attack_dir * ATTACK_REACH
	var points := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		points.append(center + Vector2(cos(a) * size.x * 0.5, sin(a) * size.y * 0.5))
	slash.polygon = points
	slash.visible = true
	_slash_t = SLASH_FADE_TIME


func _draw_tentacle(arm: Arm) -> void:
	arm.line.visible = arm.length > 0.0
	var tip := arm.dir * arm.length
	if arm.state == Tentacle.ATTACHED:
		tip = arm.anchor - global_position
	elif arm.state == Tentacle.HOLD and is_instance_valid(arm.held):
		tip = arm.held.global_position - global_position
	# A gentle ripple along the length: livelier while flying out/back, calmer when taut
	arm.wave_t += get_physics_process_delta_time() * 18.0
	var amp := 3.0 if arm.state in [Tentacle.EXTEND, Tentacle.RETRACT] else 1.2
	var side := tip.orthogonal().normalized() if tip.length() > 0.5 else Vector2.ZERO
	var pts := PackedVector2Array()
	const SEGMENTS := 8
	for i in SEGMENTS + 1:
		var t := float(i) / SEGMENTS
		var wobble := sin(arm.wave_t - t * 6.0) * amp * sin(t * PI)  # zero at both ends
		pts.append(tip * t + side * wobble)
	arm.line.points = pts


func _setup_ink() -> void:
	# Soft round blob, tinted by the colour ramp
	var blob := Gradient.new()
	blob.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	blob.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = blob
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 32
	tex.height = 32
	_ink_texture = tex

	_ink_ramp = Gradient.new()
	_ink_ramp.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	_ink_ramp.colors = PackedColorArray([
		Color(0.04, 0.02, 0.07, 0.95), Color(0.07, 0.04, 0.11, 0.6), Color(0.1, 0.05, 0.15, 0.0)])

	_ink_trail = _make_ink_particles()
	_ink_trail.amount = 48
	_ink_trail.lifetime = 0.5
	_ink_trail.emitting = false
	_ink_trail.spread = 180.0
	_ink_trail.initial_velocity_min = 10.0
	_ink_trail.initial_velocity_max = 40.0
	_ink_trail.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_ink_trail.emission_sphere_radius = 8.0
	_ink_trail.scale_amount_min = 0.3
	_ink_trail.scale_amount_max = 0.7
	add_child(_ink_trail)


func _make_ink_particles() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = _ink_texture
	p.color_ramp = _ink_ramp
	p.local_coords = false
	p.gravity = Vector2(0, -25)  # ink drifts up a little in the water
	p.damping_min = 60.0
	p.damping_max = 140.0
	p.z_index = -1
	return p


## Puff of silt kicked up by a hard landing.
func _spawn_dust() -> void:
	if _dust_ramp == null:
		_dust_ramp = Gradient.new()
		_dust_ramp.offsets = PackedFloat32Array([0.0, 1.0])
		_dust_ramp.colors = PackedColorArray([Color(0.75, 0.8, 0.85, 0.55), Color(0.75, 0.8, 0.85, 0.0)])
	var p := _make_ink_particles()
	p.color_ramp = _dust_ramp
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 10
	p.lifetime = 0.5
	p.direction = Vector2.UP
	p.spread = 80.0
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 90.0
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.5
	get_parent().add_child(p)
	p.global_position = global_position + Vector2(0.0, body_size.y * 0.5)
	p.emitting = true
	get_tree().create_timer(0.8).timeout.connect(p.queue_free)


## A gust of ink sprayed out behind the dash.
func _spawn_ink_burst(direction: Vector2) -> void:
	var p := _make_ink_particles()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 28
	p.lifetime = 0.7
	p.direction = direction
	p.spread = 40.0
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 240.0
	p.damping_min = 250.0
	p.damping_max = 400.0
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.1
	get_parent().add_child(p)
	p.global_position = global_position
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


func _update_visuals(delta: float) -> void:
	visual.scale = visual.scale.lerp(Vector2.ONE, minf(1.0, 14.0 * delta))

	# Hang upside down on ceilings (Visual's origin is at the feet)
	var upside_down := state == State.CEILING or (state == State.HEALING and _heal_return == State.CEILING)
	visual.rotation = PI if upside_down else 0.0
	visual.position = Vector2(0, -20) if upside_down else Vector2(0, 20)
	eye.position.x = 5.0 * facing * (-1.0 if upside_down else 1.0)

	var alpha := 1.0
	if _invuln_t > 0.0 and state != State.FROZEN:
		alpha = 0.35 if fmod(_invuln_t, 0.12) < 0.06 else 1.0
	elif state == State.FROZEN:
		alpha = 0.3
	var winding_up := state == State.DASH and _dash_windup_left > 0.0
	var tint := Color(0.45, 0.4, 0.55) if winding_up else Color.WHITE
	if state == State.HEALING:
		tint = Color.WHITE.lerp(Color(1.7, 1.3, 1.7), _heal_t / heal_time)  # glows as the heal charges
	visual.modulate = Color(tint.r, tint.g, tint.b, alpha)
	_ink_trail.emitting = state == State.DASH and not winding_up

	if _slash_t > 0.0:
		_slash_t -= delta
		slash.modulate.a = _slash_t / SLASH_FADE_TIME
	else:
		slash.visible = false

	# Camera: look a little ahead of the octopus, plus screen shake
	var look := Vector2(facing * 40.0 + clampf(velocity.x * 0.1, -30.0, 30.0),
		clampf((velocity.y - 150.0) * 0.15, 0.0, 70.0))  # peek down on long falls
	camera.position = camera.position.lerp(look, minf(1.0, 2.5 * delta))
	if _shake > 0.0:
		camera.offset = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
		_shake = maxf(0.0, _shake - 30.0 * delta)
	else:
		camera.offset = Vector2.ZERO
