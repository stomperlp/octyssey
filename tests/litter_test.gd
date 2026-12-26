extends TestCase
## Checks what people left in the sea: cups and jars to throw, fish that hide in the big ones,
## rings in the nets, cloth that gets out of the way. And looking around. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/litter_test.tscn

const FLOOR := 23 * 32

var level: Level
var player: Player


func _ready() -> void:
	level = (load("res://tests/test_room.tscn") as PackedScene).instantiate()
	add_child(level)
	player = level.player
	for thing in level.get_children():
		if thing is Creature or thing is Pebble or thing is Snack:
			thing.free()
	await frames(30)
	for slot in 4:
		Game.equip(slot, [Tools.SHIELD, Tools.SLASH, Tools.NONE, Tools.NONE][slot])
	await _vessels()
	await _breaking()
	await _fish()
	await _rings()
	await _cloth()
	await _looking()
	finish()


func _vessels() -> void:
	print("  -- vessels --")
	for kind: String in ["cup", "creel", "jug", "amphora"]:
		await _stand(8)
		var pot := _put(kind, 10.0)
		await frames(40)
		check("%s: lies on the floor" % kind, absf(pot.global_position.y + pot.half_size().y - FLOOR) < 9.0 and pot.linear_velocity.length() < 12.0)
		await _grab(pot)
		check("...can be picked up", player.grabbed_by(2) == pot)
		var from := pot.global_position.x
		if pot.charge <= 0.0:
			await tap("arm_3")
			check("...and flies at once", pot.is_flying() and not pot.is_held())
		else:
			Input.action_press("arm_3")
			await frames(4)
			check("...and has to be wound up", pot.is_held() and player.carrying.charging(pot) != null)
			await frames(roundi(pot.charge * 60.0) + 4)
			Input.action_release("arm_3")
			await frames(2)
			check("...then it flies", pot.is_flying())
		var far := 0.0
		for i in 60:
			await frames(1)
			if is_instance_valid(pot):
				far = maxf(far, pot.global_position.x - from)
		check("...%d px" % far, far > 120.0)
		if is_instance_valid(pot):
			pot.free()


func _breaking() -> void:
	print("  -- breaking --")
	for kind: String in ["cup", "jug", "amphora"]:
		await _stand(8)
		var pot := _put(kind, 10.0)
		pot.position.y -= 60.0
		await frames(2)
		pot.throw(Vector2(0, 520))  # against the floor
		await frames(20)
		check("%s hits the floor: %s" % [kind, "stays whole" if kind == "cup" else "breaks"], is_instance_valid(pot) == (kind == "cup"))
		if is_instance_valid(pot):
			pot.free()
	var target := (load("res://enemies/snapper.tscn") as PackedScene).instantiate() as Creature
	target.position = Vector2(13 * 32, FLOOR - 30)
	level.add_child(target)
	target.set_physics_process(false)
	await frames(5)
	var before := target.health
	var jug := _put("jug", 10.0)
	jug.global_position.y = target.global_position.y
	jug.throw(Vector2(600, -20))
	await frames(25)
	check("a jug hurts what it hits (%d) and breaks" % (before - target.health), before - target.health == 4 and not is_instance_valid(jug))
	target.free()
	var cup := _put("cup", 10.0)
	await frames(5)
	cup.shatter()
	await frames(int(Pebble.GROW_BACK_TIME * 60.0) + 30)
	check("a broken one doesn't grow back", get_tree().get_nodes_in_group("pebbles").is_empty())
	await _stand(8)
	var hammer := _put("cup", 10.0)
	await _grab(hammer)
	check("clay is no hammer", player.grabbed_by(2) == hammer and Forge.hammer_arm(player) == -1)
	player.carrying.release(player._arms[2])
	hammer.free()


func _fish() -> void:
	print("  -- fish --")
	await _stand(3)
	var jar := _put("amphora", 12.0)
	jar.rotation = 1.45
	var fish := (load("res://world/fish.tscn") as PackedScene).instantiate() as Fish
	fish.position = Vector2(10.5 * 32, FLOOR - 80)
	fish.roam_distance = 40.0
	level.add_child(fish)
	await frames(120)
	check("nobody near: it swims about", fish.is_about() and not fish._inside)
	await _stand(9)
	check("come close and it slips into the jar", await until(func() -> bool: return fish._inside, 150))
	await frames(40)
	check("...where no arm gets at it", fish.collision_layer == 0 and not fish.is_about() and fish.global_position.distance_to(jar.global_position) < 60.0)
	await _stand(3)
	check("go away and it comes out", await until(func() -> bool: return not fish._inside, 300))
	await _stand(9)
	await until(func() -> bool: return fish._inside, 150)
	jar.shatter()
	await frames(3)
	check("break the jar and it shoots out", not fish._inside and fish._flight.length() > 100.0 and fish.is_about())
	check("...where you can catch it", fish.collision_layer == Player.LAYER_SNACKS)
	await frames(200)
	check("...and it's back to normal after that", fish.is_about() and fish._startled_t <= 0.0)
	await _stand(3)
	await until(func() -> bool: return fish.position.distance_to(fish._home) < 60.0, 400)
	var other := _put("amphora", 12.0)
	await _stand(9)
	await until(func() -> bool: return fish._inside, 200)
	var hid := fish._inside
	other.grab()
	await frames(3)
	check("picking the jar up does it too", hid and not fish._inside)
	other.free()
	fish.free()


func _rings() -> void:
	print("  -- rings --")
	await _stand(8)
	var net := (load("res://world/litter.tscn") as PackedScene).instantiate() as Litter
	net.kind = Litter.Kind.NET
	net.size = Vector2(200, 50)
	net.rings = 2
	net.position = _open_water() + Vector2(0, -110)
	level.add_child(net)
	await frames(3)
	check("a net has as many rings as it says", net.get_child_count() == 2)
	var ring := net.get_child(0) as Node2D
	player.global_position = ring.global_position + Vector2(0, 75)
	player.velocity = Vector2.ZERO
	await frames(2)
	Input.action_press("move_up")
	await hold("arm_3", 12)
	Input.action_release("move_up")
	check("a tentacle holds on to one, and you hang", await until(func() -> bool:
		return player._arms[2].on_hook and player.global_position.distance_to(ring.global_position) < 40.0, 90))
	await frames(60)
	check("...for as long as you like", player._arms[2].on_hook)
	player.tentacles.cancel()
	net.free()


func _cloth() -> void:
	print("  -- cloth --")
	await _stand(8)
	var cloth := (load("res://world/litter.tscn") as PackedScene).instantiate() as Litter
	cloth.kind = Litter.Kind.CLOTH
	cloth.position = Vector2(12 * 32, FLOOR - 100)
	level.add_child(cloth)
	await frames(5)
	cloth.nudge(Vector2(120, 0))
	await frames(40)
	var pushed := cloth._pushed.x
	check("stirred water pushes cloth away (%.0f px)" % pushed, pushed > 20.0)
	await frames(600)
	check("...and it comes back", cloth._pushed.length() < pushed * 0.5)
	cloth.free()


func _looking() -> void:
	print("  -- looking around --")
	await _stand(9)
	await frames(60)
	var at := player.global_position
	var before := player.camera.get_screen_center_position()
	Input.action_press("look")
	Input.action_press("move_right")
	await frames(90)
	var after := player.camera.get_screen_center_position()
	check("hold the key and the camera goes that way (%.0f px)" % (after.x - at.x), after.x - at.x > 380.0)
	check("...but you don't", player.global_position.distance_to(at) < 2.0)
	var screen := player.get_viewport().get_canvas_transform().affine_inverse() * player.get_viewport_rect()
	check("...and you're still on the screen", screen.has_point(player.global_position))
	Input.action_release("move_right")
	Input.action_press("move_up")
	await frames(90)
	check("up works too", player.camera.get_screen_center_position().y < at.y - 170.0 and player.global_position.distance_to(at) < 2.0)
	Input.action_release("move_up")
	Input.action_release("look")
	await frames(120)
	check("let go and it's back", player.camera.get_screen_center_position().distance_to(before) < 60.0)
	await hold("move_right", 20)
	check("...and the keys move you again", player.global_position.x > at.x + 20.0)


# ---------------------------------------------------------------- helpers

func _stand(tile: int) -> void:
	player.tentacles.cancel()
	player.state = Player.State.NORMAL
	player.velocity = Vector2.ZERO
	player.facing = 1
	player.heal(9)
	player.global_position = Vector2(tile * 32 + 16, FLOOR - 24)
	await frames(20)


func _put(kind: String, tile: float) -> Pot:
	var pot := (load("res://world/%s.tscn" % kind) as PackedScene).instantiate() as Pot
	pot.position = Vector2(tile * 32.0, FLOOR - pot.size.y * 0.5 - 2.0)
	level.add_child(pot)
	return pot


## Somewhere with nothing but water for a few tiles around, not too close to the start.
func _open_water() -> Vector2:
	var area := level.terrain.get_used_rect()
	for y in range(area.position.y + 6, area.end.y - 6):
		for x in range(area.position.x + 8, area.end.x - 8):
			var free := true
			for dy in range(-5, 5):
				for dx in range(-5, 6):
					free = free and level.terrain.kind_at(Vector2(x + dx + 0.5, y + dy + 0.5) * 32.0) == ""
			if free:
				return Vector2(x + 0.5, y + 0.5) * 32.0
	return Vector2.ZERO


func _grab(pot: Pot) -> void:
	await tap("arm_3")
	await until(func() -> bool: return player.grabbed_by(2) == pot, 40)
	await frames(30)
