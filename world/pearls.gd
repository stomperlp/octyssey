class_name Pearls
extends Item
## A little heap of pearls to pull in with a tentacle, once per saved game.

@export var amount := 10
@export var remembered_as := &""  ## empty: by the level and its name


func _ready() -> void:
	super()
	if Game.recall(_fact(), false):
		reachable = false
		queue_free()


func _take(by: Player) -> void:
	Game.remember(_fact(), true)
	PearlShower.pay(by, by.global_position, amount)
	queue_free()


func _fact() -> StringName:
	return remembered_as if remembered_as != &"" else super()
