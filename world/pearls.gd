class_name Pearls
extends Area2D
## A little heap of pearls: touch it and they're yours, once per saved game. Its origin is
## on the floor.

@export var amount := 10


func _ready() -> void:
	collision_layer = 0
	collision_mask = Player.LAYER_PLAYER
	if Game.recall(_fact(), false):
		queue_free()
		return
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if body is Player and not is_queued_for_deletion():
		Game.remember(_fact(), true)
		PearlShower.pay.call_deferred(body as Player, global_position + Vector2(0, -10), amount)
		queue_free()


func _fact() -> StringName:
	return StringName("took %s %s" % [owner.scene_file_path.get_file() if owner != null else "", name])
