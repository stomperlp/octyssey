class_name Bench
extends Spot
## A slab of rock to make things on, with a stone for a hammer: see Forge. Its origin is on
## the floor. It's just a rock once there's nothing left to make.


func _ready() -> void:
	super()
	Game.unlocks_changed.connect(_look)
	_look()


func _look() -> void:
	on = Recipes.next() != &""


func _use(by: Player) -> void:
	Forge.work(owner, by)
