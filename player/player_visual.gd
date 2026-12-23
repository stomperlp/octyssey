class_name PlayerVisual
extends Node2D
## How the octopus looks: which way up it is, squashing, tints, its ink and bubbles, and the
## key above it when something has caught it. The placeholder art is the nodes below this
## one: replace them with your own sprites. (The arms draw themselves, see Arm.)
## The body must not wobble or lean while you move: you look at it all the time, and it
## makes people motion sick.

const State := Player.State
const WAKE_SPEED := 330.0  # faster than this we leave bubbles behind
const INK_COLORS: PackedColorArray = [Color(0.04, 0.02, 0.07, 0.95), Color(0.07, 0.04, 0.11, 0.6), Color(0.1, 0.05, 0.15, 0.0)]

var _tilt := 0.0
var _ink_ramp := Gradient.new()
var _ink_trail: CPUParticles2D  # while dashing
var _wake: CPUParticles2D  # bubbles behind us when we're fast
var _silt: CPUParticles2D  # kicked up by running
var _key_hint := Label.new()  # the key to press now: to get loose, or to climb

@onready var _player: Player = get_parent()
@onready var _eye: Node2D = $Eye


## Called by the Player when it's ready: these are its children, not ours, or they'd turn
## and squash along with the body.
func set_up() -> void:
	_set_up_ink()
	_set_up_key_hint()


func update(delta: float) -> void:
	var state := _player.state
	var velocity := _player.velocity
	var shape := Vector2(0.8, 1.2) if _player._push_t > 0.0 and state == State.NORMAL else Vector2.ONE  # stretches into a jump
	if _player._diving:
		shape = Vector2(0.82, 1.18)
	scale = scale.lerp(shape, 1.0 - exp(-14.0 * delta))

	# Hang upside down on ceilings (our origin is at the feet)
	var upside_down := state == State.CEILING or (state == State.HEALING and _player._heal_return == State.CEILING)
	var tilt := 0.0
	if state == State.SPAN and _player.grips.span_axis == Vector2.RIGHT:
		tilt = clampf(velocity.x * 0.0022, -0.4, 0.4)
	elif state == State.SPAN:
		tilt = clampf(velocity.x * 0.0006, -0.2, 0.2) + clampf(velocity.y * 0.001, -0.2, 0.2)
	_tilt = lerpf(_tilt, tilt, minf(1.0, 16.0 * delta))
	rotation = PI if upside_down else PI * 0.5 if state == State.DOWN else _tilt
	position = Vector2(0, 20).rotated(rotation)
	_eye.position.x = 5.0 * _player.facing * (-1.0 if upside_down else 1.0)

	var winding_up := state == State.DASH and _player._dash_windup_left > 0.0
	modulate = _tint(winding_up)
	_ink_trail.emitting = state == State.DASH and not winding_up
	_wake.emitting = _player.get_real_velocity().length() + _player._dash_rest.length() > WAKE_SPEED or _player.is_flung()
	_silt.emitting = state == State.NORMAL and _player.is_on_floor() and absf(velocity.x) > _player.run_speed * 0.7
	_key_hint.visible = (state == State.CAUGHT and not _player.is_flung()) or (state == State.CLING and _player.hangs_there_lost())


func _tint(winding_up: bool) -> Color:
	var tint := Color(0.45, 0.4, 0.55) if winding_up else Color.WHITE
	if _player.state == State.HEALING:
		tint = Color.WHITE.lerp(Color(1.7, 1.3, 1.7), _player._heal_t / _player.heal_time)  # glows as the heal charges
	if _player.state == State.FROZEN:
		tint.a = 0.3
	elif _player.is_untouchable() and _player.state not in [State.CAUGHT, State.DOWN]:
		tint.a = 0.35 if fmod(_player._invuln_t, 0.12) < 0.06 else 1.0
	else:
		tint.a = 1.0
	return tint


## Pushed out of shape for a moment.
func squash(amount: Vector2) -> void:
	scale = amount


func show_key(key: String) -> void:
	_key_hint.text = key


## A gust of ink, sprayed out behind a dash for example.
func ink_burst(direction: Vector2) -> void:
	Puff.bubbles(_player.get_parent(), _player.global_position, 8, _player.body_size * 0.4)
	var ink := _make_ink()
	ink.amount = 28
	ink.lifetime = 0.7
	ink.direction = direction
	ink.spread = 40.0
	ink.initial_velocity_min = 60.0
	ink.initial_velocity_max = 240.0
	ink.damping_min = 250.0
	ink.damping_max = 400.0
	ink.scale_amount_min = 0.4
	ink.scale_amount_max = 1.1
	Puff.burst(ink, _player.get_parent(), _player.global_position)


func _set_up_ink() -> void:
	_ink_ramp.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	_ink_ramp.colors = INK_COLORS

	_ink_trail = _make_ink()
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
	_player.add_child(_ink_trail)

	_wake = Puff.trail(_player)
	_silt = CPUParticles2D.new()
	Puff.style_silt(_silt)
	_silt.amount = 8
	_silt.local_coords = false
	_silt.emitting = false
	_silt.position.y = _player.body_size.y * 0.5
	_silt.initial_velocity_max = 35.0
	_player.add_child(_silt)


func _make_ink() -> CPUParticles2D:
	var ink := CPUParticles2D.new()
	ink.texture = Puff.blob()
	ink.color_ramp = _ink_ramp
	ink.local_coords = false
	ink.gravity = Vector2(0, -25)  # it drifts up a little in the water
	ink.damping_min = 60.0
	ink.damping_max = 140.0
	ink.z_index = -1
	return ink


func _set_up_key_hint() -> void:
	_key_hint.position = Vector2(-40, -62)
	_key_hint.size = Vector2(80, 26)
	_key_hint.pivot_offset = _key_hint.size * 0.5
	_key_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_key_hint.add_theme_font_size_override("font_size", 20)
	_key_hint.add_theme_constant_override("outline_size", 6)
	_key_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_key_hint.visible = false
	_key_hint.z_index = 5
	_player.add_child(_key_hint)
	var beat := _key_hint.create_tween().set_loops()
	beat.tween_property(_key_hint, "scale", Vector2.ONE * 1.35, 0.1)
	beat.tween_property(_key_hint, "scale", Vector2.ONE, 0.1)
