class_name Guppy
extends Creature
## The first thing that hurts: a little fish that swims back and forth and never minds
## you. It's so small that you can eat it right away, without weakening it first.


func _animate(_delta: float) -> void:
	visual.scale.x = absf(visual.scale.x) * _dir
