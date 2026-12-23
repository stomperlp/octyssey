class_name Player
extends CharacterBody2D
## The octopus. All tuning values are exported: select the Player in the
## editor (player.tscn) and tweak them in the Inspector.
## Placeholder art lives under the Visual node; replace its children with
## your own sprites later.

signal health_changed(current: int, maximum: int)
signal ink_changed(current: float, maximum: float)
signal died  ## just before you wake up at your save hole
signal knocked_out  ## instead of dying, see `spared`
signal ink_denied  ## tried to dash without enough ink
## An arm grabbed something, let go (thing is null), or it became possible or
## impossible to carry it because another arm joined or left.
signal arm_grab_changed(arm: int, thing: Node2D, carried: bool)
signal arms_changed(busy: int)  ## one bit per arm that's in use right now

enum State { NORMAL, CLING, CEILING, LEAN, SPAN, CORNER, DASH, GRAPPLE, HANG, LATCH, HEALING, IN_HOLE, HURT, FROZEN, CAUGHT, DOWN }
enum Tentacle { IDLE, EXTEND, ATTACHED, HOLD, RETRACT }

const TRAIL_STEP := 10.0
const TRAIL_LENGTH := 30
const LEAD_SIZE := Vector2(9, 9)  # half of the gap it looks for; bigger things slide around the edges

# Physics layers (bit values)
const LAYER_WORLD := 1  # solid ground: stand, climb and grapple on every side
const LAYER_PLAYER := 2
const LAYER_ENEMIES := 4
const LAYER_HAZARDS := 8
const LAYER_HOOKS := 16  # tentacle-only anchors: not solid, can't be stood on
const LAYER_ONEWAY := 32  # planks: stand on from above only, tentacle passes through
const LAYER_SNACKS := 64  # background critters: tentacle-only, eaten for ink
const LAYER_SLICK := 128  # slick surfaces: solid, but you can only hang off them by your tentacles
const LAYER_BREAKABLE := 512  # walls a slash can break (they're solid ground too)
const LAYER_ITEMS := 1024  # things to take with you: tentacle-only (see Item)
const LAYER_PROPS := 256  # pebbles and other things you can carry and throw

const ATTACK_REACH := Vector2(42, 44)  # how far the slash sits from the body
const SLASH_FADE_TIME := 0.12
const SLICK_REST := 22.0  # how far off a slick wall or ceiling you dangle
const SLICK_JUMP := 0.3  # hanging on one arm there's nothing to push off: hardly any height
const LEAN_OVERHANG := 24.0  # walking on planted tentacles: how far out past an edge
const PLANT_LENGTH := 30.0  # how far an arm goes to reach the surface we're on
const FOOT_STEP_TIME := 0.07  # planted tentacles: one step
const INK_PUFF_COLOR := Color(0.16, 0.07, 0.24)
const SEPARATE_SPEED := 900.0  # how fast carried things are pushed off each other
## One input action per arm. What it does depends on the tool in its slot (see
## Tools and Game.loadout); without one it's a bare tentacle.
const SLIP_COLOR := Color(0.75, 0.8, 0.9, 0.7)
const ARM_ACTIONS: Array[StringName] = [&"arm_1", &"arm_2", &"arm_3", &"arm_4"]
const HOLE_REACH := Vector2(24, 32)  # how close to a hole you have to be, sideways and up/down
const HOLE_AIM_TIME := 0.05  # inside a hole: time to press a second key for a diagonal
const MEAL_COMING := 0.3
const EDGE_ROOM := 14.0  # this far from an edge, at least, is where we come back to after spikes
const HATCH_INK := 60.0
const STRUGGLES := 5  # caught without a slash: this many presses get you loose too
const FLING_SPEED := 1300.0
const CUT_GRACE := 0.8  # nothing hurts you for so long after you got loose
const CLOSE_BY := 80.0  # without pointing, arms find things this near on any side
const EAT_BITE_TIME := 0.22  # a chomp (squash + flash) this often while eating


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
@export var dash_time := 0.17  ## a tapped dash; holding the button extends it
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
@export var attack_damage := 4
@export var ink_per_hit := 4.0  ## ink gained each time a slash hits an enemy
@export var pogo_height := 55.0
@export var recoil_speed := 190.0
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
@export var latch_max_time := 3.0  ## you push off automatically this long after the last arm grabs on
@export var push_off_velocity := Vector2(100, 190)  ## letting go of a large/huge enemy kicks you off it

@export_group("Carrying")
@export var hold_distance := 46.0  ## held enemies dangle this far in front (inside slash range)
@export var hold_break_time := 1.2  ## enemies too healthy to eat wriggle free after this long (if they don't set their own struggle_time)
@export var throw_speed := 720.0  ## how hard you fling what you're carrying (bigger creatures fly slower)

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
@export var hurt_knockback := Vector2(190, -175)
@export var hurt_stun_time := 0.22

@export_group("Crowds")
@export var shove_most := 135.0  ## however many push past at once, they move us this fast at most (climbing is a bit faster)
@export var shove_time := 0.5  ## until we're steady again

var state := State.NORMAL
var facing := 1
var health := 0
var ink := 0.0

var _gravity := 0.0
var _jump_velocity := 0.0
var _coyote_t := 0.0
var _jump_buffer_t := 0.0
var _can_cut_jump := false
var _push_t := 0.0  # pushing off: speed still building up
var _push_speed := 0.0
var _push_vy := 0.0  # what we last set, to notice when something else takes over
var _cut_t := 0.0  # jump released early: easing off
var _cut_vy := 0.0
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
var _corner_from := Vector2.ZERO  # going round a corner: where from...
var _corner_via := Vector2.ZERO
var _corner_to := Vector2.ZERO  # ...and where to, on the next surface
var _corner_away := Vector2.ZERO  # pointing off that surface
var _corner_slick := false
var _corner_t := 0.0
var _corner_time := 0.0
var _turned := Vector2.ZERO  # keys that brought us round a corner: they'd mean something else now, so they don't count until released
var _down_spent := false  # down was pressed to plant an arm, not to go over the edge
var _lean_turn_t := 0.0  # leaning out and swinging round a corner
var _span_phase := 0.0  # between two surfaces: where we are in the swing
var _span_axis := Vector2.RIGHT  # from one to the other: RIGHT for walls, DOWN for ceiling and floor
var _span_lo := 0.0  # where they are along that axis
var _span_hi := 0.0
var _tilt := 0.0
var _lean_home := Vector2.ZERO  # where we were on the surface
var _lean_slick := false
var _below_slick := false  # what _surface_below last found
var _lean_walk := Vector2.ZERO  # speed along the surface while leaning out on two arms or more
var _lean_away := Vector2.ZERO  # pointing off it
var _grip_lost_t := 0.0
var _grip_speed := 1.0  # speed along a surface from planted tentacles; eases in and out
var _latch_target: Node2D = null  # large/huge enemy we're latched onto
var _latch_arrived := false
var _latch_t := 0.0
var _latch_pull_t := 0.0
var _arms: Array[Arm] = []
var _latch_arms: Array[Arm] = []  # the arms latched onto a large/huge enemy
var _grips: Array[Arm] = []  # arms planted on the surface we're on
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
var _foot_ray := PhysicsRayQueryParameters2D.new()
var _spike_query := PhysicsPointQueryParameters2D.new()
var _prick_shape := CircleShape2D.new()
var _prick_query := PhysicsShapeQueryParameters2D.new()
var _snack_query := PhysicsShapeQueryParameters2D.new()
var _cone_shape := ConvexPolygonShape2D.new()
var _cone_query := PhysicsShapeQueryParameters2D.new()
var _reach_shape := CircleShape2D.new()
var _reach_query := PhysicsShapeQueryParameters2D.new()
var _attack_cd := 0.0
var _arms_shown := -1
var _room_shape := RectangleShape2D.new()
var _trail: PackedVector2Array = []  # where we were lately, newest first: things we carry follow it around corners
var _lead_shape := RectangleShape2D.new()
var _lead_query := PhysicsShapeQueryParameters2D.new()
var _room_query := PhysicsShapeQueryParameters2D.new()
var _room_ray := PhysicsRayQueryParameters2D.new()
var _has_pearl := false
var _hole: Hole = null  # the one we're in
var _waiting := false  # in there until we move: resting, or where the game starts
var _wait_ready := false  # no direction held any more since then
var _hole_to: Hole = null  # the one we're squeezing through to
var _hole_near: Hole = null  # we could go in there right now
var _hole_t := 0.0
var _hole_cd := 0.0
var _hole_aim := Vector2.ZERO
var _hole_aim_t := 0.0
var _shield_up := false
var _shield_held := false  # its key was down last time we looked
var _shield_dir := Vector2.RIGHT
var _shield_rest_t := 0.0
var _shield_broken_t := 0.0
var _attack_buffer_t := 0.0
var _attack_t := 0.0
var _attack_dir := Vector2.RIGHT
var _attack_hit_ids: Array[int] = []
var _attack_connected := false
var _slash_t := 0.0
var _grapple_hook := false  # arriving at the grapple target means hanging there (hook, or two arms)
var _grapple_target := Vector2.ZERO
var _grapple_t := 0.0
var _pull_from := Vector2.ZERO  # our speed when the pull began
var _pull_t := 0.0
var _invuln_t := 0.0
var _stun_t := 0.0
var _frozen_t := 0.0
var _shove := Vector2.ZERO  # see shove()
var _safe_pos := Vector2.ZERO
var _safe_check_t := 0.0
var _firm_query := PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.ZERO, LAYER_WORLD | LAYER_ONEWAY | LAYER_SLICK)
var _was_on_floor := false
var spared := false  ## with no health left you're knocked out instead of dying. Whoever set this decides what happens then
var _catcher: Node2D  # who has us in its grip, see catch_by()
var _struggled := 0
var _fling_to := Vector2.INF
var _fling_damage := 0
var _cut_hint := Label.new()  # which key gets us loose
var watch := Vector2.INF  ## something else to keep in view: the camera stays halfway between it and us
var in_scene := false:  ## a cutscene is on (see Level.play_scene): no key does anything and nothing hurts us, but we still fall, land and finish what we were doing. The camera only looks at `watch`
	set(value):
		in_scene = value
		_jump_buffer_t = 0.0
		_attack_buffer_t = 0.0
		for arm in _arms:
			arm.buffer_t = 0.0
var _shake := 0.0
var _ink_texture: Texture2D
var _ink_ramp: Gradient
var _ink_trail: CPUParticles2D

@onready var visual: Node2D = $Visual
@onready var eye: Node2D = $Visual/Eye
@onready var slash: Polygon2D = $Slash
@onready var tentacle_line: Line2D = $Tentacle
@onready var shield: Node2D = $Shield
@onready var marker: TargetMarker = $TargetMarker
@onready var camera: Camera2D = $Camera2D
@onready var body_size: Vector2 = (($CollisionShape2D as CollisionShape2D).shape as RectangleShape2D).size


func _ready() -> void:
	collision_layer = LAYER_PLAYER
	add_to_group("player")
	collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_SLICK
	_gravity = 2.0 * jump_height / (jump_time_to_apex * jump_time_to_apex)
	_jump_velocity = _launch_speed_for_height(jump_height, jump_push_time)
	_pogo_velocity = _launch_speed_for_height(pogo_height)
	_setup_queries()
	_update_max_health()
	health = max_health
	ink = max_ink
	Game.unlocks_changed.connect(_update_max_health)
	Game.eat_threshold = attack_damage * eat_threshold_mult
	_safe_pos = global_position
	slash.visible = false
	_setup_ink()
	_lead_query.shape = _lead_shape
	_lead_query.collision_mask = LAYER_WORLD | LAYER_SLICK
	_room_query.shape = _room_shape
	_room_query.collision_mask = LAYER_WORLD | LAYER_SLICK
	_room_ray.collision_mask = LAYER_WORLD | LAYER_SLICK
	_setup_arms()
	_apply_loadout()
	_setup_cut_hint()
	Game.loadout_changed.connect(_apply_loadout)
	Game.unlocks_changed.connect(_apply_loadout)


func _setup_cut_hint() -> void:
	_cut_hint.position = Vector2(-40, -62)
	_cut_hint.size = Vector2(80, 26)
	_cut_hint.pivot_offset = _cut_hint.size * 0.5
	_cut_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cut_hint.add_theme_font_size_override("font_size", 20)
	_cut_hint.add_theme_constant_override("outline_size", 6)
	_cut_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_cut_hint.visible = false
	_cut_hint.z_index = 5
	add_child(_cut_hint)
	var beat := _cut_hint.create_tween().set_loops()
	beat.tween_property(_cut_hint, "scale", Vector2.ONE * 1.35, 0.1)
	beat.tween_property(_cut_hint, "scale", Vector2.ONE, 0.1)


func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	if _turned != Vector2.ZERO and Vector2(_key_x(), _key_y()).dot(_turned) <= 0.0:
		_turned = Vector2.ZERO
	if _tapped("jump"):
		_jump_buffer_t = jump_buffer_time
		_float_blocked = false
	# Input queue: remember a slash/tentacle press for a few frames
	for arm in _arms:
		if _tapped(arm.action):
			match arm.tool:
				Tools.SLASH:
					_attack_buffer_t = action_buffer_time
				Tools.NONE:
					_press_arm(arm)
	_update_shield()
	_look_for_holes()
	if _tapped("move_up"):
		if _hole_near != null:
			_enter_hole(_hole_near)
		else:
			_try_shut_hole()

	_floating = false
	match state:
		State.NORMAL:
			_state_normal(delta)
		State.CLING:
			_state_cling()
		State.CEILING:
			_state_ceiling()
		State.LEAN:
			_state_lean(delta)
		State.SPAN:
			_state_span(delta)
		State.CORNER:
			_state_corner(delta)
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
		State.IN_HOLE:
			_state_in_hole(delta)
		State.HURT:
			_state_hurt(delta)
		State.FROZEN:
			_state_frozen(delta)
		State.CAUGHT:
			_state_caught(delta)
		State.DOWN:
			_state_down(delta)

	var pre_move_velocity := velocity
	move_and_slide()
	_corner_forgiveness(pre_move_velocity)
	_be_shoved(delta)
	_apply_leash()
	_after_move(delta)
	_update_attack(delta)
	_update_tentacles(delta)
	_update_marker()
	_update_visuals(delta)
	var busy := busy_arms()
	if busy != _arms_shown:
		_arms_shown = busy
		arms_changed.emit(busy)
	for arm in _arms:
		var thing := grabbed_by(arm.index)
		var carried := thing != null and arm.state == Tentacle.HOLD and _is_carried(thing)
		var id := thing.get_instance_id() if thing != null else 0
		if id != arm.shown_id or carried != arm.shown_carried:
			arm.shown_id = id
			arm.shown_carried = carried
			arm_grab_changed.emit(arm.index, thing, carried)


# ---------------------------------------------------------------- states

func _state_normal(delta: float) -> void:
	var on_floor := is_on_floor()
	var ix := _input_x()
	var iy := _input_y()
	var can_cling := Game.has(Abilities.WALL_CLING)
	var slick_floor := on_floor and _grips.is_empty() and _on_slick_floor()
	if on_floor:
		_coyote_t = coyote_time
		_can_air_dash = true

	# Horizontal movement, with water resistance (slippery on slick tops)
	if _control_lock_t <= 0.0:
		var top := run_speed * _grip_speed
		var target := ix * top * _holder_speed_mult()
		if ix != 0 and not _is_eating() and absf(velocity.x) > top and (velocity.x > 0.0) == (ix > 0):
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
			velocity.x = lerpf(velocity.x, target, 1.0 - exp(-response * delta))
	if ix != 0 and _attack_t <= 0.0 and not _shield_up:  # behind the shield you back away without turning
		facing = ix

	if on_floor and _jump_buffer_t <= 0.0 and can_cling:
		# Down at the edge of a ledge: your planted tentacles carry you round onto its side
		if iy <= 0:
			_down_spent = false
		elif not _down_spent and not _grips.is_empty():
			if ix != 0 and _try_corner(Vector2.DOWN, Vector2(ix, 0), 2.0):
				return
			if ix == 0 and (_try_corner(Vector2.DOWN, Vector2(facing, 0), 16.0) or _try_corner(Vector2.DOWN, Vector2(-facing, 0), 16.0)):
				return
		# Walk straight onto a wall
		if ix != 0 and is_on_wall() and _touching_wall(ix):
			_enter_cling(ix)
			return
	# Tentacles planted on the ground: hold up to rise off it on them
	if on_floor and iy < 0 and not _grips.is_empty() and _jump_buffer_t <= 0.0:
		_start_lean(Vector2.UP)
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
	if _can_cut_jump and not _pressed("jump") and velocity.y < 0.0:
		_can_cut_jump = false
		_push_t = 0.0
		_cut_t = jump_cut_time
		_cut_vy = velocity.y
	_ease_jump_cut(delta)
	if not _push_off(delta):
		_apply_gravity(delta)
	# Float: hold jump while falling to sink slowly, for as long as you like
	if on_floor:
		_float_blocked = false
	if not on_floor and velocity.y > float_fall_speed and _pressed("jump") and Game.has(Abilities.FLOAT) and not _float_blocked:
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
		velocity.y = -climb_up_speed * _grip_speed
	elif climb > 0:
		velocity.y = climb_down_speed * _grip_speed
	else:
		velocity.y = 0.0
	if _is_eating():
		velocity.y *= eat_move_mult

	if _jump_buffer_t > 0.0:
		# Wall jump: leap away from the wall
		_jump_buffer_t = 0.0
		state = State.NORMAL
		velocity.x = -_wall_dir * wall_jump_push * _eat_jump_mult()
		_start_push(_jump_velocity * wall_jump_lift * _eat_jump_mult())
		_wall_lock_t = wall_jump_lock
		_can_cut_jump = true
		return
	if _tapped("dash") and _try_dash():
		return
	if _try_heal():
		return
	if _attack_buffer_t > 0.0:
		_try_attack()
	_try_tentacles()

	if ix == -_wall_dir and _detach_block_t <= 0.0:
		if not _grips.is_empty():
			_start_lean(Vector2(-_wall_dir, 0))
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
	if climb != 0 and not _grips.is_empty() and _try_corner(Vector2(_wall_dir, 0), Vector2(0, climb), 2.0):
		return
	if not _touching_wall(_wall_dir):
		if not _grips.is_empty() and _surface_kind(Vector2(_wall_dir * 2.0, 0.0)) == 2:
			_start_lean(Vector2(-_wall_dir, 0))
			return
		state = State.NORMAL
		if climb < 0:
			# Climbed past the top of the wall: hop up onto the ledge
			velocity = Vector2(_wall_dir * 120.0, -ledge_pop_velocity)
			_control_lock_t = 0.15


func _state_ceiling() -> void:
	var ix := _input_x()
	var iy := _input_y()
	velocity = Vector2(ix * ceiling_speed * _grip_speed * (eat_move_mult if _is_eating() else 1.0), -10.0)  # press gently into the ceiling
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
	if _attack_buffer_t > 0.0:
		_try_attack()
	_try_tentacles()

	if iy > 0 and not _grips.is_empty():
		_start_lean(Vector2.DOWN)
		return
	# Inner corner: crawl into a wall
	if ix != 0 and _touching_wall(ix):
		_enter_cling(ix)
		return
	if ix != 0 and not _grips.is_empty() and _try_corner(Vector2.UP, Vector2(ix, 0), 2.0):
		return
	if not _touching_ceiling():
		if not _grips.is_empty() and _surface_kind(Vector2(0.0, -2.0)) == 2:
			_start_lean(Vector2.DOWN)
			return
		state = State.NORMAL


func _start_lean(away: Vector2) -> void:
	state = State.LEAN
	_lean_home = global_position
	_lean_away = away
	_lean_walk = Vector2.ZERO
	_lean_turn_t = 0.0
	if away.x != 0.0:
		facing = int(away.x)


## Leaning out from a wall, ceiling or the ground with a tentacle still planted on it. Hold
## away from it to move out (up/down or left/right too), as far as lean_reach; let
## go and it draws you back in. Everything works while you're out here.
## Slick surfaces have no hold for your body, so there you always dangle like this,
## and on one arm you can't climb.
func _state_lean(delta: float) -> void:
	if _grips.is_empty():
		state = State.NORMAL
		return
	var ix := _input_x()
	var iy := _input_y()
	if ix != 0 and _attack_t <= 0.0 and not _shield_up:
		facing = ix
	_can_air_dash = true
	var turning := _lean_turn_t > 0.0
	if turning:
		_lean_turn_t -= delta
		if absf((global_position - _lean_home).dot(_lean_away.orthogonal())) < 9.0:
			_lean_turn_t = 0.0
	elif _surface_below(-_lean_away, Vector2.ZERO).is_finite():
		_lean_slick = _below_slick
	var weak := _lean_slick and _grips.size() < 2 and _lean_away.x != 0.0  # one arm on a slick wall

	if _jump_buffer_t > 0.0:
		_jump_buffer_t = 0.0
		_end_grips()
		state = State.NORMAL
		if _lean_away == Vector2.DOWN:
			velocity = Vector2(ix * run_speed * 0.5, 60.0)  # off a ceiling: just drop, like letting go of it
		elif _lean_away == Vector2.UP:
			velocity.x = ix * run_speed
			_start_push(_jump_velocity * _eat_jump_mult())
			_can_cut_jump = true
		else:
			velocity.x = _lean_away.x * wall_jump_push * _eat_jump_mult()
			_start_push(_jump_velocity * wall_jump_lift * _eat_jump_mult() * (SLICK_JUMP if weak else 1.0))
			_wall_lock_t = wall_jump_lock
			_can_cut_jump = true
		return
	if _tapped("dash") and _try_dash():
		return
	if _attack_buffer_t > 0.0:
		_try_attack()
	_try_tentacles()

	var out := Vector2(ix, iy).limit_length(1.0) * lean_reach
	if turning:
		_lean_walk = Vector2.ZERO
		out = _lean_away * maxf(Vector2(ix, iy).dot(_lean_away) * lean_reach, 16.0)  # wide enough to clear the corner
	elif _grips.size() >= 2:
		# Enough arms to walk on: along the surface you keep going
		var along := _lean_away.orthogonal().abs()
		_walk_leaning(along * Vector2(ix, iy).dot(along), delta)
		if state != State.LEAN:
			return
		out = _lean_away * maxf(Vector2(ix, iy).dot(_lean_away), 0.0) * _lean_room(along * signf(Vector2(ix, iy).dot(along)))
	var into := minf(out.dot(_lean_away), 0.0)
	out -= _lean_away * into  # pressing toward the surface just brings you back
	if weak:
		out.y = maxf(out.y, 0.0)
	var rest := _lean_away * (SLICK_REST if _lean_slick and _lean_away != Vector2.UP else 0.0)
	var speed := lean_speed * (eat_move_mult if _is_eating() else 1.0)
	var want := ((_lean_home + (rest if out.dot(_lean_away) < SLICK_REST else Vector2.ZERO) + out - global_position) * 9.0).limit_length(speed) + _lean_walk
	velocity = velocity.lerp(want, 1.0 - exp(-13.0 * delta))  # springy

	if out.dot(_lean_away) > 0.0 or _lean_slick and _lean_away != Vector2.UP:
		return
	if _lean_away == Vector2.DOWN:
		if _touching_ceiling():
			_enter_ceiling()
	elif _lean_away == Vector2.UP:
		if _surface_kind(Vector2(0.0, 2.0)) != 0:
			state = State.NORMAL
	elif _touching_wall(-int(_lean_away.x)):
		_enter_cling(-int(_lean_away.x))


## Moves the spot we're leaning out from along the surface, up and down its steps
## and over gaps the arms can reach across. Stops where it ends.
func _walk_leaning(dir: Vector2, delta: float) -> void:
	var speed := run_speed
	if _lean_away.x != 0.0:
		speed = climb_up_speed if dir.y < 0.0 else climb_down_speed
	elif _lean_away == Vector2.DOWN:
		speed = ceiling_speed
	speed *= (1.0 if _lean_slick else _grip_speed) * _holder_speed_mult()  # slick: it takes two arms just to move
	_lean_walk = Vector2.ZERO
	var along := _lean_away.orthogonal().abs()
	var surface := -_lean_away
	var next := global_position.dot(along) + dir.dot(along) * speed * delta
	var under := _surface_below(surface, along * (next - global_position.dot(along)))
	if not under.is_finite():
		if _input_x() * _lean_away.x < 0.0 and _surface_below(surface, Vector2(0.0, LEAN_OVERHANG + 8.0)).is_finite():
			# At the top of a wall, pushing toward the ledge
			if not _try_corner_leaning(Vector2.UP):
				_hop_onto_ledge()
			return
		if dir == Vector2.ZERO:
			return
		for ahead: float in [32.0, 64.0, 96.0]:
			if _surface_below(surface, dir * ahead).is_finite():
				_lean_walk = dir * speed  # across a gap
				break
		if _lean_walk == Vector2.ZERO and _try_corner_leaning(dir):
			return
		if _lean_walk == Vector2.ZERO and _surface_below(surface, -dir * LEAN_OVERHANG).is_finite():
			_lean_walk = dir * speed  # out over the edge a little
		if _lean_walk != Vector2.ZERO:
			_lean_home += along * (next - _lean_home.dot(along))
		elif dir.y < 0.0 and _input_x() * _lean_away.x <= 0.0:
			_hop_onto_ledge()  # climbed past the top
		return
	_lean_walk = dir * speed
	var depth := under.dot(_lean_away) + absf(_lean_away.dot(body_size * 0.5))
	if dir != Vector2.ZERO:
		_lean_home = along * next + _lean_away * depth
	else:
		_lean_home += _lean_away * (depth - _lean_home.dot(_lean_away))


func _hop_onto_ledge() -> void:
	state = State.NORMAL
	velocity = Vector2(-_lean_away.x * 190.0, -ledge_pop_velocity)
	_control_lock_t = 0.2


## How far out there's room for us just ahead: ducks under (or in past) things.
func _lean_room(dir: Vector2) -> float:
	var along := _lean_away.orthogonal().abs()
	var base := along * global_position.dot(along) + _lean_away * _lean_home.dot(_lean_away) + dir * 16.0
	for part: float in [1.0, 0.8, 0.6, 0.4, 0.2]:
		if _free_at(base + _lean_away * lean_reach * part):
			return lean_reach * part
	return lean_reach  # something solid the whole way: no use ducking


## The surface next to us where a tentacle could hold on, `offset` along from us,
## or Vector2.INF if there is none (spikes don't count).
func _surface_below(surface: Vector2, offset: Vector2) -> Vector2:
	_foot_ray.collision_mask = LAYER_WORLD | LAYER_SLICK | (LAYER_ONEWAY if surface == Vector2.DOWN else 0)
	_foot_ray.from = global_position + offset
	var reach := span_reach + 20.0 if state == State.SPAN else lean_reach + absf(surface.dot(body_size * 0.5)) + 44.0
	_foot_ray.to = _foot_ray.from + surface * reach
	var hit := get_world_2d().direct_space_state.intersect_ray(_foot_ray)
	if hit.is_empty() or hit["normal"] == Vector2.ZERO:
		return Vector2.INF
	_spike_query.position = hit["position"] - surface * 6.0
	if not get_world_2d().direct_space_state.intersect_point(_spike_query, 1).is_empty():
		return Vector2.INF
	var body := hit["collider"] as CollisionObject2D
	_below_slick = body != null and (body.collision_layer & LAYER_SLICK) != 0
	return hit["position"]


## Can an arm hitting a surface with this normal hold us between it and an
## opposite one we already have hold of?
func _can_span(normal: Vector2) -> bool:
	if not Game.has(Abilities.WALL_CLING):
		return false
	if state == State.SPAN:
		return absf(normal.dot(_span_axis)) > 0.7
	return _arms_toward(normal).size() > 0


## Arms that have hold of the surface on this side of us.
func _arms_toward(side: Vector2) -> Array[Arm]:
	var out: Array[Arm] = []
	for arm in _arms:
		var holding := arm in _grips or (arm.grappling and not arm.on_hook and arm.state == Tentacle.ATTACHED)
		if holding and arm.surface.dot(side) > 0.7:
			out.append(arm)
	return out


## Got hold of a second surface, opposite the first: hang between them.
func _start_span(arm: Arm, point: Vector2, normal: Vector2) -> void:
	if state != State.SPAN:
		_span_axis = Vector2.RIGHT if absf(normal.x) > 0.7 else Vector2.DOWN
	for a: Arm in _arms_toward(-_span_axis) + _arms_toward(_span_axis):
		a.grappling = false
		if a not in _grips:
			_grips.append(a)
			a.normal = -a.surface
			a.foot_to = a.anchor
			a.foot_t = 1.0
	arm.state = Tentacle.ATTACHED
	arm.on_hook = false
	arm.grappling = false
	arm.surface = -normal
	arm.normal = normal
	arm.anchor = point
	arm.foot_to = point
	arm.foot_t = 1.0
	_grips.append(arm)
	if state == State.SPAN:
		return
	for a: Arm in _grips.duplicate():
		if absf(a.surface.dot(_span_axis)) < 0.7:
			_unplant(a)  # was on something else
	state = State.SPAN
	_span_phase = 0.0
	_can_cut_jump = false
	_push_t = 0.0
	_find_span_surfaces()


## Looks for both surfaces next to us; false for a side means it ended.
func _find_span_surfaces() -> Array[bool]:
	var found: Array[bool] = [false, false]
	var along := _span_axis.orthogonal().abs()
	# (Ceilings and floors: the arms reach over small gaps too.)
	var spots: Array[float] = [0.0, 14.0, -14.0]
	if _span_axis == Vector2.DOWN:
		spots.append_array([45.0, -45.0])
	for i in 2:
		for offset in spots:
			var at := _surface_below(_span_axis * (-1.0 if i == 0 else 1.0), along * offset)
			if at.is_finite():
				found[i] = true
				if i == 0:
					_span_lo = at.dot(_span_axis)
				else:
					_span_hi = at.dot(_span_axis)
				break
	return found


## Strung between two walls, or ceiling and floor, with an arm on each. Up/down
## (between ceiling and floor: left/right) moves along them, arm over arm,
## swinging from side to side; the other two keys move over toward either one.
## Let go with one side and the other pulls you to its surface.
func _state_span(delta: float) -> void:
	var ix := _input_x()
	var iy := _input_y()
	var walls := _span_axis == Vector2.RIGHT
	var along := _span_axis.orthogonal().abs()
	var move := float(iy if walls else ix)
	var toward := float(ix if walls else iy)
	var found := _find_span_surfaces()
	for i in 2:
		if not found[i]:
			for arm in _arms_toward(_span_axis * (-1.0 if i == 0 else 1.0)):
				_unplant(arm)
	var lo := _arms_toward(-_span_axis).size() > 0
	var hi := _arms_toward(_span_axis).size() > 0
	var half := absf(_span_axis.dot(body_size * 0.5))
	if not lo and not hi:
		state = State.NORMAL
		if walls and not found[0] and not found[1] and iy < 0:
			velocity.y = -ledge_pop_velocity  # out of the top
		return
	if lo != hi:
		var side := -1.0 if lo else 1.0
		_start_lean(-_span_axis * side)
		_lean_home = along * global_position.dot(along) + _span_axis * ((_span_lo if lo else _span_hi) - side * half)
		return
	if ix != 0 and _attack_t <= 0.0 and not _shield_up:
		facing = ix
	_can_air_dash = true

	if _jump_buffer_t > 0.0:
		_jump_buffer_t = 0.0
		_end_grips()
		state = State.NORMAL
		velocity.x = ix * run_speed
		_start_push(_jump_velocity * wall_jump_lift * _eat_jump_mult())
		_can_cut_jump = true
		return
	if _tapped("dash") and _try_dash():
		return
	if _attack_buffer_t > 0.0:
		_try_attack()
	_try_tentacles()
	if state != State.SPAN:
		return
	if walls and iy > 0 and is_on_floor():
		state = State.NORMAL
		return

	var speed := run_speed
	if walls:
		speed = climb_up_speed if iy < 0 else climb_down_speed
	speed *= _holder_speed_mult()  # no bonus for planted arms: it takes two just to hang here
	var pace := move * speed
	if move != 0.0:
		# Each arm in turn hauls us along and over to its side
		_span_phase += TAU * speed * delta / _span_stride(speed)
		pace *= 1.0 + 0.3 * cos(_span_phase * 2.0)
	pace = lerpf(velocity.dot(along), pace, 1.0 - exp(-18.0 * delta))
	var room := maxf((_span_hi - _span_lo) * 0.5 - half - 2.0, 0.0)
	var sway := sin(_span_phase) * minf(span_sway, room) if move != 0.0 else 0.0
	var want := clampf((_span_lo + _span_hi) * 0.5 + toward * room * 0.7 + sway, _span_lo + half, maxf(_span_hi - half, _span_lo + half))
	velocity = along * pace + _span_axis * clampf((want - global_position.dot(_span_axis)) * 16.0, -320.0, 320.0)


## Distance covered in one full swing, there and back: longer when you're fast.
func _span_stride(speed: float) -> float:
	return 70.0 + speed * 0.18


## The arms on both surfaces: one side reaches ahead while the other holds.
func _update_span_feet(delta: float) -> void:
	var along := _span_axis.orthogonal().abs()
	var speed := velocity.dot(along)
	var heading := signf(speed) if absf(speed) > 30.0 else 0.0
	var stride := _span_stride(absf(speed))
	for side: float in [-1.0, 1.0]:
		var arms := _arms_toward(_span_axis * side)
		for i in arms.size():
			var arm := arms[i]
			var at := (arm.foot_to - global_position).dot(along)
			var turn := fposmod(_span_phase + (0.0 if side > 0.0 else PI) - i * 0.9, TAU) < PI * 0.5
			var rest := -8.0 + 18.0 * i
			var step := absf(at) > stride * 0.75
			if heading == 0.0:
				step = step or absf(at - rest) > 14.0
			else:
				step = step or (turn and at * heading < stride * 0.1)
				rest = heading * stride * 0.5
			if step and arm.foot_t >= 1.0:
				_step_to(arm, _span_axis * side, along * rest)
			arm.move_foot(delta / 0.11, 12.0)


## The surface we're on (toward `surface`) ends in an outside corner within `ahead`
## in direction `dir`? Where it is, and where we'd be on the next side. `level` is
## how far away along `surface` the surface lies. Empty if there's no way round.
func _find_corner(surface: Vector2, dir: Vector2, level: float, ahead: float) -> Dictionary:
	var here := dir * global_position.dot(dir)
	_foot_ray.collision_mask = LAYER_WORLD | LAYER_SLICK
	_foot_ray.hit_from_inside = true  # (starting inside the ground means no corner yet)
	_foot_ray.from = here + dir * (ahead + 1.0) + surface * (level + 6.0)
	_foot_ray.to = _foot_ray.from - dir * (ahead + 70.0)
	var hit := get_world_2d().direct_space_state.intersect_ray(_foot_ray)
	_foot_ray.hit_from_inside = false
	if hit.is_empty() or dir.dot(hit["normal"]) < 0.7:
		return {}
	var edge: float = (hit["position"] as Vector2).dot(dir)
	var to := dir * (edge + absf(dir.dot(body_size * 0.5)) + 0.6) + surface * (level + 14.0)
	if not _free_at(to) or _hazard_nearby(to):
		return {}
	var body := hit["collider"] as CollisionObject2D
	return {"at": dir * edge + surface * level, "to": to, "slick": body != null and (body.collision_layer & LAYER_SLICK) != 0}


## Tentacles carry us round the corner onto the next side, if there's one here.
func _try_corner(surface: Vector2, dir: Vector2, ahead: float) -> bool:
	var level := global_position.dot(surface) + absf(surface.dot(body_size * 0.5))
	var corner := _find_corner(surface, dir, level, ahead)
	if corner.is_empty():
		return false
	var out := dir * absf(dir.dot(body_size * 0.5)) - surface * absf(surface.dot(body_size * 0.5))
	_corner_from = global_position
	_corner_to = corner["to"]
	_corner_away = dir
	_corner_slick = corner["slick"]
	# Swings out far enough to clear the corner on the way
	var middle: Vector2 = corner["at"] + out + (dir - surface) * 7.0
	_corner_via = middle * 2.0 - (_corner_from + _corner_to) * 0.5
	var speed := clampf(absf(velocity.dot(dir)), 150.0, 420.0)
	_corner_time = (_corner_from.distance_to(middle) + middle.distance_to(_corner_to)) / speed
	_corner_t = 0.0
	_can_cut_jump = false
	_push_t = 0.0
	_turned = dir
	state = State.CORNER
	_turn_feet(corner["at"], surface, dir)
	return true


func _state_corner(delta: float) -> void:
	_can_air_dash = true
	if _grips.is_empty():
		state = State.NORMAL
		return
	if _tapped("dash") and _try_dash():
		return
	_corner_t = minf(_corner_t + delta / _corner_time, 1.0)
	var a := _corner_from.lerp(_corner_via, _corner_t)
	var b := _corner_via.lerp(_corner_to, _corner_t)
	velocity = ((a.lerp(b, _corner_t) - global_position) / delta).limit_length(700.0)
	if _corner_t < 1.0 or global_position.distance_to(_corner_to) > 6.0 and _corner_time > 0.0:
		if _corner_t >= 1.0:
			_corner_time -= delta  # something's in the way: don't wait forever
		return
	velocity = Vector2.ZERO
	global_position = _corner_to if _free_at(_corner_to) and global_position.distance_to(_corner_to) < 6.0 else global_position
	if _corner_slick and _corner_away != Vector2.UP:
		_start_lean(_corner_away)
	elif _corner_away == Vector2.UP:
		state = State.NORMAL
	elif _corner_away == Vector2.DOWN:
		_enter_ceiling()
	else:
		_enter_cling(-int(_corner_away.x))


## The same while leaning out on two arms or more: we're further out, so it's
## enough to lean from the next side instead.
func _try_corner_leaning(dir: Vector2) -> bool:
	var surface := -_lean_away
	var corner := _find_corner(surface, dir, _lean_home.dot(surface) + absf(surface.dot(body_size * 0.5)), 2.0)
	if corner.is_empty():
		return false
	for down: float in [0.0, 40.0, 80.0]:
		if _hazard_nearby(corner["to"] + dir * lean_reach * 0.5 + surface * down):
			return false  # not into a spike pit
	var holding_away := Vector2(_input_x(), _input_y()).dot(_lean_away) > 0.0
	_turned = _lean_away if holding_away else dir
	_lean_away = dir
	_lean_home = corner["to"]
	_lean_slick = corner["slick"]
	_lean_walk = Vector2.ZERO
	_lean_turn_t = 0.7
	_turn_feet(corner["at"], surface, dir)
	return true


## One arm after the other reaches round the corner.
func _turn_feet(at: Vector2, surface: Vector2, dir: Vector2) -> void:
	for i in _grips.size():
		var arm := _grips[i]
		arm.surface = -dir
		arm.normal = dir
		arm.foot_from = arm.anchor
		arm.foot_to = at + surface * (8.0 + 7.0 * i)
		arm.foot_t = -0.4 * i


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
	_pull_t += delta
	var to_target := _grapple_target - global_position
	var dir := to_target.normalized()

	if _jump_buffer_t > 0.0:
		# Jump out of a grapple
		_jump_buffer_t = 0.0
		_release_grapple()
		velocity.x *= 0.7
		_start_push(_jump_velocity * hook_jump_lift * _eat_jump_mult())
		_can_cut_jump = true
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
			velocity = _pull(dir)
		return

	var arrived := to_target.length() < 4.0
	if _grapple_t > 0.02:
		for i in get_slide_collision_count():
			if get_slide_collision(i).get_normal().dot(dir) < -0.5:
				arrived = true
	if arrived or _grapple_t >= grapple_max_time:
		_grapple_arrive()
		return
	velocity = _pull(dir)


## Builds up from the speed we had, so a pull curves into its direction instead
## of snapping to it.
func _pull(dir: Vector2) -> Vector2:
	var t := clampf(_pull_t / maxf(grapple_ramp, 0.001), 0.0, 1.0)
	return (_pull_from * 0.6).lerp(dir * grapple_speed, 1.0 - (1.0 - t) * (1.0 - t))


## Dangling from a hook, or strung between two grapple points. Jump to launch
## off, tap down to let go. A free arm's key lashes it out too (hook on and you
## hang between both); a hooked arm's key makes it let go, so you can go hand
## over hand.
func _state_hang(delta: float) -> void:
	var ix := _input_x()
	if ix != 0:
		facing = ix
	velocity = (_grapple_target - global_position) / delta * 0.3  # hold position
	_can_air_dash = true

	if _jump_buffer_t > 0.0:
		_jump_buffer_t = 0.0
		_release_grapple()
		velocity.x = ix * run_speed * _holder_speed_mult()
		_start_push(_jump_velocity * hook_jump_lift * _eat_jump_mult())
		_can_cut_jump = true
		return
	if _tapped("move_down"):
		_release_grapple()
		velocity = Vector2.ZERO
		return
	if _tapped("dash") and _try_dash():
		_cancel_tentacles()
		return
	for arm in _arms:
		if arm.buffer_t <= 0.0 or _is_eating():
			continue
		_try_tentacle(arm)
		return
	if _attack_buffer_t > 0.0:
		_try_attack()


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
	if not _pressed("heal") or health >= max_health or _shield_up or _is_eating():
		return false
	if _attack_t > 0.0 or _arms.any(func(a: Arm) -> bool: return a not in _grips and a.state not in [Tentacle.IDLE, Tentacle.RETRACT, Tentacle.HOLD]):
		return false
	if ink < heal_ink_cost:
		if _tapped("heal"):
			ink_denied.emit()
		return false
	_heal_return = state
	state = State.HEALING
	_heal_t = 0.0
	return true


## Hanging on to a large/huge enemy. Every bare arm you add slows it more; with
## enough of them a large one can be picked up, and a huge one is stunned. Press
## an arm that's on it to take it off. Jump, or take the last one off, to push
## off for some height.
func _state_latch(delta: float) -> void:
	if not is_instance_valid(_latch_target) or _latch_target.is_queued_for_deletion() or _latch_arms.is_empty():
		_end_latch(false)
		return
	if _latch_target.has_method("can_hang_on") and not _latch_target.call("can_hang_on"):
		_end_latch(false)
		return
	_latch_t += delta
	_pull_t += delta
	var e := _latch_target
	var half: Vector2 = e.call("half_size")
	var side := 1.0 if global_position.x >= e.global_position.x else -1.0
	facing = -int(side)  # face the enemy so slashes land
	var rel_y := clampf(global_position.y - e.global_position.y, -half.y, half.y)
	var stretch := 16.0 * sqrt(clampf(_latch_pull_t / pull_free_time, 0.0, 1.0))  # leaning away before you come loose
	var target := e.global_position + Vector2(side * (half.x + body_size.x * 0.5 + 2.0 + stretch), rel_y)
	for i in _latch_arms.size():
		# Fan the arms out over its body
		_latch_arms[i].anchor = e.global_position + Vector2(0.0, (i - (_latch_arms.size() - 1) * 0.5) * 14.0)
	var to := target - global_position
	if not _latch_arrived:
		if to.length() < 8.0 or _latch_t > grapple_max_time:
			_latch_arrived = true
			if e.has_method("latched_on"):
				e.call("latched_on", self)
				if state != State.LATCH:
					return  # that was a mistake
		velocity = _pull(to.normalized()) if to.length() > grapple_speed * delta else to / delta
	else:
		var enemy_velocity: Vector2 = e.get("velocity") if "velocity" in e else Vector2.ZERO
		velocity = to / delta * 0.5 + enemy_velocity
		if e is EelSegment and to.length() > tentacle_range * 0.6:
			_end_latch(false)  # scraped off by a wall or a block
			return
	_can_air_dash = true

	for arm in _arms:
		if arm.buffer_t <= 0.0:
			continue
		if arm in _latch_arms:
			arm.buffer_t = 0.0
			_latch_arms.erase(arm)
			_free_arm(arm)
			e.call("set_arms", _latch_arms.size())
		elif arm.state == Tentacle.IDLE and arm.cd <= 0.0 and not e.call("is_pinned"):
			arm.buffer_t = 0.0
			_add_latch_arm(arm)
			if e.call("is_pinned") and e.call("can_be_carried"):
				_carry_latched()
				return
	# Walk away from it and you let go
	_latch_pull_t = _latch_pull_t + delta if _latch_arrived and _input_x() == int(side) else 0.0
	if _latch_pull_t > pull_free_time:
		_end_latch(false)
		velocity = Vector2(side * run_speed, 0.0)
		return
	if _jump_buffer_t > 0.0 or _latch_arms.is_empty() or _latch_t > latch_max_time:
		_jump_buffer_t = 0.0
		_end_latch(true)
		return
	if _tapped("dash"):
		_end_latch(false)
		_try_dash()
		return
	if _attack_buffer_t > 0.0:
		_try_attack()


func _start_latch(arm: Arm, enemy: Node2D) -> void:
	_end_grips()  # planted arms can't stay while this one hauls you off
	if _grapple_arms().size() > 0:
		_release_grapple()
	_latch_target = enemy
	_latch_pull_t = 0.0
	_latch_arrived = false
	_pull_from = velocity
	_pull_t = 0.0
	_latch_arms.clear()
	_grapple_target = enemy.global_position
	state = State.LATCH
	_can_cut_jump = false
	enemy.call("stagger", latch_stagger_time)  # only LARGE ones get dazed
	if enemy.get("weight") == Crawler.Weight.HUGE:
		if not (enemy as Crawler).is_wary():
			_invuln_t = maxf(_invuln_t, latch_iframes)
	_add_latch_arm(arm)


func _add_latch_arm(arm: Arm) -> void:
	arm.state = Tentacle.ATTACHED
	arm.anchor = _latch_target.global_position
	_latch_arms.append(arm)
	_latch_target.call("set_arms", _latch_arms.size())
	_latch_t = 0.0  # a fresh grip
	Game.hit_stop(0.05)
	shake(3.0)


## Enough arms on a large enemy: from hanging on to it to carrying it.
func _carry_latched() -> void:
	var enemy := _latch_target
	var arms := _latch_arms.duplicate()
	_latch_target = null
	_latch_arms.clear()
	state = State.NORMAL
	for arm: Arm in arms:
		_attach(arm, enemy)
	enemy.call("grab")


## Let go of a large/huge enemy; `push` kicks you off it for some height.
func _end_latch(push: bool) -> void:
	var away := float(-facing)
	if is_instance_valid(_latch_target):
		away = 1.0 if global_position.x >= _latch_target.global_position.x else -1.0
		_latch_target.call("set_arms", 0)
	_latch_target = null
	state = State.NORMAL
	for arm in _latch_arms:
		_free_arm(arm)
	_latch_arms.clear()
	if push:
		velocity = Vector2(away * push_off_velocity.x, -push_off_velocity.y)
		facing = int(away)
		_control_lock_t = 0.12
		_squash(Vector2(0.75, 1.25))


## Chewing on an enemy right now (not a snack: those go down in one gulp).
func _is_eating() -> bool:
	for arm in _arms:
		if arm.state == Tentacle.HOLD and arm.eat_t > 0.0 and is_instance_valid(arm.held):
			return true
	return false


func _eat_jump_mult() -> float:
	return eat_jump_mult if _is_eating() else 1.0


## Heavy things you're holding slow you down (two heavy things, even more), and
## so does the shield. Chewing slows you more than any of them, whatever the meal
## weighs.
func _holder_speed_mult() -> float:
	if _is_eating():
		return eat_move_mult
	var mult := shield_move_mult if _shield_up else 1.0
	for held in _carried():
		var m: Variant = held.get("holder_speed_mult")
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
	var cutter := Game.loadout.find(Tools.SLASH)
	_cut_hint.text = Settings.keys_text(ARM_ACTIONS[cutter] if cutter >= 0 and cutter < ARM_ACTIONS.size() else &"jump").get_slice("/", 0)
	return true


## Nothing hurts us for a moment.
func make_safe(seconds: float) -> void:
	_invuln_t = maxf(_invuln_t, seconds)


func is_caught() -> bool:
	return state == State.CAUGHT


## Whoever caught us throws us against something: we hit it with `amount` damage.
func fling_at(to: Vector2, amount: int) -> void:
	if state == State.CAUGHT:
		_fling_to = to
		_fling_damage = amount


## Loose again.
func let_loose() -> void:
	if state != State.CAUGHT:
		return
	state = State.NORMAL
	velocity = Vector2(0.0, -80.0)
	_catcher = null
	_invuln_t = maxf(_invuln_t, CUT_GRACE)


func _state_caught(delta: float) -> void:
	velocity = Vector2.ZERO
	if not is_instance_valid(_catcher):
		let_loose()
		return
	if _fling_to != Vector2.INF:
		global_position = global_position.move_toward(_fling_to, FLING_SPEED * delta)
		if global_position == _fling_to:
			var wall := _fling_to + (_fling_to - _catcher.global_position).normalized() * 20.0
			state = State.NORMAL
			_catcher = null
			_invuln_t = 0.0
			shake(12.0)
			_spawn_dust()
			take_damage(_fling_damage, wall)
		return
	var cut := false
	for arm in _arms:
		if _tapped(arm.action):
			cut = cut or arm.tool == Tools.SLASH  # (the press is remembered, so the slash itself follows right after)
			_struggled += 1
			_squash(Vector2(1.2, 0.85))
	if _tapped("jump"):
		_struggled += 1
		_squash(Vector2(0.85, 1.2))
	if cut or _struggled >= STRUGGLES:
		var catcher := _catcher
		let_loose()
		catcher.call("cut_loose")


## Knocked out: just lies there (see `spared`).
func _state_down(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 300.0 * delta)
	_apply_gravity(delta)


# ---------------------------------------------------------------- holes

## The hole we could slip into right now lights up.
func _look_for_holes() -> void:
	var near: Hole = null
	if Game.has(Abilities.SQUEEZE) and _hole_cd <= 0.0 and not _is_eating() \
			and state in [State.NORMAL, State.CLING, State.CEILING, State.LEAN, State.SPAN, State.HANG]:
		var closest := INF
		for hole: Hole in get_tree().get_nodes_in_group("holes"):
			var to := hole.global_position + hole.out * Hole.RADIUS * 1.2 - global_position
			if absf(to.x) <= HOLE_REACH.x and absf(to.y) <= HOLE_REACH.y and to.length() < closest and hole.leads_somewhere():
				closest = to.length()
				near = hole
	if near == _hole_near:
		return
	if is_instance_valid(_hole_near):
		_hole_near.hint(false)
	_hole_near = near
	if near != null:
		near.hint(true)


## Up at a hole we don't fit through, or that leads nowhere: it shows that we tried.
func _try_shut_hole() -> void:
	if _hole_cd > 0.0 or state not in [State.NORMAL, State.CLING]:
		return
	for hole: Hole in get_tree().get_nodes_in_group("holes"):
		var to := hole.global_position + hole.out * Hole.RADIUS * 1.2 - global_position
		if absf(to.x) <= HOLE_REACH.x and absf(to.y) <= HOLE_REACH.y:
			_hole_cd = 0.3
			hole.refuse()
			return


## Inside, nothing can touch us and we can't do anything either.
func _enter_hole(hole: Hole) -> void:
	_cancel_tentacles()
	for arm in _arms:
		arm.vanish()
	_hole_near = null
	state = State.IN_HOLE
	velocity = Vector2.ZERO
	_push_t = 0.0
	_drop_t = 0.0
	_attack_t = 0.0
	_slash_t = 0.0
	_jump_buffer_t = 0.0
	collision_layer = 0
	collision_mask = 0
	visual.visible = false
	_hole_t = 0.0
	_hole_aim = Vector2(_key_x(), _key_y())  # what's held down already doesn't count
	_hole_aim_t = INF
	Puff.pop(get_parent(), global_position, INK_PUFF_COLOR, 12, body_size * 0.4)
	_arrive_in_hole(hole)
	if hole.target_level != "":
		Game.travel(hole.target_level, hole.target_gate, self)
		return
	var others := hole.connected()
	for other in others:
		other.hint(others.size() > 1)
	if others.size() == 1:
		_squeeze_to(others[0])


## Look out for as long as you like, a direction brings you out. (Only one you press from
## now on, not one you're still holding.) For resting, and where the game starts.
func wait_in(hole: Hole) -> void:
	_enter_hole(hole)
	_waiting = true
	_wait_ready = false


func _arrive_in_hole(hole: Hole) -> void:
	_hole = hole
	_hole_to = null
	global_position = hole.global_position
	hole.hint(false)
	hole.peek(true)


func _squeeze_to(hole: Hole) -> void:
	_hole.peek(false)
	_hole.hint(hole.connected().size() > 1)
	_hole_to = hole


## Point at another hole to go there, jump to come out. There isn't enough air in
## there to stay for long.
func _state_in_hole(delta: float) -> void:
	velocity = Vector2.ZERO
	_can_air_dash = true
	_hole_t += delta
	if _hole_to != null:
		global_position = global_position.move_toward(_hole_to.global_position, hole_speed * delta)
		if global_position != _hole_to.global_position:
			return
		_arrive_in_hole(_hole_to)
		if _hole.connected().size() == 1:
			_leave_hole()
		return
	var aim := Vector2(_key_x(), _key_y())
	if _waiting:
		if aim == Vector2.ZERO:
			_wait_ready = not Game.is_travelling()
		elif _wait_ready:
			_leave_hole()
		return
	if _jump_buffer_t > 0.0 or _hole_t >= hole_max_time:
		_leave_hole()
		return
	if aim != _hole_aim:
		_hole_aim = aim
		_hole_aim_t = 0.0
	_hole_aim_t += delta
	if aim != Vector2.ZERO and is_finite(_hole_aim_t) and _hole_aim_t >= HOLE_AIM_TIME:
		_hole_aim_t = INF  # once for each press
		var next := _hole.towards(aim)
		if next != null:
			_squeeze_to(next)


## Pops out where there's room: into the room from a wall, upward otherwise.
func _leave_hole() -> void:
	var hole := _hole
	var out := hole.out
	var spot := hole.global_position
	for far in range(0, 80, 4):
		spot = hole.global_position + (out if out != Vector2.ZERO else Vector2.UP) * far
		if _free_at(spot):
			break
	_hole = null
	_hole_to = null
	_waiting = false
	hole.peek(false)
	for other in hole.connected():
		other.hint(false)
	global_position = spot
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD | LAYER_ONEWAY | LAYER_SLICK
	visual.visible = true
	state = State.NORMAL
	_hole_cd = hole_cooldown
	_invuln_t = maxf(_invuln_t, hole_exit_grace)
	_can_cut_jump = false
	velocity.x = out.x * hole_exit_speed if out.x != 0.0 else _key_x() * run_speed
	if hole.step_out:
		velocity.x = 0.0
		move_and_collide(Vector2(0, Hole.RADIUS))
	elif out.y <= 0.0 and _key_y() <= 0:
		_start_push(_jump_velocity * hook_jump_lift)
	_jump_buffer_t = 0.0
	if velocity.x != 0.0 or _key_x() != 0:
		facing = 1 if velocity.x + _key_x() > 0.0 else -1
	Puff.pop(get_parent(), spot, INK_PUFF_COLOR, 12, body_size * 0.4)
	_squash(Vector2(0.6, 1.4))


## The hole we're sitting in, or null.
func hole() -> Hole:
	return _hole if state == State.IN_HOLE and _hole_to == null else null


## Out of sight, inside the holes: nothing can see or reach us.
func is_hidden() -> bool:
	return state == State.IN_HOLE


## Whatever lives in there found us.
func drag_out(amount: int, source_pos: Vector2) -> void:
	if hole() != null:
		_leave_hole()
		_invuln_t = 0.0
		take_damage(amount, source_pos)


# ---------------------------------------------------------------- movement actions

func _do_jump() -> void:
	_start_push(_jump_velocity * _eat_jump_mult())
	_jump_buffer_t = 0.0
	_coyote_t = 0.0
	_can_cut_jump = true
	Puff.bubbles(get_parent(), global_position + Vector2(0, body_size.y * 0.5), 4, Vector2(8, 3))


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


func _enter_cling(dir: int) -> void:
	state = State.CLING
	_wall_dir = dir
	velocity = Vector2.ZERO
	_can_air_dash = true
	_can_cut_jump = false
	facing = -dir


func _enter_ceiling() -> void:
	state = State.CEILING
	velocity = Vector2.ZERO
	_can_air_dash = true
	_can_cut_jump = false


func _enter_hang() -> void:
	state = State.HANG
	velocity = Vector2.ZERO
	_can_air_dash = true
	_can_cut_jump = false


## 8-way aim from the stick/keys, adjusted for the surface we're on (`ctx`).
## Aiming into your own surface is flattened.
func _aim_direction(ctx: State) -> Vector2:
	var dir := Vector2(_input_x(), _input_y())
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


## What an arm has hold of (including the big creature it's latched onto), or null.
func grabbed_by(index: int) -> Node2D:
	var arm := _arms[index]
	var thing: Variant = null
	if arm.state == Tentacle.HOLD:
		thing = arm.held
	elif arm in _latch_arms:
		thing = _latch_target
	if not is_instance_valid(thing) or (thing as Node).is_queued_for_deletion():
		return null
	return thing


## One bit per arm that's in use right now (for the HUD).
func busy_arms() -> int:
	var busy := 0
	for arm in _arms:
		var on := arm.state not in [Tentacle.IDLE, Tentacle.RETRACT]
		match arm.tool:
			Tools.SLASH:
				on = _attack_cd > 0.0
			Tools.SHIELD:
				on = _shield_up
		if on:
			busy |= 1 << arm.index
	return busy


## Match the arms to the tools picked in the menu. An arm that was busy lets go.
func _apply_loadout() -> void:
	for arm in _arms:
		var tool := Game.loadout[arm.index] if arm.index < Game.arm_count() else Tools.LOCKED
		if arm.tool == tool:
			continue
		arm.tool = tool
		arm.buffer_t = 0.0
		if arm.state == Tentacle.HOLD:
			_release_held(arm)
		elif arm in _latch_arms:
			_latch_arms.erase(arm)
			_free_arm(arm)
			if is_instance_valid(_latch_target):
				_latch_target.call("set_arms", _latch_arms.size())
		elif arm in _grips:
			_unplant(arm)
		elif arm.grappling:
			_release_grapple_arm(arm)
		elif arm.state != Tentacle.IDLE:
			arm.state = Tentacle.RETRACT


# ---------------------------------------------------------------- shield

## Up for as long as its arm's key is held. Pressing it always wins at once: it
## cuts a slash, dash or heal short, and faces the way you're holding. One tool at
## a time: no slashing from behind it (bare tentacles are fine).
func _update_shield() -> void:
	var held := false
	for arm in _arms:
		if arm.tool == Tools.SHIELD and _pressed(arm.action):
			held = true
	var pressed := held and not _shield_held
	_shield_held = held
	if pressed and _shield_broken_t <= 0.0 and not _is_eating():
		_attack_t = 0.0
		_attack_buffer_t = 0.0
		_slash_t = 0.0
		slash.visible = false
		if state == State.DASH:
			state = State.NORMAL
			velocity = velocity.limit_length(run_speed)
		elif state == State.HEALING:
			state = _heal_return
		if state == State.NORMAL and _input_x() != 0:
			facing = _input_x()
	_shield_up = held and state in [State.NORMAL, State.CLING, State.CEILING, State.LEAN, State.SPAN] \
			and _shield_broken_t <= 0.0 and _attack_t <= 0.0 and not _is_eating()
	if state == State.CLING:
		_shield_dir = Vector2(-_wall_dir, 0)  # nothing can hit us through the wall
	else:
		_shield_dir = Vector2.UP if _input_y() < 0 else Vector2(facing, 0)
	shield.visible = _shield_up
	shield.rotation = _shield_dir.angle()


## Physics all but stands still during a hit freeze; the shield shouldn't.
func _process(_delta: float) -> void:
	if Engine.time_scale < 1.0:
		_update_shield()


func _shield_covers(source_pos: Vector2) -> bool:
	if not _shield_up:
		return false
	return (source_pos - global_position).dot(_shield_dir) > 0.0


func _block_hit(amount: int, attacker: Node) -> void:
	if _shield_rest_t > 0.0:
		return
	_shield_rest_t = shield_rest
	var cost := shield_ink_cost * amount
	if ink < cost:
		# Out of ink: it still stops this hit, but the shell is knocked aside
		_shield_broken_t = shield_break_time
		_invuln_t = maxf(_invuln_t, 0.5)
		ink_denied.emit()
		shake(8.0)
	add_ink(-cost)
	if _shield_dir.x != 0.0 and state == State.NORMAL:
		velocity.x = -_shield_dir.x * shield_recoil
		_control_lock_t = 0.1
	shield.modulate = Color(3, 3, 3)
	_squash(Vector2(0.85, 1.12))
	Game.hit_stop(0.08)
	shake(5.0)
	if attacker != null and attacker.has_method("blocked"):
		attacker.call("blocked", global_position)


# ---------------------------------------------------------------- slash

func _try_attack() -> void:
	if _attack_cd > 0.0 or _shield_up or _is_eating():
		return  # still recovering, behind the shield, or mouth full
	_attack_buffer_t = 0.0
	_attack_cd = attack_cooldown
	_float_blocked = true  # slashing cancels the glide (press jump again to glide on)
	_attack_t = attack_active_time
	_attack_hit_ids.clear()
	_attack_connected = false
	_aim_slash()
	_show_slash()


## Picks where a slash goes: up, down, or ahead (up and down also work into the
## surface you're on). With two keys held it's whichever would hit something, and
## if a target sits just past the edge the slash leans over to it. If nothing's
## there: down in the air (to bounce), ahead when down would only hit the floor.
func _aim_slash() -> void:
	var iy := _input_y()
	if iy > 0 and is_on_floor() and _input_x() == 0 and not _down_held():
		iy = 0  # a slightly tilted stick isn't a deliberate down
	if iy > 0 and is_on_floor() and _input_x() != 0:
		iy = 0  # running with down held: still a slash ahead
	_attack_dir = Vector2(0, iy) if iy != 0 else Vector2(facing, 0)


func _place_slash(dir: Vector2) -> void:
	_attack_shape.size = _attack_size(dir)
	_attack_query.transform = Transform2D(0.0, global_position + dir * ATTACK_REACH)


func _attack_size(dir: Vector2) -> Vector2:
	return Vector2(64, 40) if dir.x != 0.0 else Vector2(48, 60)


## Checks the slash area every frame it is active, hitting each target once.
func _update_attack(delta: float) -> void:
	if _attack_t <= 0.0:
		return
	_attack_t -= delta
	_place_slash(_attack_dir)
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
		elif target is Breakable:
			if (target as Breakable).strike(Breakable.Kind.NORMAL):
				Game.hit_stop(0.05)
				shake(4.0)
			_on_attack_connected(false, true)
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
## wall, or just too heavy to keep up), you stop at arm's length, and keeping on
## pulling lets go of it. Creatures you haven't picked up only drag on you.
func _apply_leash() -> void:
	for arm in _arms:
		if arm.state != Tentacle.HOLD or not is_instance_valid(arm.held):
			continue
		var from_held := global_position - arm.held.global_position
		var over := from_held.length() - tentacle_range
		var out := from_held.normalized()
		if arm.held is not Snack and arm.held is not Item:
			var carried := _is_carried(arm.held)
			var taut := tentacle_range if carried else maxf(tether_snap, arm.near + 30.0)
			var loose := taut - 30.0 if carried else maxf(taut * 0.55, arm.near)
			var strain := clampf(inverse_lerp(loose, taut, from_held.length()), 0.0, 1.0)
			var most := run_speed * lerpf(1.0, 1.0 - tether_drag, strain)
			if strain > 0.0 and velocity.dot(out) > most:
				velocity -= out * (velocity.dot(out) - most)
			if not carried:
				continue
		var pulling := over > -3.0 and Vector2(_input_x(), _input_y()).dot(out) > 0.3
		arm.pull_t = arm.pull_t + get_physics_process_delta_time() if pulling else 0.0
		if arm.pull_t > pull_free_time:
			_release_held(arm)
			continue
		if over <= 0.0:
			continue
		if arm.hold_t < 0.4 and over > 4.0:
			continue  # caught it while moving away: it comes to us, not the other way round
		move_and_collide(-out * minf(over, 6.0))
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
			if state not in [State.LEAN, State.SPAN]:  # hanging off a wall, you bob on your tentacle instead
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

## Builds one Arm per arm key, each with its own Line2D (copies of the Tentacle
## node in player.tscn, each drawn a little darker).
func _setup_arms() -> void:
	var taper := Curve.new()  # thick at the octopus, thin at the tip
	taper.add_point(Vector2(0.0, 1.0))
	taper.add_point(Vector2(1.0, 0.35))
	tentacle_line.width_curve = taper
	tentacle_line.visible = false
	for i in ARM_ACTIONS.size():
		var arm := Arm.new()
		arm.index = i
		arm.action = ARM_ACTIONS[i]
		arm.wave_t = i * 2.3  # out of step, so the arms don't ripple in unison
		if i == 0:
			arm.line = tentacle_line
		else:
			arm.line = tentacle_line.duplicate() as Line2D
			arm.line.name = "Tentacle%d" % (i + 1)
			arm.line.default_color = tentacle_line.default_color.darkened(0.1 * i)
			add_child(arm.line)
			move_child(arm.line, tentacle_line.get_index() + i)
		_arms.append(arm)


## Fires every arm whose key was pressed (or buffered).
func _try_tentacles() -> void:
	for arm in _arms:
		if arm.buffer_t > 0.0:
			_try_tentacle(arm)


## Lash out a bare tentacle: grabs what it hits, or grapples you to a surface or
## hook. Passes through planks.
func _try_tentacle(arm: Arm) -> void:
	if not Game.has(Abilities.TENTACLE) or arm.tool != Tools.NONE or arm.cd > 0.0 \
			or arm.state not in [Tentacle.IDLE, Tentacle.RETRACT] or _is_eating():
		return
	arm.buffer_t = 0.0
	arm.cd = tentacle_cooldown
	_eat_touching_snacks()
	arm.state = Tentacle.EXTEND
	arm.length = 0.0
	arm.wrap = 0.0
	_aim_tentacle(arm)
	if arm.dir.x != 0.0 and state == State.NORMAL:
		facing = 1 if arm.dir.x > 0.0 else -1


## The directions you're pointing, best guess first: two keys held means either.
func _aim_choices() -> Array[Vector2]:
	var side := Vector2(_input_x(), 0)
	var vertical := Vector2(0, _input_y())
	if side.x == 0.0 or vertical.y == 0.0:
		return [_aim_direction(state)]
	if is_on_floor() and vertical.y > 0.0:
		return [side]
	return [vertical, side]


## A tentacle bends: point it roughly at something and it finds its way there.
## Failing that it goes for a surface, a little to either side if there's none
## dead ahead. Pointed into the surface you're on, it plants itself there.
func _aim_tentacle(arm: Arm) -> void:
	arm.planting = false
	arm.reach = tentacle_range
	var choices := _aim_choices()
	var plant := _plant_direction()
	arm.target = _pick_target(choices, plant)
	if arm.target != null:
		arm.dir = (arm.target.global_position - global_position).normalized()
		return
	if plant != Vector2.ZERO:
		arm.dir = plant
		arm.planting = true
		return
	arm.dir = choices[0]
	for dir in choices:
		if _can_span(-dir):
			var across := _tentacle_cast(dir, span_reach)
			if not across.is_empty() and dir.dot(across["normal"]) < -0.7:
				arm.dir = dir
				arm.reach = span_reach
				return
	for dir in choices:
		for turn: float in [0.0, 0.2, -0.2, 0.4, -0.4]:
			var hit := _tentacle_cast(dir.rotated(turn), tentacle_range)
			if hit.is_empty() or (turn != 0.0 and dir.dot(hit["normal"]) > -0.7):
				continue  # looking to the sides only counts for surfaces that face us
			arm.dir = dir.rotated(turn)
			return


## Pointing into the surface you're on (down on the ground, toward your wall, up
## on a ceiling)? Then that's where the next arm plants itself. Otherwise zero.
func _plant_direction() -> Vector2:
	var surface := _surface_dir()
	return surface if Vector2(_input_x(), _input_y()).dot(surface) > 0.0 else Vector2.ZERO


## Which way the surface we're on (or leaning out from) is, or zero.
func _surface_dir() -> Vector2:
	match state:
		State.CLING:
			return Vector2(_wall_dir, 0)
		State.CEILING:
			return Vector2.UP
		State.LEAN:
			return -_lean_away
		State.NORMAL:
			return Vector2.DOWN if is_on_floor() else Vector2.ZERO
	return Vector2.ZERO


## What a tentacle thrown right now would go for (also what the marker shows).
func _pick_target(choices: Array[Vector2], plant: Vector2) -> Node2D:
	if plant != Vector2.ZERO and Vector2(_input_x(), _input_y()).normalized() == plant:
		return _seek(plant, false, true)  # straight into the surface: that, or an item at your feet
	# Two keys held: right between them
	var dir := choices[0] if choices.size() == 1 else (choices[0] + choices[1]).normalized()
	var found := _seek(dir, plant == Vector2.ZERO)
	if found == null and state == State.NORMAL and _input_x() == 0 and _input_y() == 0:
		# Nothing in front and you're not pointing: something right above or behind us then
		for way: Vector2 in [Vector2.UP, Vector2(-facing, 0), Vector2(facing, -1).normalized(), Vector2(-facing, -1).normalized()]:
			var other := _seek(way)
			if other != null and not _is_hook(other) and other.global_position.distance_to(global_position) < CLOSE_BY:
				return other
	return found


func _update_marker() -> void:
	var can_grab := Game.has(Abilities.TENTACLE) and not in_scene and not _is_eating() \
			and state in [State.NORMAL, State.CLING, State.CEILING, State.HANG, State.LEAN, State.SPAN] \
			and _arms.any(func(a: Arm) -> bool: return a.tool == Tools.NONE and a.state in [Tentacle.IDLE, Tentacle.RETRACT])
	marker.grab_target = _pick_target(_aim_choices(), _plant_direction()) if can_grab else null


## The best thing to grab when pointing this way: near, and close to the middle.
## Critters drifting around only win if there's nothing better about.
func _seek(dir: Vector2, snacks := true, only_items := false) -> Node2D:
	_reach_shape.radius = tentacle_range
	_reach_query.transform = Transform2D(0.0, global_position)
	var best: Node2D = null
	var best_cost := INF
	for hit in get_world_2d().direct_space_state.intersect_shape(_reach_query, 32):
		var thing := hit["collider"] as Node2D
		if thing == null or not (_is_hook(thing) or thing.has_method("grab")):
			continue
		if (thing.has_method("is_held") and thing.call("is_held")) or (thing is Snack and not snacks) or (only_items and thing is not Item):
			continue
		if thing.has_method("is_slippery") and thing.call("is_slippery"):
			continue  # no use
		if _arms.any(func(a: Arm) -> bool: return a.state in [Tentacle.ATTACHED, Tentacle.EXTEND] and (a.target == thing and _is_hook(thing))):
			continue  # already hanging from that one
		var spread := PI / 4.0 if _is_hook(thing) else tentacle_aim_help
		var to := _nearest_part(thing)
		var angle := minf(absf(dir.angle_to(to)), absf(dir.angle_to(thing.global_position - global_position)))
		if to.length() > 14.0 and angle > spread + 0.02:
			continue
		if to.length() > tentacle_range or not _in_sight(thing):
			continue
		var cost := to.length() + angle / spread * 60.0 + (100.0 if thing is Snack else 0.0) - (45.0 if thing is Crawler else 20.0 if thing is Item else 0.0) \
				+ (50.0 if thing is Crawler and (thing as Crawler).is_wary() else 0.0)
		if thing == marker.grab_target:
			cost -= 15.0  # don't flicker between two that are about as good
		if cost < best_cost:
			best_cost = cost
			best = thing
	return best


## From us to the closest bit of something: big creatures are reached at their edge.
func _nearest_part(thing: Node2D) -> Vector2:
	var to := thing.global_position - global_position
	if not thing.has_method("half_size"):
		return to
	var half: Vector2 = thing.call("half_size")
	return Vector2.ZERO.clamp(to - half, to + half)


func _is_hook(thing: Object) -> bool:
	return thing is CollisionObject2D and ((thing as CollisionObject2D).collision_layer & LAYER_HOOKS) != 0


func _in_sight(thing: Node2D) -> bool:
	_room_ray.from = global_position
	_room_ray.to = thing.global_position
	return get_world_2d().direct_space_state.intersect_ray(_room_ray).is_empty()


func _update_tentacles(delta: float) -> void:
	_update_grips(delta)
	_arrange_held()
	for arm in _arms:
		_update_arm(arm, delta)
	_separate_held()


func _update_arm(arm: Arm, delta: float) -> void:
	match arm.state:
		Tentacle.IDLE:
			arm.line.visible = false
			return
		Tentacle.EXTEND:
			if state not in [State.NORMAL, State.CLING, State.CEILING, State.LEAN, State.SPAN, State.GRAPPLE, State.HANG]:
				arm.state = Tentacle.RETRACT
			elif arm.target != null:
				_home_in(arm, delta)
			elif arm.planting:
				arm.length += tentacle_speed * delta
				if _surface_dir() == Vector2.ZERO:
					arm.planting = false  # left it meanwhile: carry on as a normal throw
				elif arm.length >= PLANT_LENGTH:
					_plant(arm)
			else:
				var new_len := minf(arm.length + tentacle_speed * delta, arm.reach)
				# Surfaces and hooks: precise narrow sweep
				var hit := _tentacle_cast(arm.dir, new_len)
				var reach := new_len
				if not hit.is_empty():
					reach = global_position.distance_to(hit["point"])
				# Creatures and snacks: forgiving cone, up to the first surface (no grabbing through walls)
				var creature := _cone_target(arm.dir, reach)
				if creature != null:
					arm.length = global_position.distance_to(creature.global_position)
					_catch(arm, creature)
				elif hit.is_empty():
					arm.length = new_len
					if new_len >= arm.reach:
						arm.state = Tentacle.RETRACT  # a whiff keeps the full delay
				else:
					var point: Vector2 = hit["point"]
					var collider: Object = hit["collider"]
					arm.length = reach
					if not _is_hook(collider) and _is_spiked(point):
						# No hold between spikes, so you can't haul yourself along a ceiling full of them
						Puff.pop(get_parent(), point, SLIP_COLOR, 5, Vector2(3, 3))
						arm.state = Tentacle.RETRACT
					elif _is_hook(collider):
						arm.target = collider as Node2D
						_start_grapple(arm, point, hit["normal"], collider as Node2D)
					elif _surface_dir() != Vector2.ZERO and _surface_dir().dot(hit["normal"]) < -0.7:
						_plant(arm)  # we got to that surface before it did
					elif not Game.has(Abilities.WALL_CLING) and (hit["normal"] as Vector2).y > -0.7:
						# Nothing to hold on with yet
						Puff.pop(get_parent(), point, SLIP_COLOR, 5, Vector2(3, 3))
						arm.state = Tentacle.RETRACT
					elif _can_span(hit["normal"]):
						_start_span(arm, point, hit["normal"])
					else:
						_start_grapple(arm, point, hit["normal"], null)
		Tentacle.ATTACHED:
			arm.length = global_position.distance_to(arm.anchor)
		Tentacle.HOLD:
			_update_hold(arm, delta)
		Tentacle.RETRACT:
			_reel_back(arm, delta)
	arm.draw(global_position, tentacle_range, arm in _latch_arms, delta)


## Follow the target until we touch it, so something that moves doesn't slip by.
func _home_in(arm: Arm, delta: float) -> void:
	var thing := arm.target
	if not is_instance_valid(thing) or thing.is_queued_for_deletion() or (thing.has_method("is_held") and thing.call("is_held")):
		arm.target = null
		arm.state = Tentacle.RETRACT
		return
	var to := thing.global_position - global_position
	if to.length() > 1.0:
		var turn := arm.dir.angle_to(to)
		if not _is_hook(thing):
			turn = clampf(turn, -tentacle_homing * delta, tentacle_homing * delta)
		arm.dir = arm.dir.rotated(turn)
	arm.length += tentacle_speed * delta
	var near := _nearest_part(thing)
	if arm.length > tentacle_range + tether_slack:
		arm.state = Tentacle.RETRACT
	elif arm.length >= near.length() - 4.0:
		if near.length() > 14.0 and near.distance_to(arm.dir * near.length()) > tentacle_radius + 10.0 \
				and to.distance_to(arm.dir * to.length()) > tentacle_radius + 10.0:
			arm.target = null  # it got out of the way: fly on straight
			return
		arm.length = minf(arm.length, to.length())
		if _is_hook(thing):
			_start_grapple(arm, thing.global_position, -arm.dir, thing)
		else:
			_catch(arm, thing)


func _catch(arm: Arm, thing: Node2D) -> void:
	if thing is Crawler and (thing as Crawler).is_wary() and (thing as Crawler).weight < Crawler.Weight.LARGE:
		# On its guard: slips off (big ones you can still pull yourself to)
		(thing as Crawler).shrug_off()
		arm.state = Tentacle.RETRACT
	elif thing.has_method("is_slippery") and thing.call("is_slippery"):
		thing.call("slip")
		arm.state = Tentacle.RETRACT
	elif thing is EelSegment:
		_start_latch(arm, thing)
	elif thing.has_method("set_arms"):
		_grab_creature(arm, thing)
	else:
		_attach(arm, thing)  # pebble, snack or item
		thing.call("grab")


## Purely visual: it can be thrown again before it's all the way back.
func _reel_back(arm: Arm, delta: float) -> void:
	if arm.tip.length() > 1.0:
		arm.dir = arm.tip.normalized()  # back from wherever it was, not from where it was thrown
	arm.length = arm.tip.length() - tentacle_retract_speed * delta
	arm.wrap = 0.0
	arm.target = null
	if arm.length <= 0.0:
		arm.length = 0.0
		arm.state = Tentacle.IDLE


## The tentacle's cone, in local space along +x: narrow at the octopus,
## widening toward the tip.
func _cone_points(length: float) -> PackedVector2Array:
	var r1 := lerpf(tentacle_radius, tentacle_cone_radius, clampf(length / tentacle_range, 0.0, 1.0))
	return PackedVector2Array([
		Vector2(0.0, -tentacle_radius), Vector2(length, -r1),
		Vector2(length, r1), Vector2(0.0, tentacle_radius)])


## Nearest enemy or snack inside a tentacle's cone, out to `length`. Skips
## anything already carried (a creature that needs more arms still counts).
func _cone_target(dir: Vector2, length: float) -> Node2D:
	if length < 1.0:
		return null
	_cone_shape.points = _cone_points(length)
	_cone_query.transform = Transform2D(dir.angle(), global_position)
	var best: Node2D = null
	var best_d := INF
	for hit in get_world_2d().direct_space_state.intersect_shape(_cone_query, 16):
		var c := hit["collider"] as Node2D
		if c == null or not c.has_method("grab"):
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


## Spikes on (or right next to) this spot of a surface?
func _is_spiked(point: Vector2) -> bool:
	_prick_query.transform = Transform2D(0.0, point)
	return not get_world_2d().direct_space_state.intersect_shape(_prick_query, 1).is_empty()


## `hook` is set when grabbing a hook ring (we dangle below it), null for surfaces.
func _start_grapple(arm: Arm, point: Vector2, normal: Vector2, hook: Node2D) -> void:
	_end_grips()  # planted arms let go as this one pulls you away
	arm.state = Tentacle.ATTACHED
	arm.grappling = true
	arm.on_hook = hook != null
	arm.anchor = hook.global_position if hook else point
	arm.surface = Vector2.ZERO if hook else -normal
	arm.normal = normal
	_retarget_grapple()
	state = State.GRAPPLE
	_grapple_t = 0.0
	_pull_from = velocity
	_pull_t = 0.0
	if hook == null and absf(normal.x) > 0.7 and is_on_floor():
		_grapple_target.y -= 14.0  # off the ground, so we end up on the wall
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
	if g.size() >= 2 and g.all(func(a: Arm) -> bool: return not a.on_hook and a.normal.dot(g[0].normal) > 0.9):
		_grapple_target = g[0].anchor  # all into the same wall
		_grapple_hook = false
	elif g.size() >= 2:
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
	if arm != null and not arm.on_hook:
		# They stay planted until you press their key again or leave the surface
		state = State.NORMAL
		_grip_lost_t = 0.0
		for a in g:
			_plant(a)
	else:
		_release_grapple()
	if Game.has(Abilities.WALL_CLING):
		if absf(n.x) > 0.7:
			var wall_dir := -1 if n.x > 0.0 else 1
			if _touching_wall(wall_dir) and not is_on_floor():
				_enter_cling(wall_dir)
				_squash(Vector2(0.72, 1.16))  # splat
				_detach_block_t = wrap_grace
				return
		elif n.y > 0.7 and _touching_ceiling():
			_enter_ceiling()
			return
		if not _grips.is_empty() and not is_on_floor() and n.y > -0.7 and _surface_kind(-n * 6.0) == 2:
			_start_lean(n.round())  # slick: dangle from it
			return
	velocity *= 0.35


## Wrap an arm around a creature. Small ones are yours with one arm; bigger ones
## need more (Crawler.arms_needed) and until then are only slowed down. Large and
## huge ones pull you onto them instead.
func _grab_creature(arm: Arm, creature: Node2D) -> void:
	if creature.get("weight") >= Crawler.Weight.LARGE:
		_start_latch(arm, creature)
		return
	_attach(arm, creature)
	creature.call("set_arms", _arms_on(creature).size())
	if creature.call("is_pinned"):
		creature.call("grab")


func _attach(arm: Arm, target: Node2D) -> void:
	arm.state = Tentacle.HOLD
	arm.held = target
	arm.near = global_position.distance_to(target.global_position)
	arm.pull_t = 0.0
	arm.eat_t = 0.0
	_grab_counter += 1
	arm.grab_order = _grab_counter
	for other in _arms_on(target):
		other.hold_t = 0.0  # a fresh grip
	if target is Crawler and (target as Crawler).weight >= Crawler.Weight.NORMAL:
		Game.hit_stop(0.04)  # only heavy ones: a freeze on every little grab feels sticky


## Every arm holding `target`, first one first.
func _arms_on(target: Object) -> Array[Arm]:
	var out: Array[Arm] = []
	for arm in _arms:
		if arm.state == Tentacle.HOLD and arm.held == target:
			out.append(arm)
	out.sort_custom(func(a: Arm, b: Arm) -> bool: return a.grab_order < b.grab_order)
	return out


## Creatures need enough arms on them before you can carry, eat or throw them.
func _is_carried(held: Node2D) -> bool:
	return not held.has_method("set_arms") or held.call("is_pinned")


## Everything we're carrying, once each however many arms are on it.
func _carried() -> Array[Node2D]:
	var out: Array[Node2D] = []
	for arm in _arms:
		if arm.state == Tentacle.HOLD and is_instance_valid(arm.held) and arm.held not in out and _is_carried(arm.held):
			out.append(arm.held)
	return out


## A bare tentacle's key is a toggle: press to lash it out, press again to pull
## it back. If it's carrying something, that always throws it where you aim.
func _press_arm(arm: Arm) -> void:
	match arm.state:
		Tentacle.EXTEND:
			arm.state = Tentacle.RETRACT
		Tentacle.HOLD:
			if not is_instance_valid(arm.held) or _is_eating():
				return
			if arm.held == _meal() and arm.hold_t < MEAL_COMING:
				return  # on its way to our mouth: pressing again means the same thing
			if _is_carried(arm.held) and arm.held.has_method("throw"):
				_throw(arm.held)
			else:
				_release_held(arm)  # not enough arms to lift it: just this one lets go
		Tentacle.ATTACHED:
			if arm in _latch_arms:
				arm.buffer_t = action_buffer_time  # see _state_latch
			elif arm in _grips:
				_unplant(arm)
			elif arm.grappling:
				_release_grapple_arm(arm)
		_:
			arm.buffer_t = action_buffer_time


## Throws can go diagonally: nothing to miss by a little, and lobs are useful.
func _aim_throw() -> Vector2:
	var ix := _input_x()
	var iy := _input_y()
	if ix != 0 and iy != 0 and not (iy > 0 and is_on_floor()):
		return Vector2(ix, iy).normalized()
	return Vector2(ix, 0) if ix != 0 else _aim_direction(state)


func _throw(thing: Node2D) -> void:
	var speed := throw_speed
	if thing.has_method("throw_speed_mult"):
		speed *= thing.call("throw_speed_mult")
	for a in _arms_on(thing):
		_free_arm(a)
	thing.call("throw", _aim_throw() * speed + Vector2(0.0, -60.0))
	_squash(Vector2(1.2, 0.85))


## Holding something. Weak creatures get reeled in and eaten (restores ink);
## healthier ones and pebbles are carried where you point until you throw or drop
## them or they wriggle free. When several arms hold one creature, the first arm
## does the carrying.
func _update_hold(arm: Arm, delta: float) -> void:
	var held := arm.held
	if not is_instance_valid(held) or held.is_queued_for_deletion():
		arm.held = null
		arm.state = Tentacle.RETRACT
		return
	# (You keep hold while grappling, hanging or latched with another arm.)
	if state not in [State.NORMAL, State.CLING, State.CEILING, State.LEAN, State.SPAN, State.CORNER, State.GRAPPLE, State.HANG, State.LATCH, State.HEALING]:
		_release_held(arm)
		return
	arm.length = global_position.distance_to(held.global_position)
	if not _is_carried(held):
		# Not enough arms: it's slowed, but keeps going until they slip off
		arm.hold_t += delta
		# (walking away from it takes them off much sooner)
		arm.near = minf(arm.near, arm.length)
		var leaving := velocity.dot(global_position - held.global_position) > 20.0 * arm.length
		var limit := maxf(tether_snap, arm.near + 30.0) if leaving else tentacle_range + tether_slack
		if arm.hold_t >= tether_time or arm.length > limit:
			_release_held(arm)
		return
	if arm != _arms_on(held)[0]:
		return
	var creature := held.has_method("set_arms")
	var edible: bool = held.call("can_be_eaten")
	arm.hold_t += delta
	if held == _meal() or (edible and not creature):
		var mouth := global_position + Vector2(facing * 6.0, 4.0)
		held.set("hold_point", mouth)
		if held.global_position.distance_to(mouth) < eat_reach or arm.eat_t > 0.0:
			# Chew on it for a while (getting hit makes you drop it); snacks go down in one gulp
			var need := eat_time if creature else 0.0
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
		if edible:
			return  # too weak to struggle, waiting its turn to be eaten
		var limit := hold_break_time
		if held is Crawler:
			limit = (held as Crawler).hold_limit()
		if arm.hold_t >= limit and creature:  # only creatures wriggle free
			held.call("break_free", self)  # heavy ones hit you as they break loose
			_release_held(arm)


## The creature we're eating, or about to: one at a time, first grabbed first.
func _meal() -> Node2D:
	var first: Node2D = null
	var order := 0
	for arm in _arms:
		if arm.state != Tentacle.HOLD or not is_instance_valid(arm.held) or not arm.held.has_method("set_arms"):
			continue
		if arm.eat_t > 0.0:
			return arm.held
		if arm.held.call("can_be_eaten") and _is_carried(arm.held) and (first == null or arm.grab_order < order):
			first = arm.held
			order = arm.grab_order
	return first


## Everything our arms are on that takes up room, in the order it was grabbed.
## Snacks and items don't count: they go straight to you.
func _grabbed() -> Array[Node2D]:
	var arms := _arms.filter(func(a: Arm) -> bool: return a.state == Tentacle.HOLD and is_instance_valid(a.held) and a.held is not Snack and a.held is not Item)
	arms.sort_custom(func(a: Arm, b: Arm) -> bool: return a.grab_order < b.grab_order)
	var out: Array[Node2D] = []
	for arm: Arm in arms:
		if arm.held not in out:
			out.append(arm.held)
	return out


## Pick a spot for each thing we carry: where you point (in front by default),
## or as near to that as there's room next to the others, fanning out upward
## first. Spots inside walls or the floor don't count.
func _arrange_held() -> void:
	var things := _grabbed()
	var meal := _meal()
	var taken: Array[Rect2] = [Rect2(-body_size * 0.5, body_size)]
	var alone := things.size() == 1 and state != State.LATCH
	if state == State.LATCH and is_instance_valid(_latch_target):
		taken.append(_drawn_rect(_latch_target))
	for thing in things:
		if thing == meal or not _is_carried(thing):
			taken.append(_drawn_rect(thing))
	var dir := Vector2(_input_x(), _input_y()).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2(facing, 0)
	var up := signf(dir.rotated(-0.1).y - dir.rotated(0.1).y)
	if is_zero_approx(dir.x):
		up = float(facing)
	var placed: Array[Node2D] = []
	for thing in things:
		if thing == meal or not _is_carried(thing):
			continue
		var half: Vector2 = thing.call("half_size")
		var reach := hold_distance + maxf(half.x - 15.0, 0.0)  # keep big ones clear of us
		var spot := _hold_offset(dir, reach, half)
		if not alone:
			var best := INF
			for turn in 13:
				for side: float in [up, -up]:
					for extra: float in [0.0, 20.0, 40.0]:
						var cost := turn * 9.0 + extra + (1.0 if side != up else 0.0)
						if cost >= best or reach + extra > tentacle_range - 6.0:
							continue
						var at := _hold_offset(dir.rotated(side * turn * PI / 12.0), reach + extra, half)
						var rect := _drawn_rect(thing, at)
						if taken.any(func(other: Rect2) -> bool: return other.intersects(rect)) or not _has_room(at, half):
							continue
						best = cost
						spot = at
		taken.append(_drawn_rect(thing, spot))
		thing.set("hold_point", global_position + spot)
		placed.append(thing)
	# Two of a kind trade places if that's less far to go, so they don't get stuck
	# trying to pass each other
	for i in placed.size():
		for j in range(i + 1, placed.size()):
			var a := placed[i]
			var b := placed[j]
			if a.scene_file_path != b.scene_file_path:
				continue
			var to_a: Vector2 = a.get("hold_point")
			var to_b: Vector2 = b.get("hold_point")
			var now := a.global_position.distance_squared_to(to_a) + b.global_position.distance_squared_to(to_b)
			var traded := a.global_position.distance_squared_to(to_b) + b.global_position.distance_squared_to(to_a)
			if traded < now:
				a.set("hold_point", to_b)
				b.set("hold_point", to_a)
	for thing in placed:
		var side: float = (thing.get("hold_point") as Vector2).x - global_position.x
		if thing is Crawler and absf(side) > 4.0:
			(thing as Crawler).face(int(signf(side)))  # claws and lances point away from us
	_remember_way()
	for thing in placed:
		_lead(thing)


func _remember_way() -> void:
	if not _trail.is_empty() and _trail[0].distance_to(global_position) > 60.0:
		_trail.clear()  # we didn't walk there
	if _trail.is_empty() or _trail[0].distance_to(global_position) > TRAIL_STEP:
		_trail.insert(0, global_position)
		if _trail.size() > TRAIL_LENGTH:
			_trail.resize(TRAIL_LENGTH)


## Something in the way of what we carry? Then it doesn't head straight for its spot, but
## to us first, or to wherever on our way it can get to, so it comes around corners.
func _lead(thing: Node2D) -> void:
	var half: Vector2 = thing.call("half_size")
	var spot: Vector2 = thing.get("hold_point")
	# Not into a wall we're standing at
	spot = global_position + (spot - global_position) * _clear_way(global_position, spot, half)
	var at := thing.global_position
	half = half.min(LEAD_SIZE)
	if _clear_way(at, spot, half) < 1.0:
		for point: Vector2 in [global_position] + Array(_trail):
			if _clear_way(at, point, half) >= 1.0:
				spot = point
				break
	thing.set("hold_point", spot)


## How far something this big gets from here to there, from 0 to 1.
func _clear_way(from: Vector2, to: Vector2, half: Vector2) -> float:
	_lead_shape.size = (half * 2.0 - Vector2(4, 4)).maxf(1.0)
	_lead_query.transform = Transform2D(0.0, from)
	_lead_query.motion = to - from
	return get_world_2d().direct_space_state.cast_motion(_lead_query)[0]


func _hold_offset(dir: Vector2, reach: float, half: Vector2) -> Vector2:
	var offset := dir * reach
	if absf(dir.y) < 0.01:
		offset.y = 6.0  # level with the ground-hugging enemies
		if is_on_floor():
			offset.y = minf(offset.y, body_size.y * 0.5 - half.y)
	return offset


## What `thing` looks like at `at` (from us), with room for its health bar and a
## small gap. Without `at`: where it is right now.
func _drawn_rect(thing: Node2D, at := Vector2.INF) -> Rect2:
	var side := 0
	if at == Vector2.INF:
		at = thing.global_position - global_position
	elif absf(at.x) > 4.0:
		side = int(signf(at.x))
	var rect: Rect2 = thing.call("drawn_rect", side)
	rect.position += at
	return rect.grow_individual(2.0, 12.0 if thing is Crawler else 2.0, 2.0, 2.0)


func _has_room(at: Vector2, half: Vector2) -> bool:
	var space := get_world_2d().direct_space_state
	_room_shape.size = (half * 2.0 - Vector2(3, 3)).maxf(1.0)
	_room_query.transform = Transform2D(0.0, global_position + at)
	if not space.intersect_shape(_room_query, 1).is_empty():
		return false
	_room_ray.from = global_position
	_room_ray.to = global_position + at
	return space.intersect_ray(_room_ray).is_empty()


## On the way to their spots, or when heavy ones lag behind, things would still
## pass through each other: push them apart. Whatever was grabbed first stays put
## unless the other one has nowhere to go.
func _separate_held() -> void:
	var things := _grabbed()
	var meal := _meal()
	things.sort_custom(func(a: Node2D, b: Node2D) -> bool: return not _is_carried(a) and _is_carried(b))
	if state == State.LATCH and is_instance_valid(_latch_target):
		things.push_front(_latch_target)
	for i in things.size():
		for j in range(i + 1, things.size()):
			if things[i] == meal or things[j] == meal:
				continue
			var a: Rect2 = things[i].call("drawn_rect")
			var b: Rect2 = things[j].call("drawn_rect")
			a.position += things[i].global_position
			b.position += things[j].global_position
			if not a.intersects(b):
				continue
			var overlap := a.intersection(b).size
			var away := b.get_center() - a.get_center()
			var push := Vector2(overlap.x * (1.0 if away.x >= 0.0 else -1.0), 0.0)
			# Sideways or up/down, whichever is shorter. If they're trying to swap sides,
			# go around instead.
			var crossing := _is_carried(things[i]) and _is_carried(things[j]) and away.x * (
					(things[j].get("hold_point") as Vector2).x - (things[i].get("hold_point") as Vector2).x) < 0.0
			if (overlap.y < overlap.x or crossing) and _is_carried(things[j]):
				push = Vector2(0.0, overlap.y * (1.0 if away.y > 0.0 else -1.0))
			push = push.limit_length(SEPARATE_SPEED * get_physics_process_delta_time())
			var hit := (things[j] as PhysicsBody2D).move_and_collide(push)
			if hit != null and things[i] != _latch_target:
				(things[i] as PhysicsBody2D).move_and_collide(-hit.get_remainder())


## Using the tentacle also scoops up any snacks the octopus is touching,
## not just ones out along the tentacle.
func _eat_touching_snacks() -> void:
	_snack_query.transform = Transform2D(0.0, global_position)
	for hit in get_world_2d().direct_space_state.intersect_shape(_snack_query, 8):
		var snack: Object = hit["collider"]
		if snack == null or not snack.has_method("get_eaten") or snack.call("is_held"):
			continue
		swallow(snack)


## Gulp down a snack.
func swallow(snack: Object) -> void:
	var ink_gain: float = snack.get("ink_value")
	heal(snack.call("get_eaten"))
	add_ink(ink_gain)
	_squash(Vector2(1.2, 0.85))


## Shapes for the hitbox debug overlay: the queries that aren't nodes.
func debug_queries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _attack_t > 0.0 or _slash_t > 0.0:
		out.append({"type": "rect", "kind": "slash", "shape": _attack_shape,
			"xform": _attack_query.transform})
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
	if enemy is Item:
		_free_arm(arm)
		_squash(Vector2(1.2, 0.85))
		(enemy as Item).take(self)
		return
	var ink_gain: float = enemy.get("ink_value")
	var healed: int = enemy.call("get_eaten")
	heal(healed)
	add_ink(ink_gain)
	for a in _arms_on(enemy):
		_free_arm(a)
	arm.state = Tentacle.IDLE
	arm.length = 0.0
	_squash(Vector2(1.3, 0.8))
	_spawn_ink_burst(Vector2.UP)
	Game.hit_stop(0.06)
	shake(3.0)


## Let go of what this arm holds. If it's being carried, every arm on it lets go;
## otherwise only this one does.
func _release_held(arm: Arm) -> void:
	var held := arm.held
	if not is_instance_valid(held):
		_free_arm(arm)
		return
	var carried := _is_carried(held)
	for a in (_arms_on(held) if carried else [arm] as Array[Arm]):
		_free_arm(a)
	if carried:
		held.call("release_hold")
	if held.has_method("set_arms"):
		held.call("set_arms", _arms_on(held).size())


func _free_arm(arm: Arm) -> void:
	arm.held = null
	arm.eat_t = 0.0
	arm.state = Tentacle.RETRACT
	arm.cd = tentacle_recovery  # short beat before this arm is ready again


## Kresnek's pearl is worth a mask.
func _update_max_health() -> void:
	if Game.has(Abilities.PEARL) == _has_pearl:
		return
	_has_pearl = not _has_pearl
	var more := 1 if _has_pearl else -1
	max_health += more
	health = maxi(1, health + more)
	health_changed.emit(health, max_health)


func heal(amount: int) -> void:
	if amount > 0 and health < max_health:
		health = mini(health + amount, max_health)
		health_changed.emit(health, max_health)


## Just hatched: nearly dead, with ink to heal once (HATCH_INK). After that, you have to eat.
func start_weak() -> void:
	health = 1
	ink = HATCH_INK
	health_changed.emit(health, max_health)
	ink_changed.emit(ink, max_ink)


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


## Tentacles planted on the ground, wall or ceiling we're on. They step along
## with us, pulling us forward: every one makes us faster. They let go when their
## key is pressed again, we get knocked off, or we leave the surface.
func _update_grips(delta: float) -> void:
	_grip_speed = move_toward(_grip_speed, 1.0 + grip_speed_bonus * _grips.size(), 4.0 * delta)
	if state == State.SPAN:
		_update_span_feet(delta)
		return
	if state == State.CORNER or (state == State.LEAN and _lean_turn_t > 0.0):
		for arm in _grips:
			arm.move_foot(delta / 0.1, 12.0)
		return
	if _grips.is_empty() or state == State.HEALING or (state == State.LEAN and _grips.size() < 2):
		return  # leaning out on one arm: it stays where it is
	if state not in [State.NORMAL, State.CLING, State.CEILING, State.LEAN]:
		_end_grips()
		return
	var surface := _surface_dir()
	if surface == Vector2.ZERO:
		_grip_lost_t += delta
		if _grip_lost_t > 0.1:
			_end_grips()
		return
	_grip_lost_t = 0.0
	var along := Vector2.DOWN if surface.x != 0.0 else Vector2.RIGHT
	var speed := velocity.dot(along)
	var heading := signf(speed) if absf(speed) > 30.0 else 0.0
	var spread := 1.5 if state == State.LEAN else 1.0  # longer steps on stretched arms
	for i in _grips.size():
		var arm := _grips[i]
		arm.surface = surface
		var at := (arm.foot_to - global_position).dot(along)
		var rest: float = [14.0, -16.0, 30.0, -32.0][i % 4] * spread
		var step := arm.normal != -surface or absf(at) > 60.0 * spread  # round a corner, or left behind
		if heading == 0.0:
			step = step or absf(at - rest) > 12.0 * spread
		else:
			step = step or at * heading < (-14.0 - 7.0 * i) * spread  # not all at once
			rest = heading * (24.0 * spread + absf(speed) * FOOT_STEP_TIME)
		if step and arm.foot_t >= 1.0:
			_step_to(arm, surface, along * rest)
		arm.move_foot(delta / FOOT_STEP_TIME, 9.0)


## Lift a planted arm over to a new spot, `offset` along the surface from us, or as
## near to that as there's something to hold. If there's nothing it stays put.
func _step_to(arm: Arm, surface: Vector2, offset: Vector2) -> void:
	arm.normal = -surface
	for part: float in [1.0, 0.5, 1.6, 0.0, -0.6, -1.2]:
		var spot := _surface_below(surface, offset * part)
		if spot.is_finite():
			arm.foot_from = arm.anchor
			arm.foot_to = spot
			arm.foot_t = 0.0
			return


func _plant(arm: Arm) -> void:
	arm.state = Tentacle.ATTACHED
	if not arm.grappling:
		arm.surface = _surface_dir()
		arm.anchor = _surface_below(arm.surface, Vector2.ZERO)
		if not arm.anchor.is_finite():
			arm.anchor = global_position + arm.surface * absf(arm.surface.dot(body_size * 0.5))
	arm.grappling = false
	arm.on_hook = false
	arm.planting = false
	arm.foot_to = arm.anchor
	arm.foot_t = 1.0
	arm.normal = Vector2.ZERO  # makes it take its first step right away
	if arm not in _grips:
		_grips.append(arm)
	_grip_lost_t = 0.0
	_down_spent = true


func _unplant(arm: Arm) -> void:
	_grips.erase(arm)
	if arm.state == Tentacle.ATTACHED:
		arm.state = Tentacle.RETRACT
		arm.cd = minf(arm.cd, tentacle_recovery)
	if _grips.is_empty() and state in [State.LEAN, State.SPAN, State.CORNER]:
		state = State.NORMAL
	if _grips.is_empty():
		_turned = Vector2.ZERO


func _end_grips() -> void:
	for arm: Arm in _grips.duplicate():
		_unplant(arm)


func _cancel_tentacles() -> void:
	_grips.clear()
	if is_instance_valid(_latch_target):
		_latch_target.call("set_arms", 0)
	_latch_target = null
	_latch_arms.clear()
	for arm in _arms:
		arm.grappling = false
		if arm.state == Tentacle.HOLD:
			_release_held(arm)
		elif arm.state != Tentacle.IDLE:
			arm.state = Tentacle.RETRACT


# ---------------------------------------------------------------- damage

## `attacker` gets told if the shield stopped it (Crawler.blocked).
func take_damage(amount: int, source_pos: Vector2, attacker: Node = null) -> void:
	if _invuln_t > 0.0 or in_scene or state in [State.FROZEN, State.IN_HOLE, State.DOWN]:
		return
	if _shield_covers(source_pos):
		_block_hit(amount, attacker)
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
	if state in [State.FROZEN, State.DOWN]:
		return
	_cancel_tentacles()
	if _invuln_t <= 0.0 and not in_scene:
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


## Someone bigger pushes past us. We slide aside a little, without losing our hold: along
## the wall or ceiling we're on, never off it, and slower than we can climb against it.
## False if there's nothing to push (in a hole, on the way round a corner...).
func shove(push: Vector2) -> bool:
	if in_scene or state not in [State.NORMAL, State.CLING, State.CEILING]:
		return false
	if state == State.NORMAL and not is_on_floor():
		push *= 0.4  # or you'd never get onto a wall that's full of them
	_shove = (_shove + push).limit_length(shove_most)
	_squash(Vector2(1.3, 0.7) if absf(push.y) > absf(push.x) else Vector2(0.75, 1.25))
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


## Put down somewhere new (coming out of a gate), with the camera already there.
func arrive_at(pos: Vector2) -> void:
	global_position = pos
	_safe_pos = pos
	camera.reset_smoothing()


func _die() -> void:
	if spared:
		state = State.DOWN
		_attack_t = 0.0
		knocked_out.emit()
		return
	died.emit()
	Game.die()


## For enemies that wait for an opening: are you busy, or somewhere you can't easily
## dodge from?
func is_exposed() -> bool:
	if state in [State.HEALING, State.HANG, State.SPAN, State.GRAPPLE] or _is_eating() or _shield_broken_t > 0.0:
		return true
	if _attack_t > 0.0 or _attack_cd > attack_cooldown * 0.5:
		return true  # just swung
	return state == State.NORMAL and not is_on_floor() and velocity.y > 40.0  # coming down


## Just got hurt: flickering, nothing can touch you.
func is_untouchable() -> bool:
	return _invuln_t > 0.0


## Shield up, and facing this way?
func is_guarding(from: Vector2) -> bool:
	return _shield_covers(from)


## Hanging on to this (big) thing with a tentacle?
func is_riding(thing: Node2D) -> bool:
	return state == State.LATCH and _latch_target == thing


func let_go() -> void:
	if state == State.LATCH:
		_end_latch(true)


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount * Settings.get_value("general", "screen_shake", 1.0))


# ---------------------------------------------------------------- helpers

func _tick_timers(delta: float) -> void:
	_coyote_t -= delta
	_jump_buffer_t -= delta
	_wall_lock_t -= delta
	_detach_block_t -= delta
	_control_lock_t -= delta
	_dash_cd -= delta
	_hole_cd -= delta
	_attack_cd -= delta
	_attack_buffer_t -= delta
	_shield_rest_t -= delta
	_shield_broken_t -= delta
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
		if absf(velocity.y) < apex_threshold and _pressed("jump"):
			g *= apex_gravity_mult
	velocity.y += g * delta
	if velocity.y > 0.0:
		velocity.y -= velocity.y * water_drag * delta
	else:
		velocity.y -= velocity.y * rise_drag * delta
	var fastest := max_fall_speed
	for held in _carried():
		if held is Crawler and (held as Crawler).lift > 0.0:
			fastest = minf(fastest, lerpf(max_fall_speed, lifted_fall_speed, (held as Crawler).lift))
	if velocity.y > fastest:
		velocity.y = maxf(fastest, velocity.y - 1500.0 * delta) if fastest < max_fall_speed else fastest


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
		if _last_air_speed > 90.0:
			Puff.bubbles(get_parent(), global_position + Vector2(0, body_size.y * 0.5), 5, Vector2(10, 2))
		if _last_air_speed > 180.0:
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
			if _firm_ground() and not _hazard_nearby():
				_safe_pos = global_position


func _setup_queries() -> void:
	_attack_query.shape = _attack_shape
	_attack_query.collision_mask = LAYER_ENEMIES | LAYER_HAZARDS | LAYER_PROPS | LAYER_BREAKABLE
	_attack_query.collide_with_areas = true
	_attack_query.collide_with_bodies = true
	_tent_shape.radius = tentacle_radius
	_tent_query.shape = _tent_shape
	_tent_query.collision_mask = LAYER_WORLD | LAYER_HOOKS | LAYER_SLICK
	_reach_query.shape = _reach_shape
	_reach_query.collision_mask = LAYER_ENEMIES | LAYER_SNACKS | LAYER_ITEMS | LAYER_PROPS | LAYER_HOOKS
	_cone_query.shape = _cone_shape
	_cone_query.collision_mask = LAYER_ENEMIES | LAYER_SNACKS | LAYER_ITEMS | LAYER_PROPS
	_hazard_shape.size = body_size + Vector2(48, 16)
	_hazard_query.shape = _hazard_shape
	_hazard_query.collision_mask = LAYER_HAZARDS
	_hazard_query.collide_with_areas = true
	_hazard_query.collide_with_bodies = false
	_spike_query.collision_mask = LAYER_HAZARDS
	_spike_query.collide_with_areas = true
	_spike_query.collide_with_bodies = false
	_prick_shape.radius = 8.0
	_prick_query.shape = _prick_shape
	_prick_query.collision_mask = LAYER_HAZARDS
	_prick_query.collide_with_areas = true
	_prick_query.collide_with_bodies = false
	_body_shape.size = body_size
	_body_query.shape = _body_shape
	_body_query.collision_mask = LAYER_WORLD | LAYER_SLICK
	_ray_query.collision_mask = LAYER_WORLD
	_snack_query.shape = _body_shape
	_snack_query.collision_mask = LAYER_SNACKS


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


## Solid on both sides, so we don't come back half over an edge.
func _firm_ground() -> bool:
	for side: float in [-1.0, 1.0]:
		var at := global_position + Vector2(side * (body_size.x * 0.5 + EDGE_ROOM), 0.0)
		_firm_query.from = at
		_firm_query.to = at + Vector2(0.0, body_size.y * 0.5 + 8.0)
		if get_world_2d().direct_space_state.intersect_ray(_firm_query).is_empty():
			return false
	return true


func _hazard_nearby(at := global_position) -> bool:
	_hazard_query.transform = Transform2D(0.0, at)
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


## Grippable wall/ceiling. Slick ones never are: you hang off those (_state_lean).
## Planks are one-way, so they never count here. Walls that break don't either: you'd
## stick to them, facing away, when all you want is to hit them.
func _touching_wall(dir: int) -> bool:
	var col := move_and_collide(Vector2(dir * 2.0, 0.0), true)
	return col != null and not col.get_collider() is Breakable and _surface_kind(Vector2(dir * 2.0, 0.0)) == 1


func _touching_ceiling() -> bool:
	return _surface_kind(Vector2(0.0, -2.0)) == 1


func _on_slick_floor() -> bool:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y < -0.7:
			var obj := c.get_collider() as CollisionObject2D
			return obj != null and (obj.collision_layer & LAYER_SLICK) != 0
	return false


# Every key we look at goes through these, so a cutscene can take them away.

func _pressed(action: StringName) -> bool:
	return not in_scene and Input.is_action_pressed(action)


func _tapped(action: StringName) -> bool:
	return not in_scene and Input.is_action_just_pressed(action)


func _axis(less: StringName, more: StringName) -> float:
	return 0.0 if in_scene else Input.get_axis(less, more)


func _key_x() -> int:
	var x := _axis("move_left", "move_right")
	if absf(x) < 0.3:
		return 0
	return 1 if x > 0.0 else -1


## Left/right as -1, 0 or 1. A key that just brought us round a corner doesn't
## count until it's released (see _turned).
func _input_x() -> int:
	var x := _key_x()
	return 0 if x != 0 and x == int(_turned.x) else x


func _input_y() -> int:
	var y := _key_y()
	return 0 if y != 0 and y == int(_turned.y) else y


## Down as a deliberate press: on a stick it must be the main direction,
## so walking with a slightly tilted stick doesn't count.
func _down_held() -> bool:
	var y := _axis("move_up", "move_down")
	var x := _axis("move_left", "move_right")
	return y > 0.5 and y >= absf(x) * 0.9


func _key_y() -> int:
	var y := _axis("move_up", "move_down")
	if absf(y) < 0.3:
		return 0
	return 1 if y > 0.0 else -1


# ---------------------------------------------------------------- visuals

func _squash(amount: Vector2) -> void:
	visual.scale = amount


func _show_slash() -> void:
	var size := _attack_size(_attack_dir)
	var center := _attack_dir * ATTACK_REACH
	var points := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		points.append(center + Vector2(cos(a) * size.x * 0.5, sin(a) * size.y * 0.5))
	slash.polygon = points
	slash.visible = true
	_slash_t = SLASH_FADE_TIME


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

	_dust_ramp = Gradient.new()
	_dust_ramp.offsets = PackedFloat32Array([0.0, 1.0])
	_dust_ramp.colors = PackedColorArray([Color(0.75, 0.8, 0.85, 0.55), Color(0.75, 0.8, 0.85, 0.0)])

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
	var p := _make_ink_particles()
	p.color_ramp = _dust_ramp
	p.amount = 10
	p.lifetime = 0.5
	p.direction = Vector2.UP
	p.spread = 80.0
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 90.0
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.5
	Puff.burst(p, get_parent(), global_position + Vector2(0.0, body_size.y * 0.5))


## A gust of ink sprayed out behind the dash.
func _spawn_ink_burst(direction: Vector2) -> void:
	Puff.bubbles(get_parent(), global_position, 8, body_size * 0.4)
	var p := _make_ink_particles()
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
	Puff.burst(p, get_parent(), global_position)


func _update_visuals(delta: float) -> void:
	var shape := Vector2(0.8, 1.2) if _push_t > 0.0 and state == State.NORMAL else Vector2.ONE  # stretches into a jump
	visual.scale = visual.scale.lerp(shape, minf(1.0, 14.0 * delta))

	# Hang upside down on ceilings (Visual's origin is at the feet)
	var upside_down := state == State.CEILING or (state == State.HEALING and _heal_return == State.CEILING)
	var tilt := 0.0
	if state == State.SPAN:
		tilt = clampf(velocity.x * 0.0022, -0.4, 0.4) if _span_axis == Vector2.RIGHT else clampf(velocity.x * 0.0006, -0.2, 0.2) + clampf(velocity.y * 0.001, -0.2, 0.2)
	_tilt = lerpf(_tilt, tilt, minf(1.0, 16.0 * delta))
	visual.rotation = PI if upside_down else PI * 0.5 if state == State.DOWN else _tilt
	visual.position = Vector2(0, 20).rotated(visual.rotation)
	eye.position.x = 5.0 * facing * (-1.0 if upside_down else 1.0)

	var alpha := 1.0
	_cut_hint.visible = state == State.CAUGHT and _fling_to == Vector2.INF
	if _invuln_t > 0.0 and state not in [State.FROZEN, State.CAUGHT, State.DOWN]:
		alpha = 0.35 if fmod(_invuln_t, 0.12) < 0.06 else 1.0
	elif state == State.FROZEN:
		alpha = 0.3
	var winding_up := state == State.DASH and _dash_windup_left > 0.0
	var tint := Color(0.45, 0.4, 0.55) if winding_up else Color.WHITE
	if state == State.HEALING:
		tint = Color.WHITE.lerp(Color(1.7, 1.3, 1.7), _heal_t / heal_time)  # glows as the heal charges
	visual.modulate = Color(tint.r, tint.g, tint.b, alpha)
	_ink_trail.emitting = state == State.DASH and not winding_up

	shield.modulate = shield.modulate.lerp(Color.WHITE, minf(1.0, 10.0 * delta))
	if _slash_t > 0.0:
		_slash_t -= delta
		slash.modulate.a = _slash_t / SLASH_FADE_TIME
	else:
		slash.visible = false

	# Camera: look a little ahead of the octopus, plus screen shake
	var look := Vector2(facing * 40.0 + clampf(velocity.x * 0.1, -30.0, 30.0),
		clampf((velocity.y - 150.0) * 0.15, 0.0, 70.0))  # peek down on long falls
	if watch != Vector2.INF:
		look = (watch - global_position) * (1.0 if in_scene else 0.5)
	camera.position = camera.position.lerp(look, minf(1.0, 2.5 * delta))
	if _shake > 0.0:
		camera.offset = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
		_shake = maxf(0.0, _shake - 30.0 * delta)
	else:
		camera.offset = Vector2.ZERO
