class_name Pearls
extends Item
## A little heap of pearls. The ones an enemy drops (drop) are loose: they sink to the
## ground, and nobody remembers them.

const SINK_SPEED := 110.0

@export var amount := 10  ## how many pearls
@export var remembered_as := &""  ## something else in the room wants to know it's gone; empty: like any other item

var _loose := false


## Out of a dead enemy.
static func drop(room: Node, at: Vector2, how_many: int) -> void:
	var pearls := (load("res://world/pearls.tscn") as PackedScene).instantiate() as Pearls
	pearls._loose = true
	pearls.amount = how_many
	pearls.position = at
	pearls._drift = Vector2(randf_range(-40.0, 40.0), -130.0)
	room.add_child.call_deferred(pearls)


func _ready() -> void:
	super()
	if not _loose:
		return
	collision_mask = Player.LAYER_WORLD | Player.LAYER_ONEWAY | Player.LAYER_SLICK
	var box := RectangleShape2D.new()
	box.size = Vector2(12.0 * amount, 12.0)
	($CollisionShape2D as CollisionShape2D).shape = box
	for part in $Visual.get_children():
		part.queue_free()
	for i in amount:
		var pearl := PearlShower.picture()
		pearl.position.x = 12.0 * (i - (amount - 1) * 0.5)
		$Visual.add_child(pearl)


func _physics_process(delta: float) -> void:
	if not _loose or _held:
		super(delta)
		return
	_drift.x = Water.ease_to(_drift.x, 0.0, Water.DRIFT_DRAG, delta)
	_drift.y = Water.sink(_drift.y, SINK_SPEED, 300.0, delta)
	if move_and_collide(Vector2(_drift.x * delta, 0.0)) != null:
		_drift.x = 0.0
	if move_and_collide(Vector2(0.0, _drift.y * delta)) != null:
		_drift.y = 0.0


func was_taken() -> bool:
	return Game.recall(remembered_as, false) if remembered_as != &"" else super()


func _remember() -> void:
	if remembered_as != &"":
		Game.remember(remembered_as, true)
	else:
		super()


func _take(by: Player) -> void:
	PearlShower.pay(by, by.global_position, amount)
