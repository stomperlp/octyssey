class_name Spikes
extends Area2D
## Hazard. Player: costs a mask and sends them back to the last safe ground.
## Enemies: take damage and get bounced up (so they don't die instantly).
## Being in the "pogo" group means a down-slash bounces off it.

@export var enemy_damage := 4  ## one nail hit's worth


func _ready() -> void:
	collision_layer = Player.LAYER_HAZARDS
	collision_mask = Player.LAYER_PLAYER | Player.LAYER_ENEMIES
	add_to_group("pogo")
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		(body as Player).hit_hazard()
	elif body.has_method("take_hit"):
		body.call("take_hit", enemy_damage, Vector2.UP)
