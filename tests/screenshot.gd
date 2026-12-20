extends Node
## Renders the room with the hitbox overlay on and saves a PNG.
## Usage: godot --path . res://tests/screenshot.tscn -- <out.png>
func _ready() -> void:
	var out := "user://hitboxes.png"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var level: Node = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(level)
	await _f(10)
	var player: Player
	for c in level.get_children():
		if c is Player: player = c
	player.health = 99
	Game.hitboxes_toggled.emit()
	# Stand near the start-area crawler spot with a fresh crawler and a snack in view
	var crawler: Node2D = (load("res://enemies/crawler.tscn") as PackedScene).instantiate()
	crawler.position = Vector2(11 * 32, 23 * 32 - 11.5)
	level.add_child(crawler)
	player.global_position = Vector2(8 * 32, 23 * 32 - 21)
	player.facing = 1
	await _f(40)
	Input.action_press("attack")
	await _f(2)
	Input.action_release("attack")
	await _f(3)
	get_viewport().get_texture().get_image().save_png(out)
	await _f(30)
	player.facing = -1
	Input.action_press("tentacle_1")
	await _f(3)
	get_viewport().get_texture().get_image().save_png(out.replace(".png", "_tentacle.png"))
	Input.action_release("tentacle_1")
	get_tree().quit()

func _f(n: int) -> void:
	for i in n: await get_tree().physics_frame
