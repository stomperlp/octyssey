class_name ScoreBoard
extends Node2D
## A sign with names and scores. Its origin is on the floor, or if it `hangs`, that far below it.

const YOURS := Color(1.0, 0.7, 0.85)
const OTHERS := Color(0.85, 0.82, 0.75)
const WIDTH := 148.0
const LINE := 18.0

@export var title := "Most hoops"
@export var hangs := false  ## from the ceiling, instead of standing on posts

@onready var _lines: Node2D = $Lines


func _ready() -> void:
	($Title as Label).text = title
	if hangs:
		($Posts as Node2D).position.y = -166.0  # they're above it now


## `scores`: name -> score. `you` is the one to highlight; a score of 0 shows as a dash.
## The best is on top, unless you want them in the order they come in.
func show_scores(scores: Dictionary, you := "", best_first := true) -> void:
	for old in _lines.get_children():
		old.queue_free()
	var names := scores.keys()
	if best_first:
		names.sort_custom(func(a: String, b: String) -> bool: return scores[a] > scores[b])
	for i in names.size():
		var who: String = names[i]
		var color := YOURS if who == you else OTHERS
		_add(who, i, HORIZONTAL_ALIGNMENT_LEFT, color)
		_add(str(scores[who]) if scores[who] > 0 else "–", i, HORIZONTAL_ALIGNMENT_RIGHT, color)


func _add(text: String, line: int, side: HorizontalAlignment, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.position = Vector2(-WIDTH * 0.5, line * LINE)
	label.size = Vector2(WIDTH, LINE)
	label.horizontal_alignment = side
	label.modulate = color
	label.add_theme_font_size_override("font_size", 14)
	_lines.add_child(label)
