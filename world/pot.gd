class_name Pot
extends Pebble
## Something made of clay (or a basket) that lies on the sea floor. Light ones are like pebbles:
## pick them up, throw them, slash them. Heavier ones have to be wound up for a far throw, and
## what's `brittle` breaks when it hits something hard. Broken ones stay broken until you leave
## the room.
## Into a big one (`shelter`) fish slip when you come close, see Fish.
## The looks and sizes are in world/cup.tscn, jug.tscn, creel.tscn (a basket) and amphora.tscn. In all of
## them the origin is in the middle and the opening is at the top.

const BREAK_SPEED := 170.0
const SHELTERS := &"shelters"
const TINTS: Array[Color] = [Color.WHITE, Color(0.86, 0.82, 0.78), Color(1.0, 0.88, 0.76), Color(0.78, 0.8, 0.82)]

@export var size := Vector2(18, 20)  ## upright
@export var heft := 0.5  ## a pebble is 0.5, a boulder 2
@export var charge := 0.0  ## seconds to wind up for a full throw. 0: flies at once
@export var brittle := false
@export var shelter := false
@export_range(0, 50) var look := 0  ## another one of the same kind


func _ready() -> void:
	super()
	mass = heft
	($Visual as Node2D).modulate = TINTS[look % TINTS.size()]
	if look % 2 == 1:
		($Visual as Node2D).scale.x = -1.0
	if shelter:
		add_to_group(SHELTERS)


func grows_back() -> bool:
	return false


func throw_charge_time() -> float:
	return charge


func throw_speed_mult() -> float:
	return THROW_BOOST if charge <= 0.0 else 1.0


## However it's turned right now.
func half_size() -> Vector2:
	var around := size.x * 0.5
	if size.y <= size.x:
		return size * 0.5
	return Vector2(around, around) + Vector2(absf(sin(rotation)), absf(cos(rotation))) * (size.y * 0.5 - around)


func drawn_rect(_side := 0) -> Rect2:
	return Rect2(-half_size(), half_size() * 2.0)


## Where something small gets in, `deep` px inside.
func mouth(deep := 0.0) -> Vector2:
	return to_global(Vector2(0.0, -size.y * 0.5 + deep))


## Can something hide in here right now?
func is_quiet() -> bool:
	return not is_held() and not is_flying() and not is_queued_for_deletion() and linear_velocity.length() < 60.0


func _on_body_entered(body: Node) -> void:
	var speed := maxf(_flight_velocity.length(), linear_velocity.length())
	var was_thrown := _thrown
	super(body)
	if brittle and was_thrown and speed >= BREAK_SPEED:
		shatter.call_deferred()


func _show_bits() -> void:
	Puff.rubble(get_parent(), global_position, ($Visual as Polygon2D).color * ($Visual as Node2D).modulate, 7 if heft < 1.0 else 14, half_size() * 0.7)
