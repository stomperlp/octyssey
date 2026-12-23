class_name Water
## How things move under water, all in one place. Water slows whatever moves, the faster
## the more, so nothing keeps its speed or stops dead. Things sink at a steady speed that
## depends on how heavy they are, bubbles rise and silt hangs around.
## (How you move yourself is tuned in player.tscn. Pebbles and rocks are moved by the
## physics engine: see Pebble and Rock.)

# How fast things sink in the end, in pixels per second. You: about 245
const SNACK_SINK := 65.0
const ENEMY_SINK: Array[float] = [140.0, 175.0, 210.0, 250.0, 290.0]  # Creature.Weight, TINY to HUGE

# How quickly speed is lost, see drag()
const DRIFT_DRAG := 2.2  # let go, adrift
const GLIDE_DRAG := 1.0  # thrown
const SHOVED_DRAG := 9.0  # knocked about with its feet on the ground
const KNOCKED_DRAG := 4.0  # ...and in mid-water
const RISE_DRAG := 0.5  # on the way up: hardly any, or nothing would get off the ground

const TUG_TIME := 0.18  # an arm that has just caught something: first a tug, then it comes along
const HOMING := 7.0  # how hard something is drawn back to where it belongs
const ADRIFT := &"adrift"  # group: things light enough to be moved by the water, with a nudge(push)


## What's left of `velocity` after the water slowed it down. `amount` 1 takes about two
## thirds of it within a second, 2 within half a second and so on.
static func drag(velocity: Vector2, amount: float, delta: float) -> Vector2:
	return velocity * exp(-amount * delta)


## Eases `speed` toward `target` in the same way.
static func ease_to(speed: float, target: float, amount: float, delta: float) -> float:
	return lerpf(target, speed, exp(-amount * delta))


## The speed down of something that `gravity` pulls at, settling at `fastest`.
static func sink(speed: float, fastest: float, gravity: float, delta: float) -> float:
	if speed < 0.0:
		return speed * exp(-RISE_DRAG * delta) + gravity * delta
	return ease_to(speed, fastest, gravity / fastest, delta)


## move_and_slide() in water that moves too, at `flow` (see Current). `velocity` stays the
## body's own, without the flow. What it runs into only takes the speed that went in there.
static func move_with(body: CharacterBody2D, flow: Vector2) -> void:
	if flow == Vector2.ZERO:
		body.move_and_slide()
		return
	var own := body.velocity
	var both := own + flow
	body.velocity = both
	body.move_and_slide()
	for axis in 2:
		if absf(body.velocity[axis] - both[axis]) > 1.0 and signf(own[axis]) == signf(both[axis]):
			own[axis] = 0.0
	body.velocity = own


## How far something caught by an arm moves this frame, `to` pointing to where the arm
## wants it.
static func reel(to: Vector2, held_time: float, delta: float) -> Vector2:
	var pull := lerpf(0.15, 1.0, smoothstep(0.0, TUG_TIME, held_time))
	return (to * minf(1.0, 16.0 * delta) * pull).limit_length(900.0 * delta)


## The speed of something drifting back to where it belongs (`to` points there). It goes a
## little too far and settles.
static func home_in(velocity: Vector2, to: Vector2, delta: float) -> Vector2:
	return drag(velocity + to * HOMING * delta, DRIFT_DRAG * 1.5, delta)


## Something big moves through the water: small things within `reach` of it are pushed
## away, by up to `speed`.
static func stir(by: Node2D, reach: float, speed: float) -> void:
	for thing: Node2D in by.get_tree().get_nodes_in_group(ADRIFT):
		var away := thing.global_position - by.global_position
		var near := 1.0 - away.length() / reach
		if near > 0.0:
			thing.call("nudge", away.normalized() * near * speed)
