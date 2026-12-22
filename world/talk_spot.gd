class_name TalkSpot
extends Spot
## Stand here and press up to talk. Whoever is there does the talking: connect to
## `talked`. Place talk_spot.tscn with its origin on the floor.

signal talked


func _use(_by: Player) -> void:
	talked.emit()
