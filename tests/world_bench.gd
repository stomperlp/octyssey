extends Node
## What a room costs: how long it takes to load, how much memory it needs, and how long each
## frame takes while you fly all the way through it. For every room, or only those you name:
##   godot --headless --fixed-fps 60 --path . res://tests/world_bench.tscn -- [reef cave_exit ...]
## (--fixed-fps, so it doesn't wait between frames. Without --headless you also see what the
## pictures take.) Numbers, not checks: how fast it is depends on the computer.

const SPEED := 1400.0  # flying through: much faster than anybody swims


func _ready() -> void:
	get_tree().current_scene = null
	await get_tree().process_frame
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rooms: Array = Array(OS.get_cmdline_user_args())
	if rooms.is_empty():
		rooms = WorldMap.ROOMS.keys().map(func(file: String) -> String: return file.get_basename())
	Game.new_game()
	while Game.is_travelling():  # to the first room
		await get_tree().process_frame
	if get_tree().current_scene != null:
		get_tree().current_scene.free()
	Game.unlock_everything()
	for room: String in rooms:
		await _measure(room)
	get_tree().quit()


func _measure(room: String) -> void:
	var path := "res://levels/%s.tscn" % room
	var memory := OS.get_static_memory_usage()
	var video := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	var t := Time.get_ticks_usec()
	var scene := load(path) as PackedScene
	var loading := Time.get_ticks_usec() - t
	t = Time.get_ticks_usec()
	var level := scene.instantiate() as Level
	var making := Time.get_ticks_usec() - t
	t = Time.get_ticks_usec()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var entering := Time.get_ticks_usec() - t
	for i in 60:
		await get_tree().physics_frame
	var bounds := level.terrain.get_bounds()
	var player := level.player
	player.set_physics_process(false)
	Debug.invulnerable = true
	var times: Array[float] = []
	var jumps := 0.0  # the slowest frame after being put somewhere else: that happens behind a black screen
	var most := 0
	var pictures := 0.0  # at most
	for row in 3:
		var y := bounds.position.y + bounds.size.y * (0.25 + 0.3 * row)
		for i in int(bounds.size.x / SPEED * 60.0):
			player.global_position = Vector2(bounds.position.x + i * SPEED / 60.0, y)
			var before := Time.get_ticks_usec()
			await get_tree().process_frame
			var took := (Time.get_ticks_usec() - before) / 1000.0
			if i < 3:
				jumps = maxf(jumps, took)
			else:
				times.append(took)
			pictures = maxf(pictures, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) - video)
			most = maxi(most, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	times.sort()
	var sum := 0.0
	for one in times:
		sum += one
	print("%-13s load %4.0f ms, make %4.0f, enter %4.0f | %5d nodes at most, %5.1f MB, pictures %5.1f MB | frame %.2f ms, slowest 1 %% %.2f, slowest %.1f, after a jump %.1f" % [
		room, loading / 1000.0, making / 1000.0, entering / 1000.0, most, (OS.get_static_memory_usage() - memory) / 1048576.0,
		pictures / 1048576.0,
		sum / times.size(), times[int(times.size() * 0.99)], times[-1], jumps])
	level.free()
	await get_tree().process_frame
