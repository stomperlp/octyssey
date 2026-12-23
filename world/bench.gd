class_name Bench
extends Spot
## A slab of rock to make things on, with a stone for a hammer. Shows what can be made
## (CraftMenu), and what you pick is hammered into shape (Forge). Its origin is on the floor.
## It's just a rock once there's nothing left to make.


func _ready() -> void:
	super()
	Game.unlocks_changed.connect(_look)
	_look()


func _look() -> void:
	on = Recipes.anything_left()


func _use(by: Player) -> void:
	while is_inside_tree():
		var what: StringName = await CraftMenu.choose(owner, by)
		if what == &"" or await Forge.work(owner, by, what):
			return
