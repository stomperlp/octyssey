class_name Player
extends CharacterBody2D
## The octopus. All tuning values are exported: select the Player in the
## editor (player.tscn) and tweak them in the Inspector.
##
## This script moves it (running, jumping, climbing, dashing) and keeps track of its health
## and ink. The rest is in parts of its own, each with its script on a node in player.tscn:
##   - Tentacles (tentacles.gd): throwing the arms, what they aim at, pulling yourself to it
##   - Grips (grips.gd): arms planted on a surface, and moving along it with them
##   - Carrying (carrying.gd): what the arms hold: eating it, throwing it
##   - Slash (slash.gd) and Shield (shield.gd): the two tools
##   - Squeezing (squeezing.gd): in and out of holes
##   - Visual (player_visual.gd): how it looks; the placeholder art is below this node
##   - Camera2D (player_camera.gd): where the camera looks, and shaking
## What happens in which order in every frame is all in _physics_process.
##
## Names that start with a _ are for the octopus itself: this script and its parts (and the
## tests). The rest of the game only uses the ones without.

signal health_changed(current: int, maximum: int)
signal ink_changed(current: float, maximum: float)
signal died  ## just before you wake up at your save hole
signal knocked_out  ## instead of dying, see `spared`
signal ink_denied  ## tried something without enough ink for it
## An arm grabbed something, let go (thing is null), or it became possible or
## impossible to carry it because another arm joined or left.
signal arm_grab_changed(arm: int, thing: Node2D, carried: bool)
signal arms_changed(busy: int)  ## one bit per arm that's in use right now
signal tools_changed  ## one was thrown, or is back in its slot

enum State { NORMAL, CLING, CEILING, LEAN, SPAN, CORNER, DASH, GRAPPLE, HANG, LATCH, HEALING, IN_HOLE, HURT, FROZEN, CAUGHT, DOWN }
enum Surface { NONE, GRIPPY, SLICK }

# Physics layers (bit values)
const LAYER_WORLD := 1  # solid ground: stand, climb and grapple on every side
const LAYER_PLAYER := 2
const LAYER_ENEMIES := 4
const LAYER_HAZARDS := 8
const STEERING: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]
const LAYER_HOOKS := 16  # tentacle-only anchors: not solid, can't be stood on
const LAYER_ONEWAY := 32  # planks: stand on from above only, tentacle passes through
const LAYER_SNACKS := 64  # background critters: tentacle-only, eaten for ink
const LAYER_SLICK := 128  # slick surfaces: solid, but you can only hang off them by your tentacles
const LAYER_BREAKABLE := 512  # walls a slash can break (they're solid ground too)
const LAYER_ITEMS := 1024  # things to take with you: tentacle-only (see Item)
const LAYER_PROPS := 256  # pebbles and other things you can carry and throw
const LAYER_COURT := 2048  # boards and rings: only the ball bounces off them
const SOLID := LAYER_WORLD | LAYER_SLICK  # what nothing gets through
const GROUND := SOLID | LAYER_ONEWAY  # everything you can stand on

## One input action per arm. What it does depends on the tool in its slot (see
## Tools and Game.loadout); without one it's a bare tentacle.
const ARM_ACTIONS: Array[StringName] = [&"arm_1", &"arm_2", &"arm_3", &"arm_4"]
const EDGE_ROOM := 14.0  # this far from an edge, at least, is where we come back to after spikes
const HATCH_INK := 60.0
const STRUGGLES := 5  # caught without a slash: this many presses get you loose too
const FLING_SPEED := 1300.0
const CUT_GRACE := 0.8  # nothing hurts you for so long after you got loose
const CLIMBED := &"climbed"  # you know how: remembered in the saved game
const CLIMB_HINT_AFTER := 1.0
const CLIMB_LEARNED := 0.4
const ADRIFT_IN := [State.NORMAL, State.DASH, State.HURT]  # in these a current takes us along
const CURRENT_RESPONSE := 7.0  # how quickly it gets hold of us, and lets go
const DIVE_SPLASH := 400.0  # landing this fast pushes small things aside
const STIR_REACH := 70.0  # dashing pushes small things this near aside
const STIR_PUSH := 900.0
const FLY_SPEED := 520.0
const FLY_FAST := 1500.0

@export_group("Run")
@export var run_speed := 190.0
## Water resistance: speed eases toward the target instead of snapping.
## Higher = snappier. (Roughly: 3 / response = seconds to reach full speed.)
@export var ground_response := 8.5
@export var ground_stop_response := 8.0
@export var air_response := 3.8
@export var air_stop_response := 2.0  ## low = glide further when you let go mid-air
@export var overspeed_decel_ground := 350.0  ## how fast extra speed (from a dash, or tentacles that let go) fades while you keep running
@export var overspeed_decel_air := 180.0

@export_group("Jump (water)")
@export var jump_height := 138.0  ## pixels at full hold
@export var jump_time_to_apex := 0.6  ## seconds; higher = floatier
@export var jump_push_time := 0.08  ## seconds to push off up to full speed; 0 = all of it at once
@export_range(0.1, 1.0, 0.05) var jump_push_start := 0.5  ## share of the speed you leave the ground with
@export var fall_gravity_mult := 1.05  ## full sinking gravity, reached after fall_ramp_time
@export var fall_start_mult := 0.25  ## gravity right as a fall begins: you start sinking slowly...
@export var fall_ramp_time := 0.5  ## ...and it builds up to full over this many seconds
@export var water_drag := 3.1  ## eases you into top sinking speed instead of a hard stop
@export var apex_gravity_mult := 0.6  ## floatier at the top while holding jump
@export var apex_threshold := 70.0
@export var rise_drag := 0.5  ## water slows you as you rise (jump strength is raised to compensate)
@export var jump_cut_mult := 0.35  ## upward speed kept when jump is released early...
@export var jump_cut_time := 0.1  ## ...eased off over this long
@export var max_fall_speed := 300.0  ## hard cap on sinking speed
@export var lifted_fall_speed := 80.0  ## sinking speed while carrying something buoyant (a pufferfish)
@export var coyote_time := 0.1  ## can still jump this long after leaving a ledge
@export var jump_buffer_time := 0.12  ## jump pressed slightly before landing still counts

@export_group("Double jump and fast fall")
@export_range(0.1, 1.0, 0.05) var double_jump_lift := 0.85  ## as a share of a normal jump
@export var dive_speed := 620.0  ## down and jump in mid-water. More than any stream that should let you through
@export var dive_accel := 2600.0
@export var dive_least := 0.12  ## a tap dives this long (seconds), holding jump keeps you going

@export_group("Wall & ceiling cling")
@export var climb_up_speed := 150.0
@export var climb_down_speed := 225.0
@export var ceiling_speed := 135.0
@export var cling_max_rise_speed := 120.0  ## only grab walls near the top of a jump or when falling
@export var wall_jump_push := 210.0  ## sideways kick off the wall
@export_range(0.1, 1.0, 0.05) var wall_jump_lift := 0.75  ## upward kick, as a share of a normal jump
@export var wall_jump_lock := 0.16  ## reduced air control right after a wall jump
@export var ledge_pop_velocity := 200.0
@export var lean_reach := 64.0  ## how far you can lean out from a surface your tentacle is planted on
@export var lean_speed := 240.0
@export var span_reach := 216.0  ## holding one surface, an arm reaches this far for the one opposite (wall to wall, floor to ceiling), to move between them
@export var span_sway := 15.0  ## how far you swing from side to side while moving between two surfaces
@export var grip_speed_bonus := 0.4  ## each tentacle planted on the ground, wall or ceiling you're on makes you this much faster along it (not while hanging between two surfaces)
@export var wrap_grace := 0.3  ## after wrapping round a corner, held input won't make you let go
@export var ledge_regrab_block := 0.4  ## after walking off a ledge, grabbing its side needs down held

@export_group("Dash")
@export var dash_windup := 0.08  ## brief gather before the burst
@export var dash_speed := 540.0
@export var dash_time := 0.142  ## a tapped dash; holding the button extends it
@export var dash_glide := 24.0  ## how quickly the water takes the rest of your speed afterwards. Lower = you glide on further
@export var dash_cooldown := 0.4
@export var dash_end_carry := 0.3  ## share of dash speed kept vertically after an up/down dash
@export var dash_steer_accel := 2000.0  ## how hard a held dash bends toward the pressed direction
@export var dash_turn_brake := 1080.0  ## speed lost per second while pressing against the dash
@export var dash_speed_recover := 4.0  ## how quickly speed lost in a sharp turn comes back

@export_group("Slash")
## Press slash/tentacle up to this early and it fires the moment it's allowed.
@export var action_buffer_time := 0.1
@export var attack_cooldown := 0.35  ## time between slashes
@export var attack_active_time := 0.1
@export var ink_per_hit := 4.0  ## ink gained each time a slash hits an enemy
@export var pogo_height := 55.0
@export var pebble_hit_speed := 800.0  ## a slash sends a pebble flying this fast (it hurts what it hits)

@export_group("Tentacle")
@export var tentacle_range := 110.0  ## the slash reaches about 74 px
@export var tentacle_speed := 1300.0  ## how fast it shoots out
@export_range(0.0, 0.8, 0.05) var tentacle_aim_help := 0.4  ## grabs things up to this far off from where you point (radians; 0.4 = 23 degrees). Rings always allow 45 degrees
@export var tentacle_homing := 2.0  ## how fast a tentacle on its way can turn after something that moves (radians per second)
@export var tentacle_cooldown := 0.35  ## a tentacle that misses can't be thrown again for this long
@export var tentacle_retract_speed := 900.0  ## only for show: it can be thrown again before it's back
@export var tentacle_radius := 6.0  ## hit radius at the octopus (and for surfaces/hooks all the way)
@export var tentacle_cone_radius := 20.0  ## for creatures/snacks the hit area widens to this at full range
@export var tentacle_recovery := 0.05  ## a tentacle is ready again this soon after you let go or throw
@export var grapple_speed := 640.0
@export var grapple_ramp := 0.1  ## seconds for a pull (to a surface, ring or big enemy) to build up; you swoop into it
@export var grapple_max_time := 0.4
@export_range(0.1, 1.0, 0.05) var hook_jump_lift := 0.75  ## jumping off a hook or out of a grapple, as a share of a normal jump
@export var hang_offset := 20.0  ## how far below a hook you dangle
@export var slick_traction := 0.3  ## on top of slick surfaces you speed up/stop this much slower
@export var tether_time := 2.5  ## arms that aren't enough to hold a creature slip off it after this long
@export var tether_slack := 40.0  ## ...or once it has walked this far past your reach
@export var tether_snap := 95.0  ## walk away from a creature you haven't picked up and the arm drags on you more and more, and lets go at this distance
@export var tether_drag := 0.7  ## how much it slows you just before it lets go (0-1)
@export var pull_free_time := 0.25  ## pulling away from something stuck, or a large enemy you're latched onto: how long until you let go
@export var latch_stagger_time := 1.2  ## LARGE enemies are dazed this long when you latch on
@export var latch_iframes := 0.8  ## HUGE enemies: invulnerable this long as you latch on
@export var latch_max_time := 3.0  ## you push off automatically this long after the last arm grabs on (not from what you can ride)
@export var push_off_velocity := Vector2(100, 190)  ## letting go of a large/huge enemy kicks you off it

@export_group("Carrying")
@export var hold_distance := 46.0  ## held enemies dangle this far in front (inside slash range)
@export var hold_break_time := 1.2  ## enemies too healthy to eat wriggle free after this long (if they don't set their own struggle_time)
@export var throw_speed := 720.0  ## how hard you fling what you're carrying (bigger creatures fly slower, and anything heavier than a pebble needs winding up for that, see ThrowCharge)

@export_group("Eating")
## Small enemies can be eaten at or below this many times the nail damage.
@export_range(1.0, 1.5, 0.05) var eat_threshold_mult := 1.25
@export var eat_reach := 16.0
@export var eat_time := 0.9  ## seconds an enemy takes to eat once it's at your mouth (snacks are one gulp)
## While chewing on an enemy you can't slash or throw tentacles, and you move this
## much slower (running, climbing, crawling). Dashing drops the meal.
@export_range(0.0, 1.0, 0.05) var eat_move_mult := 0.3
@export_range(0.1, 1.0, 0.05) var eat_jump_mult := 0.35  ## jump strength while chewing

@export_group("Float")
@export var float_fall_speed := 45.0  ## hold jump while falling to sink this slowly (no time limit)

@export_group("Holes")
@export var hole_speed := 900.0  ## how fast you squeeze through from one hole to the next
@export var hole_max_time := 2.5  ## then you have to come out
@export var hole_cooldown := 0.6  ## before you can go in again
@export var hole_exit_grace := 0.25  ## nothing can hurt you this long after coming out
@export var hole_exit_speed := 190.0  ## out of a hole in a wall

@export_group("Shield")
@export var shield_ink_cost := 20.0  ## per mask of damage blocked. A slash gives back ink_per_hit
@export_range(0.0, 1.0, 0.05) var shield_move_mult := 0.45  ## how fast you move behind it
@export var shield_recoil := 160.0  ## a blocked hit pushes you back this fast
@export var shield_rest := 0.4  ## after a block, further hits on the shield are free this long
@export var shield_break_time := 1.5  ## block without enough ink: no shield for this long

@export_group("Heal")
@export var heal_ink_cost := 50.0  ## ink per mask healed: one section of the bar (see Hud.INK_SECTION)
@export var heal_time := 0.75  ## seconds of holding the heal button per mask

@export_group("Ink")
@export var max_ink := 100.0
@export var dash_ink_cost := 15.0  ## spent the moment you dash
@export var dash_max_ink := 50.0  ## holding dash keeps draining ink up to this much per dash
@export var dash_hold_drain_start := 30.0  ## ink/s when you start holding...
@export var dash_hold_drain_accel := 120.0  ## ...and how much faster it drains each second held

@export_group("Health")
@export var max_health := 3
@export var invuln_time := 1.0
@export var hurt_knockback := Vector2(255, -175)
@export var hurt_drag := 2.4  ## the water slows it down again
@export var hurt_stun_time := 0.22

@export_group("Crowds")
@export var shove_most := 135.0  ## however many push past at once, they move us this fast at most (climbing is a bit faster)
@export var shove_time := 0.5  ## until we're steady again

var state := State.NORMAL
var facing := 1
var health := 0
var ink := 0.0
var spared := false  ## with no health left you're knocked out instead of dying. Whoever set this decides what happens then
var watch := Vector2.INF  ## something else to keep in view: the camera stays halfway between it and us
var looking := false  ## the look key is held: the keys for moving move the camera instead of you
var in_scene := false:  ## a cutscene is on (see Level.play_scene): no key does anything and nothing hurts us, but we still fall, land and finish what we were doing. The camera only looks at `watch`
	set(value):
		in_scene = value
		_jump_buffer_t = 0.0
		slash.buffer_t = 0.0
		for arm in _arms:
			arm.buffer_t = 0.0

var _arms: Array[Arm] = []
var _arms_shown := -1  # last told to the HUD
var _has_pearl := false
var _heal_t := 0.0
var _heal_return := State.NORMAL  # surface we were on when we started healing
var _control_lock_t := 0.0  # horizontal input ignored (a blocked hit, a ledge pop)
var _turned := Vector2.ZERO  # keys that brought us round a corner: they'd mean something else now, so they don't count until released

# Jumping and falling
var _gravity := 0.0
var _jump_velocity := 0.0
var _pogo_velocity := 0.0
var _coyote_t := 0.0
var _jump_buffer_t := 0.0
var _can_cut_jump := false
var _push_t := 0.0  # pushing off: speed still building up
var _push_speed := 0.0
var _push_vy := 0.0  # what we last set, to notice when something else takes over
var _cut_t := 0.0  # jump released early: easing off
var _cut_vy := 0.0
var _drop_t := 0.0  # dropping through a plank
var _fall_t := 0.0
var _floating := false
var attack_damage := 4  # of a slash, see Tools
var _can_double_jump := true
var _flew := false  # last frame
var _free_spot := Vector2.ZERO  # flying: the last place we fit in
var _diving := false
var _can_fast_fall := true
var _dive_t := -1.0  # how long we've been diving. Below 0: we aren't
var _dive_way := 0  # -1 or 1: off to that side, 0: straight down
var _flow := Vector2.ZERO  # what the current we're in adds to our own speed (see Current)
var _in_strong_current := false
var _float_blocked := false  # a slash or a hit cancels the glide until jump is pressed again
var _last_air_speed := 0.0
var _was_on_floor := false

# Walls and ledges
var _wall_dir := 0
var _wall_lock_t := 0.0
var _detach_block_t := 0.0
var _left_ledge_t := 0.0
var _left_ledge_dir := 0

# Dashing
var _can_air_dash := true
var _dash_windup_left := 0.0
var _dash_from := State.NORMAL
var _dash_t := 0.0
var _dash_cd := 0.0
var _dash_dir := Vector2.RIGHT
var _dash_vel := Vector2.ZERO
var _dash_spent := 0.0
var _dash_hold_t := 0.0
var _dash_rest := Vector2.ZERO  # speed left over from a dash, on top of our own

# Getting hurt, caught, or pushed around
var _invuln_t := 0.0
var _stun_t := 0.0
var _frozen_t := 0.0
var _safe_pos := Vector2.ZERO
var _safe_check_t := 0.0
var _hung_t := 0.0  # on a wall, doing nothing
var _climbed_t := 0.0
var _catcher: Node2D  # who has us in its grip, see catch_by()
var _struggled := 0
var _fling_to := Vector2.INF
var _fling_damage := 0
var _shove := Vector2.ZERO  # see shove()

# Physics queries are built once and reused (no per-frame allocations)
var _hazard_shape := RectangleShape2D.new()
var _hazard_query := PhysicsShapeQueryParameters2D.new()
var _body_query := PhysicsShapeQueryParameters2D.new()
var _firm_query := PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.ZERO, GROUND)

@onready var tentacles: Tentacles = $Tentacles
@onready var grips: Grips = $Grips
@onready var carrying: Carrying = $Carrying
@onready var squeezing: Squeezing = $Squeezing
@onready var slash: Slash = $Slash
@onready var shield: Shield = $Shield
@onready var visual: PlayerVisual = $Visual
@onready var camera: PlayerCamera = $Camera2D
@onready var marker: TargetMarker = $TargetMarker
@onready var hurtbox: CollisionShape2D = $CollisionShape2D
@onready var body_size: Vector2 = (hurtbox.shape as RectangleShape2D).size


func _ready() -> void:
	collision_layer = LAYER_PLAYER
	collision_mask = GROUND
	add_to_group("player")
	add_to_group(Hitbox.GROUP)
	_gravity = 2.0 * jump_height / (jump_time_to_apex * jump_time_to_apex)
	_jump_velocity = _launch_speed_for_height(jump_height, jump_push_time)
	_pogo_velocity = _launch_speed_for_height(pogo_height)
	_set_up_queries()
	_update_max_health()
	health = max_health
	ink = max_ink
	_safe_pos = global_position
	_update_damage()
	Game.unlocks_changed.connect(_update_damage)
	visual.set_up()
	_arms = tentacles.make_arms()
	tentacles.apply_loadout()
	Game.unlocks_changed.connect(_update_max_health)
	Game.unlocks_changed.connect(tentacles.apply_loadout)
	Game.loadout_changed.connect(tentacles.apply_loadout)


func _physics_process(delta: float) -> void:
	looking = _pressed(&"look")
	if Debug.flying and not in_scene and state != State.DOWN:
		_fly(delta)
		return
	if _flew:
		_stop_flying()
	_tick_timers(delta)
	_read_keys()
	_floating = false
	_diving = false
	if state != State.NORMAL:
		_dive_t = -1.0
	_feel_current(delta)
	_run_state(delta)

	var pre_move_velocity := velocity
	Water.move_with(self, _flow if state in ADRIFT_IN else Vector2.ZERO)
	_corner_forgiveness(pre_move_velocity)
	_be_shoved(delta)
	_glide_on(delta)
	carrying.apply_leash()
	_after_move(delta)

	slash.update(delta)
	grips.update(delta)
	carrying.arrange()
	tentacles.update(delta)
	carrying.separate()
	tentacles.update_marker()

	visual.update(delta)
	slash.fade(delta)
	shield.fade(delta)
	camera.follow(delta)
	_tell_hud()


## Remembers what was pressed for a few frames, and starts what can start right away.
func _read_keys() -> void:
	if _turned != Vector2.ZERO and Vector2(_key_x(), _key_y()).dot(_turned) <= 0.0:
		_turned = Vector2.ZERO
	if _tapped("jump"):
		_jump_buffer_t = jump_buffer_time
		_float_blocked = false
	for arm in _arms:
		if _tapped(arm.action):
			if _pressed("throw_tool") and carrying.draw_tool(arm):
				continue
			match arm.tool:
				Tools.SLASH:
					slash.buffer_t = action_buffer_time
				Tools.NONE:
					tentacles.press(arm)
	shield.update()
	squeezing.look_for_holes()
	if _tapped("move_up"):
		squeezing.try_enter()


func _run_state(delta: float) -> void:
	match state:
		State.NORMAL:
			_state_normal(delta)
		State.CLING:
			_state_cling()
		State.CEILING:
			_state_ceiling()
		State.LEAN:
			grips.state_lean(delta)
		State.SPAN:
			grips.state_span(delta)
		State.CORNER:
			grips.state_corner(delta)
		State.DASH:
			_state_dash(delta)
		State.GRAPPLE:
			tentacles.state_grapple(delta)
		State.HANG:
			tentacles.state_hang(delta)
		State.LATCH:
			tentacles.state_latch(delta)
		State.HEALING:
			_state_healing(delta)
		State.IN_HOLE:
			squeezing.state_in_hole(delta)
		State.HURT:
			_state_hurt(delta)
		State.FROZEN:
			_state_frozen(delta)
		State.CAUGHT:
			_state_caught(delta)
		State.DOWN:
			_state_down(delta)


func _tick_timers(delta: float) -> void:
	_coyote_t -= delta
	_jump_buffer_t -= delta
	_wall_lock_t -= delta
	_detach_block_t -= delta
	_control_lock_t -= delta
	_dash_cd -= delta
	squeezing.cooldown -= delta
	slash.tick(delta)
	shield.tick(delta)
	for arm in _arms:
		arm.cd -= delta
		arm.buffer_t -= delta
	_left_ledge_t -= delta
	_invuln_t -= delta
	if _drop_t > 0.0:
		_drop_t -= delta
		if _drop_t <= 0.0:
			collision_mask = GROUND


# ---------------------------------------------------------------- running, falling, climbing

func _state_normal(delta: float) -> void:
	var on_floor := is_on_floor()
	var ix := _input_x()
	var iy := _input_y()
	var can_cling := Game.has(Abilities.WALL_CLING) and not in_strong_current()
	var slick_floor := on_floor and grips.arms.is_empty() and _on_slick_floor()
	if on_floor:
		_coyote_t = coyote_time
		_refresh_air_moves()

	# Horizontal movement, with water resistance (slippery on slick tops)
	if _control_lock_t <= 0.0:
		var top := run_speed * grips.speed_mult
		var target := ix * top * _holder_speed_mult()
		if ix != 0 and not carrying.is_eating() and absf(velocity.x) > top and (velocity.x > 0.0) == (ix > 0):
			# Faster than running (dash carry, tentacles that just let go): let the extra speed fade gently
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
			velocity.x = Water.ease_to(velocity.x, target, response, delta)
	_turn_to(ix)

	if on_floor and _jump_buffer_t <= 0.0 and can_cling:
		# Down at the edge of a ledge: your planted tentacles carry you round onto its side
		if iy <= 0:
			grips.down_spent = false
		elif not grips.down_spent and not grips.arms.is_empty():
			if ix != 0 and grips.try_corner(Vector2.DOWN, Vector2(ix, 0), 2.0):
				return
			if ix == 0 and (grips.try_corner(Vector2.DOWN, Vector2(facing, 0), 16.0) or grips.try_corner(Vector2.DOWN, Vector2(-facing, 0), 16.0)):
				return
		# Walk straight onto a wall
		if ix != 0 and is_on_wall() and _touching_wall(ix):
			_enter_cling(ix)
			return
	# Tentacles planted on the ground: hold up to rise off it on them
	if on_floor and iy < 0 and not grips.arms.is_empty() and _jump_buffer_t <= 0.0:
		grips.start_lean(Vector2.UP)
		return

	# Down + jump on a plank: drop through it
	if on_floor and iy > 0 and _jump_buffer_t > 0.0 and _standing_on_oneway():
		_jump_buffer_t = 0.0
		collision_mask = SOLID
		_drop_t = 0.25
		velocity.y = 60.0

	# Jumping. With down held in mid-water, it's a fast fall instead
	if _jump_buffer_t > 0.0 and not on_floor and iy > 0 and Game.has(Abilities.FAST_FALL) and not _is_lifted():
		if (_can_fast_fall or Debug.endless_jumps) and not _about_to_land():
			_dive_off(ix)
	elif _jump_buffer_t > 0.0 and _coyote_t > 0.0:
		_jump_off()
		_coyote_t = 0.0
		Puff.bubbles(get_parent(), global_position + Vector2(0, body_size.y * 0.5), 4, Vector2(8, 3))
	elif _jump_buffer_t > 0.0 and not on_floor and _can_jump_again() and not _about_to_land():
		_can_double_jump = false
		_jump_off(double_jump_lift)
		visual.squash(Vector2(1.2, 0.8))
		Puff.bubbles(get_parent(), global_position + Vector2(0, body_size.y * 0.5), 9, Vector2(14, 3))
	if _can_cut_jump and not _pressed("jump") and velocity.y < 0.0:
		_can_cut_jump = false
		_push_t = 0.0
		_cut_t = jump_cut_time
		_cut_vy = velocity.y
	_ease_jump_cut(delta)
	if on_floor:
		_float_blocked = false
	_diving = _keep_diving(ix, delta)
	var floats := _pressed("jump") and Game.has(Abilities.FLOAT) and not _float_blocked and not _diving
	if not _diving and not _push_off(delta):
		_apply_gravity(delta)
	# Float: hold jump while falling to sink slowly, for as long as you like
	if not on_floor and velocity.y > float_fall_speed and floats:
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

	if _tapped("dash") and _try_dash():
		return
	if on_floor and _try_heal():
		return
	_use_arms()


func _state_cling() -> void:
	var ix := _input_x()
	var iy := _input_y()
	# Holding toward the wall counts as climbing up it, so you can walk up walls
	var climb := iy if iy != 0 else (-1 if ix == _wall_dir else 0)
	# Look away from the wall, or at it while you press toward it (slashes go that way too)
	if slash.active_t <= 0.0:
		facing = _wall_dir if ix == _wall_dir else -_wall_dir
	velocity.x = _wall_dir * 10.0  # press gently into the wall to stay flush
	if climb < 0:
		velocity.y = -climb_up_speed * grips.speed_mult
	elif climb > 0:
		velocity.y = climb_down_speed * grips.speed_mult
	else:
		velocity.y = 0.0
	if carrying.is_eating():
		velocity.y *= eat_move_mult
	_learn_to_climb(climb)

	if _jump_buffer_t > 0.0:
		state = State.NORMAL
		_jump_off_wall(-_wall_dir)
		return
	if _tapped("dash") and _try_dash():
		return
	if _try_heal():
		return
	_use_arms()

	if ix == -_wall_dir and _detach_block_t <= 0.0:
		if not grips.arms.is_empty():
			grips.start_lean(Vector2(-_wall_dir, 0))
		else:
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
	if climb != 0 and not grips.arms.is_empty() and grips.try_corner(Vector2(_wall_dir, 0), Vector2(0, climb), 2.0):
		return
	if not _touching_wall(_wall_dir):
		if not grips.arms.is_empty() and _surface_kind(Vector2(_wall_dir * 2.0, 0.0)) == Surface.SLICK:
			grips.start_lean(Vector2(-_wall_dir, 0))
			return
		state = State.NORMAL
		if climb < 0:
			# Climbed past the top of the wall: hop up onto the ledge
			velocity = Vector2(_wall_dir * 120.0, -ledge_pop_velocity)
			_control_lock_t = 0.15


## Until you've climbed a wall for the first time, the key for it shows up when you hang there.
func _learn_to_climb(climb: int) -> void:
	if Game.recall(CLIMBED, false):
		return
	var delta := get_physics_process_delta_time()
	_hung_t = _hung_t + delta if climb == 0 else 0.0
	_climbed_t = _climbed_t + delta if climb < 0 else 0.0
	if _climbed_t > CLIMB_LEARNED:
		Game.remember(CLIMBED, true)
	elif _hung_t > CLIMB_HINT_AFTER and _hung_t - delta <= CLIMB_HINT_AFTER:
		visual.show_key(Settings.keys_text("move_up").get_slice("/", 0))


func hangs_there_lost() -> bool:
	return _hung_t > CLIMB_HINT_AFTER and not Game.recall(CLIMBED, false)


func _state_ceiling() -> void:
	var ix := _input_x()
	var iy := _input_y()
	velocity = Vector2(ix * ceiling_speed * grips.speed_mult * (eat_move_mult if carrying.is_eating() else 1.0), -10.0)  # press gently into the ceiling
	if ix != 0:
		facing = ix

	# Let go: only jump releases a ceiling
	if _jump_buffer_t > 0.0:
		_jump_buffer_t = 0.0
		state = State.NORMAL
		velocity = Vector2(ix * run_speed * 0.5, 60.0)
		return
	if _tapped("dash") and _try_dash():
		return
	if _try_heal():
		return
	_use_arms()

	if iy > 0 and not grips.arms.is_empty():
		grips.start_lean(Vector2.DOWN)
		return
	# Inner corner: crawl into a wall
	if ix != 0 and _touching_wall(ix):
		_enter_cling(ix)
		return
	if ix != 0 and not grips.arms.is_empty() and grips.try_corner(Vector2.UP, Vector2(ix, 0), 2.0):
		return
	if not _touching_ceiling():
		if not grips.arms.is_empty() and _surface_kind(Vector2(0.0, -2.0)) == Surface.SLICK:
			grips.start_lean(Vector2.DOWN)
			return
		state = State.NORMAL


func _enter_cling(dir: int) -> void:
	state = State.CLING
	_wall_dir = dir
	velocity = Vector2.ZERO
	_refresh_air_moves()
	_can_cut_jump = false
	facing = -dir


func _enter_ceiling() -> void:
	state = State.CEILING
	velocity = Vector2.ZERO
	_refresh_air_moves()
	_can_cut_jump = false


## Faces where you're going, but not while slashing, and behind the shield you back away
## without turning.
func _turn_to(dir: int) -> void:
	if dir != 0 and slash.active_t <= 0.0 and not shield.is_up:
		facing = dir


## Slash and bare tentacles, if their keys were pressed.
func _use_arms() -> void:
	slash.try_pressed()
	tentacles.try_pressed()


## Heavy things you're holding slow you down (two heavy things, even more), and
## so does the shield. Chewing slows you more than any of them, whatever the meal
## weighs.
func _holder_speed_mult() -> float:
	if carrying.is_eating():
		return eat_move_mult
	var mult := shield_move_mult if shield.is_up else 1.0
	for held in carrying.all_carried():
		var m: Variant = held.get("holder_speed_mult")
		if m != null:
			mult *= m
	return mult


# ---------------------------------------------------------------- jumping and falling

## Every jump, off whatever it is. `share` of the strength of a normal one.
func _jump_off(share := 1.0) -> void:
	_start_push(_jump_velocity * share * _eat_jump_mult())
	_jump_buffer_t = 0.0
	_can_cut_jump = true


## Shoots down through the water: straight, or off to a side.
func _dive_off(way: int) -> void:
	_can_fast_fall = false
	_dive_t = 0.0
	_dive_way = way
	_jump_buffer_t = 0.0
	_coyote_t = 0.0
	_can_cut_jump = false
	_push_t = 0.0
	_cut_t = 0.0
	var burst := Vector2(way, 1).normalized() * dive_speed
	velocity.y = burst.y
	if way != 0:
		velocity.x = way * maxf(absf(burst.x), velocity.x * way)  # (a dash may have been faster)
	visual.squash(Vector2(0.8, 1.25))
	Puff.bubbles(get_parent(), global_position - Vector2(way * 8.0, body_size.y * 0.5), 9, Vector2(14, 3))


## Until you let go of jump, land or bounce off something. Says if we're still diving.
func _keep_diving(ix: int, delta: float) -> bool:
	if _dive_t < 0.0:
		return false
	_dive_t += delta
	if is_on_floor() or velocity.y <= 0.0 or _is_lifted() or (_dive_t > dive_least and not _pressed("jump")):
		_dive_t = -1.0
		return false
	if ix != _dive_way or velocity.x * _dive_way < run_speed * 0.5:  # (a wall stopped us)
		_dive_way = 0  # from here on straight down
	velocity.y = move_toward(velocity.y, (Vector2(_dive_way, 1).normalized() * dive_speed).y, dive_accel * delta)
	return true


## Leaps away from a wall. `away` is which way that is, -1 or 1.
func _jump_off_wall(away: float, strength := 1.0) -> void:
	velocity.x = away * wall_jump_push * _eat_jump_mult()
	_jump_off(wall_jump_lift * strength)
	_wall_lock_t = wall_jump_lock


func _eat_jump_mult() -> float:
	return eat_jump_mult if carrying.is_eating() else 1.0


## Bounces off what a slash hit below us. Hanging on to something, you bob on your
## tentacle instead.
func _pogo() -> void:
	if state not in [State.LEAN, State.SPAN, State.HANG, State.LATCH]:
		state = State.NORMAL
	velocity.y = -_pogo_velocity
	_refresh_air_moves()
	_can_cut_jump = false


## Something springy below us (see Jelly) sends us this high.
func bounce(height: float) -> void:
	if state == State.GRAPPLE:
		tentacles.cancel()
	_pogo()
	velocity.y = -_launch_speed_for_height(height)
	visual.squash(Vector2(0.8, 1.25))


## Every jump starts moving right away, but takes a moment to push off to full
## speed instead of being shot upward.
func _start_push(speed: float) -> void:
	_push_speed = speed
	_push_t = jump_push_time
	_cut_t = 0.0
	velocity.y = -speed * (jump_push_start if jump_push_time > 0.0 else 1.0)
	_push_vy = velocity.y


## Runs instead of gravity while pushing off. Stops if anything else changes our
## speed (a bonk, a hit, a bounce).
func _push_off(delta: float) -> bool:
	if _push_t <= 0.0:
		return false
	if absf(velocity.y - _push_vy) > 1.0:
		_push_t = 0.0
		return false
	_push_t -= delta
	var progress := clampf(1.0 - _push_t / jump_push_time, 0.0, 1.0)
	velocity.y = -_push_speed * lerpf(jump_push_start, 1.0, progress)
	_push_vy = velocity.y
	return true


func _ease_jump_cut(delta: float) -> void:
	if _cut_t <= 0.0:
		return
	if velocity.y >= 0.0 or velocity.y < _cut_vy - 1.0:  # done, or something bounced us up
		_cut_t = 0.0
		return
	velocity.y *= pow(jump_cut_mult, minf(delta, _cut_t) / jump_cut_time)
	_cut_t -= delta
	_cut_vy = velocity.y


func _apply_gravity(delta: float) -> void:
	var g := _gravity
	if velocity.y > 0.0:
		# Sinking: starts gentle and builds up, like settling through water
		_fall_t += delta
		var ramp := smoothstep(0.0, 1.0, _fall_t / fall_ramp_time)
		g *= lerpf(fall_start_mult, fall_gravity_mult, ramp)
	else:
		_fall_t = 0.0
		if absf(velocity.y) < apex_threshold and _pressed("jump"):
			g *= apex_gravity_mult
	velocity.y += g * delta
	if velocity.y > 0.0:
		velocity.y -= velocity.y * water_drag * delta
	else:
		velocity.y -= velocity.y * rise_drag * delta
	var fastest := max_fall_speed
	for held in carrying.all_carried():
		if held is Creature and (held as Creature).lift > 0.0:
			fastest = minf(fastest, lerpf(max_fall_speed, lifted_fall_speed, (held as Creature).lift))
	if velocity.y > fastest:
		velocity.y = maxf(fastest, velocity.y - 1500.0 * delta)


## Something in our arms keeps us from sinking.
func _is_lifted() -> bool:
	return carrying.all_carried().any(func(held: Node2D) -> bool: return held is Creature and (held as Creature).lift > 0.0)


## So close to the ground that a jump should wait for it.
func _about_to_land() -> bool:
	var fall := velocity.y + _flow.y
	return fall > 0.0 and test_move(global_transform, Vector2(0.0, fall * jump_buffer_time))


func _can_jump_again() -> bool:
	return Debug.endless_jumps or (_can_double_jump and Game.has(Abilities.DOUBLE_JUMP))


## We touched something, or bounced: a dash, a second jump and a fast fall in mid-water are possible again.
func _refresh_air_moves() -> void:
	_can_air_dash = true
	_can_double_jump = true
	_can_fast_fall = true


## The water around us moves. A strong stream also tears us off whatever we hold on to.
func _feel_current(delta: float) -> void:
	var here := Current.at(global_position)
	_in_strong_current = here.length() >= Current.TEARS
	_flow = _flow.lerp(here, 1.0 - exp(-CURRENT_RESPONSE * delta))
	if here == Vector2.ZERO and _flow.length() < 2.0:
		_flow = Vector2.ZERO
	if in_strong_current():
		grips.let_go()
		if state in [State.CLING, State.CEILING]:
			state = State.NORMAL


func in_strong_current() -> bool:
	return _in_strong_current


## Launch speed that reaches `height` px against gravity plus rise drag, counting
## what's gained during a push-off of `push_time`.
## (Rising with drag k: h(v) = v/k - g/k^2 * ln(1 + k v / g); solved by bisection.)
func _launch_speed_for_height(height: float, push_time := 0.0) -> float:
	var k := maxf(rise_drag, 0.001)
	var lo := 0.0
	var hi := 10000.0
	for i in 40:
		var v := (lo + hi) * 0.5
		var h := v / k - _gravity / (k * k) * log(1.0 + k * v / _gravity) \
				+ v * (1.0 + jump_push_start) * 0.5 * push_time
		if h < height:
			lo = v
		else:
			hi = v
	return (lo + hi) * 0.5


# ---------------------------------------------------------------- dashing

func _try_dash() -> bool:
	if not Game.has(Abilities.DASH) or _dash_cd > 0.0:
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
		if arm.state == Arm.State.HOLD:
			carrying.release(arm)
	_dash_from = state
	state = State.DASH
	_dash_windup_left = dash_windup
	_dash_t = dash_time
	_dash_cd = dash_cooldown + dash_windup
	_can_cut_jump = false
	slash.active_t = 0.0
	visual.squash(Vector2(0.8, 0.8))  # gather in
	if dash_windup <= 0.0:
		_launch_dash()
	return true


## End of the wind-up: aim (you can adjust during the gather), burst, spray ink.
func _launch_dash() -> void:
	_dash_dir = _aim_direction(_dash_from)
	_dash_vel = _dash_dir * dash_speed
	if _dash_dir.x != 0.0:
		facing = 1 if _dash_dir.x > 0.0 else -1
	visual.squash(Vector2(1.35, 0.7) if absf(_dash_dir.x) >= absf(_dash_dir.y) else Vector2(0.7, 1.35))
	visual.ink_burst(-_dash_dir)
	shake(2.0)


func _state_dash(delta: float) -> void:
	if _dash_windup_left > 0.0:
		# Gather: brake to a hover, then burst
		_dash_windup_left -= delta
		velocity = velocity.move_toward(Vector2.ZERO, 4000.0 * delta)
		if _dash_windup_left <= 0.0:
			_launch_dash()
		return
	# Holding the button keeps the dash going, draining ink faster the longer you hold
	var draining := _pressed("dash") and _dash_spent < dash_max_ink and ink > 0.0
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
	if _pressed("dash"):
		var want := Vector2(_axis("move_left", "move_right"), _axis("move_up", "move_down")).limit_length()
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
		_dash_rest = _dash_vel - velocity
	Water.stir(self, STIR_REACH, STIR_PUSH * delta)


## The rest of a dash: we don't stop dead, the water slows us down.
func _glide_on(delta: float) -> void:
	if _dash_rest == Vector2.ZERO:
		return
	if state != State.NORMAL or _dash_rest.length() < 5.0:
		_dash_rest = Vector2.ZERO
		return
	if move_and_collide(_dash_rest * delta) != null:
		_dash_rest = Vector2.ZERO
	_dash_rest = Water.drag(_dash_rest, dash_glide, delta)


## 8-way aim from the stick/keys, adjusted for the surface we're on (`ctx`).
## Aiming into your own surface is flattened.
func _aim_direction(ctx: State) -> Vector2:
	var dir := _pointing()
	match ctx:
		State.CLING:
			if int(dir.x) == _wall_dir:
				dir.x = 0.0
			if dir == Vector2.ZERO:
				dir = Vector2(-_wall_dir, 0)
		State.CEILING:
			if dir.y < 0.0:
				dir.y = 0.0
	if is_on_floor() and dir.y > 0.0:
		dir.y = 0.0
	if dir == Vector2.ZERO:
		dir = Vector2(facing, 0)
	return dir.normalized()


# ---------------------------------------------------------------- healing

func _try_heal() -> bool:
	if not _pressed("heal") or health >= max_health or shield.is_up or carrying.is_eating():
		return false
	if slash.active_t > 0.0 or _arms.any(func(a: Arm) -> bool: return a not in grips.arms and a.state not in [Arm.State.IDLE, Arm.State.RETRACT, Arm.State.HOLD]):
		return false
	if ink < heal_ink_cost:
		if _tapped("heal"):
			ink_denied.emit()
		return false
	_heal_return = state
	state = State.HEALING
	_heal_t = 0.0
	return true


## Hold the heal button while anchored (ground, wall or ceiling): every
## heal_time seconds, spend heal_ink_cost ink for one mask. Let go or get hit
## to stop; an interrupted heal costs nothing.
func _state_healing(delta: float) -> void:
	if not _pressed("heal"):
		state = _heal_return
		return
	match _heal_return:
		State.CLING:
			velocity = Vector2(_wall_dir * 10.0, 0.0)
		State.CEILING:
			velocity = Vector2(0.0, -10.0)
		_:
			velocity.x = Water.ease_to(velocity.x, 0.0, ground_stop_response, delta)
			_apply_gravity(delta)
			if not is_on_floor():
				state = State.NORMAL  # knocked off the ground
				return
	_heal_t += delta
	if _heal_t >= heal_time:
		_heal_t = 0.0
		add_ink(-heal_ink_cost)
		heal(1)
		visual.squash(Vector2(1.2, 0.85))
		visual.ink_burst(Vector2.UP)
		if ink < heal_ink_cost or health >= max_health:
			state = _heal_return


## The slash gets better at a bench. What's weak enough to eat goes with it.
func _update_damage() -> void:
	attack_damage = Tools.damage(Tools.SLASH)
	Game.eat_threshold = attack_damage * eat_threshold_mult


# ---------------------------------------------------------------- health and ink

## Kresnek's pearl is worth a mask.
func _update_max_health() -> void:
	if Game.has(Abilities.PEARL) == _has_pearl:
		return
	_has_pearl = not _has_pearl
	var more := 1 if _has_pearl else -1
	max_health += more
	health = maxi(1, health + more)
	health_changed.emit(health, max_health)


## Just hatched: nearly dead, with ink to heal once (HATCH_INK). After that, you have to eat.
func start_weak() -> void:
	health = 1
	ink = HATCH_INK
	health_changed.emit(health, max_health)
	ink_changed.emit(ink, max_ink)


## Some health back, up to all of it.
func heal(amount: int) -> void:
	if amount > 0 and health < max_health:
		health = mini(health + amount, max_health)
		health_changed.emit(health, max_health)


func add_ink(amount: float) -> void:
	ink = clampf(ink + amount, 0.0, max_ink) if not Debug.endless_ink else max_ink
	ink_changed.emit(ink, max_ink)


## Gulp down a snack.
func swallow(snack: Object) -> void:
	var ink_gain: float = snack.get("ink_value")
	heal(snack.call("get_eaten"))
	add_ink(ink_gain)
	visual.squash(Vector2(1.2, 0.85))


# ---------------------------------------------------------------- getting hurt

## `attacker` gets told if the shield stopped it (Creature.blocked).
func take_damage(amount: int, source_pos: Vector2, attacker: Node = null) -> void:
	if _invuln_t > 0.0 or in_scene or state in [State.FROZEN, State.IN_HOLE, State.DOWN]:
		return
	if shield.covers(source_pos):
		shield.block(amount, attacker)
		return
	if Debug.is_safe():
		return
	health -= amount
	health_changed.emit(health, max_health)
	_invuln_t = invuln_time
	_float_blocked = true  # getting hit knocks you out of a glide too
	Game.hit_stop(0.1)
	shake(8.0)
	tentacles.cancel()
	if health <= 0:
		_die()
		return
	var away := 1.0 if global_position.x >= source_pos.x else -1.0
	velocity = Vector2(away * hurt_knockback.x, hurt_knockback.y)
	state = State.HURT
	_stun_t = hurt_stun_time
	slash.active_t = 0.0


## Spikes and other hazards: lose a mask and go back to the last safe ground.
func hit_hazard() -> void:
	if state in [State.FROZEN, State.DOWN] or Debug.flying:
		return
	tentacles.cancel()
	if _invuln_t <= 0.0 and not in_scene and not Debug.is_safe():
		health -= 1
		health_changed.emit(health, max_health)
		if health <= 0:
			_die()
			return
	state = State.FROZEN
	_frozen_t = 0.35
	velocity = Vector2.ZERO
	slash.active_t = 0.0
	shake(6.0)


func _die() -> void:
	if spared:
		state = State.DOWN
		slash.active_t = 0.0
		knocked_out.emit()
		return
	died.emit()
	Game.die()


func _state_hurt(delta: float) -> void:
	_stun_t -= delta
	velocity.x = Water.ease_to(velocity.x, 0.0, hurt_drag, delta)
	_apply_gravity(delta)
	if _stun_t <= 0.0:
		state = State.NORMAL


func _state_frozen(delta: float) -> void:
	velocity = Vector2.ZERO
	_frozen_t -= delta
	if _frozen_t <= 0.0:
		global_position = _safe_pos
		state = State.NORMAL
		make_safe(0.5)
		camera.reset_smoothing()


## Knocked out: just lies there (see `spared`).
func _state_down(delta: float) -> void:
	velocity.x = Water.ease_to(velocity.x, 0.0, hurt_drag, delta)
	_apply_gravity(delta)


## Nothing hurts us for a moment.
func make_safe(seconds: float) -> void:
	_invuln_t = maxf(_invuln_t, seconds)


## Just got hurt: flickering, nothing can touch you.
func is_untouchable() -> bool:
	return _invuln_t > 0.0


# ---------------------------------------------------------------- caught

## Something wraps itself around us: that hurts, and we're stuck until we slash ourselves
## loose (or struggle for a while, without a slash). Then `catcher.cut_loose()` is called.
## If it takes too long, the catcher can fling us (fling_at) or let go (let_loose).
## False if it didn't work: we're untouchable, or the shield was in the way.
func catch_by(catcher: Node2D, amount: int) -> bool:
	if _invuln_t > 0.0 or in_scene or state in [State.FROZEN, State.IN_HOLE, State.CAUGHT, State.DOWN]:
		return false
	var before := health
	take_damage(amount, catcher.global_position, catcher)
	if health == before or health <= 0:
		return false
	state = State.CAUGHT
	velocity = Vector2.ZERO
	_catcher = catcher
	_struggled = 0
	_fling_to = Vector2.INF
	var cutter := _arms.find_custom(func(arm: Arm) -> bool: return arm.tool == Tools.SLASH)
	visual.show_key(Settings.keys_text(ARM_ACTIONS[cutter] if cutter >= 0 else &"jump").get_slice("/", 0))
	return true


func is_caught() -> bool:
	return state == State.CAUGHT


## On our way into something, thrown by whoever caught us.
func is_flung() -> bool:
	return state == State.CAUGHT and _fling_to != Vector2.INF


## Whoever caught us throws us against something: we hit it with `amount` damage.
func fling_at(to: Vector2, amount: int) -> void:
	if state == State.CAUGHT and not is_flung():
		_fling_to = to
		_fling_damage = amount


## Loose again.
func let_loose() -> void:
	if state != State.CAUGHT:
		return
	state = State.NORMAL
	velocity = Vector2(0.0, -80.0)
	_catcher = null
	make_safe(CUT_GRACE)


func _state_caught(delta: float) -> void:
	velocity = Vector2.ZERO
	if not is_instance_valid(_catcher):
		let_loose()
		return
	if is_flung():
		global_position = global_position.move_toward(_fling_to, FLING_SPEED * delta)
		if global_position == _fling_to:
			var wall := _fling_to + (_fling_to - _catcher.global_position).normalized() * 20.0
			state = State.NORMAL
			_catcher = null
			_invuln_t = 0.0
			shake(12.0)
			Puff.silt(get_parent(), global_position, 14, body_size * 0.4)
			take_damage(_fling_damage, wall)
		return
	var cut := false
	for arm in _arms:
		if _tapped(arm.action):
			cut = cut or arm.tool == Tools.SLASH  # (the press is remembered, so the slash itself follows right after)
			_struggled += 1
			visual.squash(Vector2(1.2, 0.85))
	if _tapped("jump"):
		_struggled += 1
		visual.squash(Vector2(0.85, 1.2))
	if cut or _struggled >= STRUGGLES:
		var catcher := _catcher
		let_loose()
		catcher.call("cut_loose")


# ---------------------------------------------------------------- pushed aside

## Someone bigger pushes past us. We slide aside a little, without losing our hold: along
## the wall or ceiling we're on, never off it, and slower than we can climb against it.
## False if there's nothing to push (in a hole, on the way round a corner...).
func shove(push: Vector2) -> bool:
	if in_scene or state not in [State.NORMAL, State.CLING, State.CEILING]:
		return false
	if state == State.NORMAL and not is_on_floor():
		push *= 0.4  # or you'd never get onto a wall that's full of them
	_shove = (_shove + push).limit_length(shove_most)
	visual.squash(Vector2(1.3, 0.7) if absf(push.y) > absf(push.x) else Vector2(0.75, 1.25))
	return true


func _be_shoved(delta: float) -> void:
	if _shove == Vector2.ZERO:
		return
	match state:
		State.CLING: _shove.x = 0.0
		State.CEILING: _shove.y = 0.0
		State.NORMAL: pass
		_: _shove = Vector2.ZERO
	move_and_collide(_shove * delta)
	_shove = _shove.move_toward(Vector2.ZERO, shove_most / shove_time * delta)


# ---------------------------------------------------------------- for the rest of the game

## The hole we're sitting in, or null.
func hole() -> Hole:
	return squeezing.inside if state == State.IN_HOLE and squeezing.heading_for == null else null


## Out of sight, inside the holes: nothing can see or reach us.
func is_hidden() -> bool:
	return state == State.IN_HOLE


## Sit in there until a direction is pressed: resting, or where the game starts.
func wait_in(where: Hole) -> void:
	squeezing.wait_in(where)


## Whatever lives in there found us.
func drag_out(amount: int, source_pos: Vector2) -> void:
	if hole() != null:
		squeezing.leave()
		_invuln_t = 0.0
		take_damage(amount, source_pos)


## Put down somewhere new (coming out of a gate), with the camera already there.
func arrive_at(pos: Vector2) -> void:
	global_position = pos
	_safe_pos = pos
	camera.reset_smoothing()


## For enemies that wait for an opening: are you busy, or somewhere you can't easily
## dodge from?
func is_exposed() -> bool:
	if state in [State.HEALING, State.HANG, State.SPAN, State.GRAPPLE] or carrying.is_eating() or shield.broken_t > 0.0:
		return true
	if slash.active_t > 0.0 or slash.cooldown > attack_cooldown * 0.5:
		return true  # just swung
	return state == State.NORMAL and not is_on_floor() and velocity.y > 40.0  # coming down


## Shield up, and facing this way?
func is_guarding(from: Vector2) -> bool:
	return shield.covers(from)


## Hanging on to this (big) thing with a tentacle?
func is_riding(thing: Node2D) -> bool:
	return state == State.LATCH and tentacles.latch_target == thing


## Off the big thing we're riding (see is_riding), if we are.
func let_go() -> void:
	if state == State.LATCH:
		tentacles.end_latch(true)


## Of the screen.
func shake(amount: float) -> void:
	camera.shake(amount)


## What hits right now, see Hitbox.
func hitboxes() -> Array[Hitbox]:
	return slash.hitboxes() + tentacles.hitboxes()


## What an arm has hold of (including the big creature it's latched onto), or null.
func grabbed_by(index: int) -> Node2D:
	var arm := _arms[index]
	var thing: Variant = null
	if arm.state == Arm.State.HOLD:
		thing = arm.held
	elif arm in tentacles.latch_arms:
		thing = tentacles.latch_target
	if not is_instance_valid(thing) or (thing as Node).is_queued_for_deletion():
		return null
	return thing


## One bit per arm that's in use right now (for the HUD).
func busy_arms() -> int:
	var busy := 0
	for arm in _arms:
		var on := arm.state not in [Arm.State.IDLE, Arm.State.RETRACT]
		match arm.tool:
			Tools.SLASH:
				on = slash.cooldown > 0.0
			Tools.SHIELD:
				on = shield.is_up
		if on:
			busy |= 1 << arm.index
	return busy


func _tell_hud() -> void:
	var busy := busy_arms()
	if busy != _arms_shown:
		_arms_shown = busy
		arms_changed.emit(busy)
	for arm in _arms:
		if arm.shown_id == 0 and arm.state not in [Arm.State.HOLD, Arm.State.ATTACHED]:
			continue  # it had nothing and still doesn't
		var thing := grabbed_by(arm.index)
		var carried := thing != null and arm.state == Arm.State.HOLD and carrying.is_carried(thing)
		var id := thing.get_instance_id() if thing != null else 0
		if id != arm.shown_id or carried != arm.shown_carried:
			arm.shown_id = id
			arm.shown_carried = carried
			arm_grab_changed.emit(arm.index, thing, carried)


# ---------------------------------------------------------------- after moving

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
		visual.squash(Vector2(1.25, 0.8))
		_can_cut_jump = false
		if _last_air_speed > 90.0:
			Puff.bubbles(get_parent(), global_position + Vector2(0, body_size.y * 0.5), 5, Vector2(10, 2))
		if _last_air_speed > DIVE_SPLASH:
			Water.stir(self, STIR_REACH * 1.5, STIR_PUSH * 0.3)
		if _last_air_speed > 180.0:
			Puff.silt(get_parent(), global_position + Vector2(0, body_size.y * 0.5), 10, Vector2(10, 2))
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
			if _firm_ground() and not _hazard_nearby():
				_safe_pos = global_position


## Solid on both sides, so we don't come back half over an edge.
func _firm_ground() -> bool:
	for side: float in [-1.0, 1.0]:
		var at := global_position + Vector2(side * (body_size.x * 0.5 + EDGE_ROOM), 0.0)
		_firm_query.from = at
		_firm_query.to = at + Vector2(0.0, body_size.y * 0.5 + 8.0)
		if get_world_2d().direct_space_state.intersect_ray(_firm_query).is_empty():
			return false
	return true


# ---------------------------------------------------------------- flying (for testing, see Debug)

## Straight through everything. Hold dash to go faster.
func _fly(delta: float) -> void:
	if not _flew:
		_flew = true
		_free_spot = global_position
		if hole() != null:
			squeezing.leave()
		let_loose()
		tentacles.cancel()
		state = State.NORMAL
		slash.cancel()
	velocity = Vector2.ZERO
	var way := Vector2(_axis(&"move_left", &"move_right"), _axis(&"move_up", &"move_down")).limit_length()
	global_position += way * (FLY_FAST if _pressed("dash") else FLY_SPEED) * delta
	global_position = global_position.clamp(Vector2(camera.limit_left, camera.limit_top), Vector2(camera.limit_right, camera.limit_bottom))
	if way.x != 0.0:
		facing = 1 if way.x > 0.0 else -1
	if _free_at(global_position) and not _hazard_nearby():
		_free_spot = global_position
	visual.update(delta)
	camera.follow(delta)
	_tell_hud()


## Out of the wall, if that's where we are.
func _stop_flying() -> void:
	_flew = false
	if not _free_at(global_position):
		global_position = _free_spot
	_safe_pos = _free_spot


# ---------------------------------------------------------------- what's around us

func _set_up_queries() -> void:
	_body_query.shape = hurtbox.shape
	_body_query.collision_mask = SOLID
	_hazard_shape.size = body_size + Vector2(48, 16)
	_hazard_query.shape = _hazard_shape
	_hazard_query.collision_mask = LAYER_HAZARDS
	_hazard_query.collide_with_areas = true
	_hazard_query.collide_with_bodies = false


## True if our body would fit at `pos` without overlapping solid ground.
func _free_at(pos: Vector2) -> bool:
	_body_query.transform = Transform2D(0.0, pos)
	return get_world_2d().direct_space_state.intersect_shape(_body_query, 1).is_empty()


func _hazard_nearby(at := global_position) -> bool:
	_hazard_query.transform = Transform2D(0.0, at)
	return not get_world_2d().direct_space_state.intersect_shape(_hazard_query, 1).is_empty()


## What's in the way of a tiny move.
func _surface_kind(motion: Vector2) -> Surface:
	var hit := move_and_collide(motion, true)
	if hit == null:
		return Surface.NONE
	return Surface.SLICK if is_slick(hit.get_collider()) else Surface.GRIPPY


## No hold for your body there, only for tentacles.
static func is_slick(thing: Object) -> bool:
	return thing is CollisionObject2D and ((thing as CollisionObject2D).collision_layer & LAYER_SLICK) != 0


## Grippable wall/ceiling. Slick ones never are: you hang off those (see Grips).
## Planks are one-way, so they never count here. Walls that break don't either: you'd
## stick to them, facing away, when all you want is to hit them.
func _touching_wall(dir: int) -> bool:
	var col := move_and_collide(Vector2(dir * 2.0, 0.0), true)
	return col != null and not col.get_collider() is Breakable and not is_slick(col.get_collider())


func _touching_ceiling() -> bool:
	return _surface_kind(Vector2(0.0, -2.0)) == Surface.GRIPPY


func _on_slick_floor() -> bool:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y < -0.7:
			return is_slick(c.get_collider())
	return false


func _standing_on_oneway() -> bool:
	return is_on_floor() and _free_at(global_position + Vector2(0.0, 3.0))


# ---------------------------------------------------------------- keys

# Every key we look at goes through these, so a cutscene can take them away.

func _pressed(action: StringName) -> bool:
	return not in_scene and Input.is_action_pressed(action)


func _tapped(action: StringName) -> bool:
	return not in_scene and Input.is_action_just_pressed(action) and not (looking and action in STEERING)


func _axis(less: StringName, more: StringName) -> float:
	return 0.0 if in_scene or looking else Input.get_axis(less, more)


## Where to look while the look key is held. The same keys that move you otherwise.
func look_way() -> Vector2:
	return Input.get_vector("move_left", "move_right", "move_up", "move_down") if looking else Vector2.ZERO


func _key_x() -> int:
	var x := _axis("move_left", "move_right")
	if absf(x) < 0.3:
		return 0
	return 1 if x > 0.0 else -1


func _key_y() -> int:
	var y := _axis("move_up", "move_down")
	if absf(y) < 0.3:
		return 0
	return 1 if y > 0.0 else -1


## Left/right as -1, 0 or 1. A key that just brought us round a corner doesn't
## count until it's released (see _turned).
func _input_x() -> int:
	var x := _key_x()
	return 0 if x != 0 and x == int(_turned.x) else x


func _input_y() -> int:
	var y := _key_y()
	return 0 if y != 0 and y == int(_turned.y) else y


## Both at once.
func _pointing() -> Vector2:
	return Vector2(_input_x(), _input_y())


## Down as a deliberate press: on a stick it must be the main direction,
## so walking with a slightly tilted stick doesn't count.
func _down_held() -> bool:
	var y := _axis("move_up", "move_down")
	var x := _axis("move_left", "move_right")
	return y > 0.5 and y >= absf(x) * 0.9
