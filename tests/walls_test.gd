extends TestCase
## Checks the breakable walls: what breaks which, that they stay broken, and that they're
## like any other wall until then. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/walls_test.tscn

const WALL := preload("res://world/breakable.tscn")
const NAMES := ["weak", "normal", "strong"]
const FLOOR := Vector2(330, 736)  # an even stretch in the test room

var level: Level
var player: Player


func _ready() -> void:
	get_tree().current_scene = null
	level = (load("res://tests/test_room.tscn") as PackedScene).instantiate()
	add_child(level)
	player = level.player
	for thing in level.get_children():
		if thing is Creature or thing is Pebble:
			thing.free()
		elif thing is Spot:
			(thing as Spot).on = false
	await frames(30)
	for kind in 3:
		await _hit_with_everything(kind)
	await _holding_on()
	await _staying_broken()
	finish()


func _hit_with_everything(kind: int) -> void:
	for force in 3:
		var wall := await _new_wall(kind)
		var hits := 0
		for i in 5:
			await _hit(force)
			hits += 1
			if not is_instance_valid(wall):
				break
			if i < 2:
				check_quietly(_solid(), "it's solid until it breaks")
		var broke := not is_instance_valid(wall)
		check("%ss on a %s wall: %s" % [["pebble", "slash", "boulder"][force], NAMES[kind], "breaks after %d" % hits if broke else "holds"], broke == (force >= kind) and (not broke or hits == [3, 4, 3][kind]))
		if not broke:
			check("...and it's still solid", _solid())
			wall.queue_free()
		else:
			check("...and the way is open", not _solid())
		await frames(5)
	# Just rolling into it isn't throwing
	if kind == 0:
		var wall := await _new_wall(0)
		var pebble := (load("res://world/pebble.tscn") as PackedScene).instantiate() as Pebble
		pebble.position = FLOOR + Vector2(-40, -8)
		level.add_child(pebble)
		pebble.linear_velocity = Vector2(300, 0)
		await frames(30)
		check("a pebble rolling into it does nothing", is_instance_valid(wall))
		pebble.queue_free()
		wall.queue_free()
		await frames(5)


## Once. 0: a thrown pebble, 1: a slash, 2: a thrown boulder.
func _hit(force: int) -> void:
	player.global_position = FLOOR + Vector2(-46, -21)
	player.facing = 1
	await frames(6)
	var ink := player.ink
	if force == 1:
		await tap("arm_2")
		await frames(30)
		check_quietly(is_equal_approx(player.ink, ink), "a slash at a wall gives no ink")
		return
	var rock := (load("res://world/%s.tscn" % ["pebble", "", "rock"][force]) as PackedScene).instantiate() as Pebble
	rock.position = FLOOR + Vector2(-90, -40)
	level.add_child(rock)
	await frames(2)
	rock.throw(Vector2(720, -60))
	await frames(40)
	if is_instance_valid(rock):
		rock.queue_free()
		await frames(1)


func check_quietly(ok: bool, what: String) -> void:
	if not ok:
		check(what, false)


## You don't stick to walls that break, and it can go while you're leaning on it.
func _holding_on() -> void:
	var wall := await _new_wall(0)
	player.global_position = FLOOR + Vector2(-34, -60)
	Input.action_press("move_right")
	await frames(70)
	check("you don't stick to it, not even with Suckers (%s)" % Player.State.find_key(player.state), Game.has(Abilities.WALL_CLING) and player.state == Player.State.NORMAL and player.is_on_floor())
	await tap("arm_3")
	await frames(20)
	for i in 3:
		wall.strike(Breakable.Kind.WEAK)
	await frames(90)
	Input.action_release("move_right")
	await frames(30)
	check("it breaks while you're holding on to it: you come off", not is_instance_valid(wall) and player.is_on_floor() and player.state == Player.State.NORMAL and player.busy_arms() == 0)


func _staying_broken() -> void:
	check("walls broken in one place don't count elsewhere", not Game.recall(&"broken mothers_cave.tscn WeakWall1", false))
	Game.remember(&"broken mothers_cave.tscn WeakWall1", true)
	Game.remember(&"broken mothers_cave.tscn SecretWall", true)
	Game.remember(&"took mothers_cave.tscn SecretPearls", true)
	var cave := (load("res://levels/mothers_cave.tscn") as PackedScene).instantiate() as Level
	level.queue_free()
	await frames(3)
	add_child(cave)
	await frames(5)
	check("a broken wall stays broken, the others don't", not cave.has_node("WeakWall1") and cave.has_node("WeakWall2"))
	check("...and a secret stays found, pearls and all", not cave.has_node("SecretWall") and not cave.has_node("SecretPearls") and not (cave.get_node("SecretCover") as CanvasItem).visible)


func _new_wall(kind: int) -> Breakable:
	var wall := WALL.instantiate() as Breakable
	wall.kind = kind as Breakable.Kind
	wall.position = FLOOR
	wall.name = "Wall%d" % wall.get_instance_id()  # (it's remembered by its name)
	level.add_child(wall)
	await frames(3)
	return wall


func _solid() -> bool:
	var ray := PhysicsRayQueryParameters2D.create(FLOOR + Vector2(-20, -50), FLOOR + Vector2(20, -50), Player.LAYER_WORLD)
	return not level.get_world_2d().direct_space_state.intersect_ray(ray).is_empty()
