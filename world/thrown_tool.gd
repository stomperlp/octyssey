class_name ThrownTool
extends Pebble
## A tool out of its slot: in an arm that's about to throw it, in flight, or lying around
## until a tentacle fetches it. Which arm fetches it doesn't matter: it always goes back into
## its own slot (see Carrying.draw_tool and put_back). It can't get lost: where nobody can
## get at it, it comes back by itself. And the slot is only kept free as long as you're in
## this room, so leaving it, or dying, brings the tool back too.
## It hits like a pebble, but doesn't break.

const SIZE := 10.0  # matches the circle in thrown_tool.tscn
const GROUP := &"thrown_tools"
const GLINT_TIME := 1.6  # lying around, it lights up this often

var tool := Tools.SLASH  ## set before it's added
var player: Player  ## whose it is. Set before it's added
var in_hand := true  # drawn, but not thrown yet
var _has_hit := false  # this throw
var _glint_t := 0.0

@onready var _visual: Sprite2D = $Visual


func _ready() -> void:
	super()
	remove_from_group("pebbles")  # nobody else picks it up
	add_to_group(GROUP)
	mass = 1.0
	icon = Tools.icon(tool)
	_visual.texture = icon


func _physics_process(delta: float) -> void:
	super(delta)
	_glint_t = 0.0 if _held or _thrown else _glint_t + delta
	_visual.modulate = Color.WHITE * (1.0 + 0.7 * maxf(0.0, sin(_glint_t / GLINT_TIME * TAU)))
	_visual.modulate.a = 1.0
	var level := get_parent() as Level
	if level != null and not _held and not level.terrain.get_bounds().grow(SIZE).has_point(global_position):
		come_back()


## Into its slot, wherever it is right now.
func come_back() -> void:
	if is_queued_for_deletion():
		return
	Puff.bubbles(get_parent(), global_position, 6)
	queue_free()
	player.carrying.put_back(tool)


func throw(velocity: Vector2, by: Node2D = null) -> void:
	in_hand = false
	_has_hit = false
	super(velocity, by)


## Dropped before it was thrown (you got hurt, say): then it never left. Dropped while an arm
## was fetching it, it stays where it is.
func release_hold() -> void:
	super()
	if in_hand:
		come_back()


## Fetching it, it comes straight to you, like items do.
func can_be_eaten() -> bool:
	return not in_hand


func lost_in_spikes(spikes: Area2D) -> void:
	await get_tree().create_timer(LOST_AFTER, false, true).timeout
	if is_inside_tree() and not _held and is_instance_valid(spikes) and spikes.overlaps_body(self):
		come_back()


func shatter() -> void:
	pass


func half_size() -> Vector2:
	return Vector2(SIZE, SIZE)


func drawn_rect(_side := 0) -> Rect2:
	return Rect2(-SIZE, -SIZE, SIZE * 2.0, SIZE * 2.0)


func throw_speed_mult() -> float:
	return 1.15


func throw_charge_time() -> float:
	return Tools.INFO[tool]["windup"]


## One throw, one hit. Then it bounces off and sinks.
func _on_body_entered(body: Node) -> void:
	var v := _flight_velocity if _flight_velocity.length() > linear_velocity.length() else linear_velocity
	if v.length() > 60.0 and not _held:
		Puff.silt(get_parent(), global_position + Vector2(0, SIZE * 0.7), 5, half_size() * 0.6)
	if not _thrown or _has_hit or v.length() < MIN_HIT_SPEED:
		return
	if body is Breakable or body.has_method("take_hit"):
		_has_hit = true
		_hit.call_deferred(body, v)  # (whatever it does to them, not in the middle of the physics)


func _hit(body: Variant, v: Vector2) -> void:
	if not _held:
		_set_thrown(false)
		linear_velocity = Vector2(-v.x * 0.25, -110.0)
	if not is_instance_valid(body):
		return
	if body is Breakable:
		(body as Breakable).strike(Tools.INFO[tool]["breaks"])
	else:
		body.call("take_hit", Debug.hit(Tools.thrown_damage(tool)), v.normalized())
		Game.hit_stop(0.04)
