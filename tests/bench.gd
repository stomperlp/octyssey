extends Node
## Quick perf check: physics time per frame and node count in the test room.
func _ready() -> void:
	var level: Node = (load("res://tests/test_room.tscn") as PackedScene).instantiate()
	add_child(level)
	for i in 60: await get_tree().physics_frame
	var total := 0.0
	var worst := 0.0
	Input.action_press("move_right")
	for i in 300:
		await get_tree().physics_frame
		var t := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		total += t
		worst = maxf(worst, t)
	Input.action_release("move_right")
	print("nodes: %d   physics avg %.3f ms, worst %.3f ms (budget 16.7 ms)" % [
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), total / 300.0, worst])
	get_tree().quit()
