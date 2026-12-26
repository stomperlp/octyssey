extends TestCase
## Goes through every room in levels/ and checks that everything of one kind works the same
## there as anywhere else: spots to press up at, holes, things to take, breakable walls,
## plankton. A new room is checked without doing anything. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/things_test.tscn

const ROOMS := "res://levels/"
const BARE := "arm_3"
const SLASH := "arm_2"

var _where := ""  # for the messages
var _taken := {}  # room -> names of what we took, broke or read there
var _given := {}  # what a Pickup, Trinket or Keepsake gives -> the room it's in


func _ready() -> void:
	get_tree().current_scene = null
	Game.new_game()
	await frames(60)
	Game.unlock_everything()
	# So there's somebody to talk to
	Game.set_fate(Eel.KRESNEK, Eel.Fate.BEATEN)
	Game.set_fate(Radula.RADULA, Radula.Fate.STAYED)
	var rooms := _rooms()
	check("there are rooms to look at (%d)" % rooms.size(), rooms.size() >= 8)
	for room in rooms:
		await _enter(room)
		_where = room.get_file().get_basename()
		_names()
		_places()
		await _spots(room)
		await _between_spots()
		await _holes(room)
		await _plankton()
		await _walls()
		await _items()
		await _still_done(room)
	await _saved(rooms)
	await _doors(rooms)
	await _made_by_code()
	finish()


func _rooms() -> Array[String]:
	var rooms: Array[String] = []
	for file in DirAccess.get_files_at(ROOMS):
		if file.ends_with(".tscn"):
			rooms.append(ROOMS + file)
	return rooms


# ---------------------------------------------------------------- how it's set up

## What's remembered by its name needs one of its own in the room, and there's only one of
## each thing you can have only once.
func _names() -> void:
	var names := {}
	var double: Array[String] = []
	for thing: Node in _all("Item") + _all("Breakable") + _all("LoreNote") + _all("Spot"):
		if names.get(thing.name, thing) != thing:
			double.append(thing.name)
		names[thing.name] = thing
		if thing is Pickup or thing is Trinket or thing is Keepsake:
			var gives: StringName = thing.get("gives")
			if _given.has(gives):
				double.append("%s (also in %s)" % [gives, _given[gives]])
			_given[gives] = _where
	_expect("everything has a name of its own", double)


## Spots stand on the floor and say what they are. Never is one so close to a hole that up
## means both.
func _places() -> void:
	var wrong: Array[String] = []
	for spot: Spot in _all("Spot"):
		if _room().terrain.kind_at(spot.global_position + Vector2(0, 4)) not in ["solid", "slick", "plank"]:
			wrong.append("%s isn't on the floor" % spot.name)
		if spot.label == "":
			wrong.append("%s doesn't say what it is" % spot.name)
		if spot is Gate and not ResourceLoader.exists((spot as Gate).target_level):
			wrong.append("%s leads nowhere" % spot.name)
		for hole: Hole in _all("Hole"):
			var apart := (hole.global_position + hole.out * Hole.RADIUS * 1.2 - spot.arrival_position(_player().body_size.y)).abs()
			var near := Squeezing.REACH + Vector2(_reach(spot), 0.0)
			if hole.get_parent() is not SavePoint and apart.x < near.x and apart.y < near.y:
				wrong.append("%s and %s are too close" % [spot.name, hole.name])
	_expect("spots are where they should be", wrong)


## This far from its middle you're still at it.
func _reach(spot: Spot) -> float:
	var shape := spot.get_node("CollisionShape2D") as CollisionShape2D
	return shape.shape.get_rect().size.x * 0.5 + _player().body_size.x * 0.5


# ---------------------------------------------------------------- pressing up

func _spots(room: String) -> void:
	var wrong: Array[String] = []
	for path in _all("Spot").map(func(s: Node) -> NodePath: return _room().get_path_to(s)) as Array:
		var spot := _room().get_node(path) as Spot
		if spot is Bench:
			Game.set_unlocked(Tools.SLASH, false)
		if spot.on:
			await _try_spot(room, path, wrong)
		Game.set_unlocked(Tools.SLASH, true)
	_expect("every spot takes the same key and shows the same prompt", wrong)


func _try_spot(room: String, path: NodePath, wrong: Array[String]) -> void:
	var spot := _room().get_node(path) as Spot
	var called := spot.name
	await _stand_at(spot)
	if not spot._prompt.visible or spot._prompt.text != "[%s] %s" % [Settings.keys_text("move_up"), "" if _room().wordless else spot.label]:
		wrong.append("%s has the wrong prompt (%s)" % [called, spot._prompt.text])
	for way: String in ["off", "in a cutscene"]:
		spot.on = way != "off"
		_player().in_scene = way != "off"
		await frames(2)
		if spot._prompt.visible:
			wrong.append("%s still has a prompt when it's %s" % [called, way])
		var bubbles := _bubbles()
		await tap("move_up")
		if way == "off" and (spot is Gate or spot is SavePoint) and _bubbles() == bubbles:
			wrong.append("%s doesn't show that it's shut" % called)
		await frames(4)
		if _something_happened(room):
			wrong.append("%s still works when it's %s" % [called, way])
			await _enter(room)
			spot = _room().get_node(path) as Spot
		spot.on = true
		_player().in_scene = false
	await _stand_at(spot)
	if spot is SavePoint:
		await _try_save(room, path, wrong)
		return
	var gate := spot as Gate
	var to := "" if gate == null else gate.target_level
	var exit := "" if gate == null else gate.target_gate
	await tap("move_up")
	await frames(2)
	if not _something_happened(room):
		wrong.append("nothing happens at %s" % called)
	elif gate != null:
		await frames(40)
		var out := _room().find_child(exit) as Spot
		if _path() != to or out == null or absf(out.global_position.x - _player().global_position.x) > 40.0:
			wrong.append("%s doesn't come out at %s in %s" % [called, exit, to])
		await _enter(room)
	elif spot is LoreNote:
		_note_taken(room, spot)
	_hang_up()
	await frames(3)


## Anybody can use the golden ones, and the small ones only if they can squeeze. Loading
## brings you back into the same hole.
func _try_save(room: String, path: NodePath, wrong: Array[String]) -> void:
	var save := _room().get_node(path) as SavePoint
	var called := save.name
	Game.set_unlocked(Abilities.SQUEEZE, false)
	await tap("move_up")
	await frames(4)
	if (_player().hole() == save.get_node("Hole")) == save.small:
		wrong.append("%s is for the wrong people" % called)
	Game.set_unlocked(Abilities.SQUEEZE, true)
	if save.small:
		await _stand_at(save)
		await tap("move_up")
		await frames(4)
	if not save.is_yours() or not Game.continue_game():
		wrong.append("%s doesn't save" % called)
		return
	await frames(40)
	_settle()
	save = _room().get_node_or_null(path) as SavePoint
	if _path() != room or save == null or _player().hole() != save.get_node("Hole"):
		wrong.append("loading doesn't bring you back into %s" % called)


## Right between two of them, up is only for one.
func _between_spots() -> void:
	var wrong: Array[String] = []
	var spots := _all("Spot").filter(func(s: Spot) -> bool: return s.on)
	for a: Spot in spots:
		for b: Spot in spots:
			var apart := b.global_position - a.global_position
			if apart.x <= 0.0 or absf(apart.y) > 40.0 or apart.x >= _reach(a) + _reach(b):
				continue
			for share: float in [0.3, 0.5, 0.7]:
				_place(Vector2(lerpf(b.global_position.x - _reach(b), a.global_position.x + _reach(a), share), a.arrival_position(_player().body_size.y).y))
				await frames(8)
				if int(a._prompt.visible) + int(b._prompt.visible) != 1:
					wrong.append("%s and %s" % [a.name, b.name])
	_expect("two spots next to each other don't get in each other's way", wrong)


## Up at a round hole takes you in if you can squeeze and it leads somewhere.
func _holes(room: String) -> void:
	var wrong: Array[String] = []
	for path in _all("Hole").map(func(h: Node) -> NodePath: return _room().get_path_to(h)) as Array:
		for able: bool in [false, true]:
			var hole := _room().get_node(path) as Hole
			if hole.get_parent() is SavePoint:
				continue
			Game.set_unlocked(Abilities.SQUEEZE, able)
			_place(hole.global_position + hole.out * Hole.RADIUS * 1.2)
			_player().squeezing.cooldown = 0.0
			await frames(1)
			var leads := able and hole.leads_somewhere()
			await tap("move_up")
			if _player().is_hidden() != leads:
				wrong.append("%s (%s)" % [hole.name, "can squeeze" if able else "can't squeeze"])
			if Game.is_travelling() or _path() != room:
				await frames(40)
				await _enter(room)
	Game.set_unlocked(Abilities.SQUEEZE, true)
	_expect("holes let you in when they should", wrong)


# ---------------------------------------------------------------- things to eat, break and take

func _plankton() -> void:
	var wrong: Array[String] = []
	for group: Nearby in get_tree().get_nodes_in_group("nearby"):
		if group.name == "Snacks":
			group.make_all()  # (or those far away would be gone again)
	for snack: Snack in _all("Snack").filter(Nearby.is_placed):  # (not what somebody dropped)
		_place(snack.global_position)
		await frames(4)
		if not snack.visible:
			wrong.append("%s goes by walking into it" % snack.name)
		_place(snack.global_position)
		await tap(BARE)
		await until(func() -> bool: return not snack.visible, 40)
		if snack.visible:
			wrong.append("%s can't be eaten" % snack.name)
	_expect("plankton and fish take a tentacle", wrong)


func _walls() -> void:
	var wrong: Array[String] = []
	for wall: Breakable in _all("Breakable"):
		wall.sealed = false
		for softer in wall.kind:
			if wall.strike(softer as Breakable.Kind) or wall.hits > 0:
				wrong.append("%s breaks too easily" % wall.name)
		var hits := 1
		while not wall.strike(wall.kind) and hits < 10:
			hits += 1
		if hits != [3, 4, 3][wall.kind]:
			wrong.append("%s takes %d hits" % [wall.name, hits])
		_note_taken(_path(), wall)
	await frames(3)
	_expect("walls take as many hits as their kind", wrong)


## Walking over it does nothing and neither does a slash. A bare tentacle takes it, and
## you're told what it was.
func _items() -> void:
	var wrong: Array[String] = []
	for item: Item in _all("Item"):
		if item is Pickup:
			Game.set_unlocked((item as Pickup).gives, false)
			Game.equip(1, Tools.SLASH)
			Game.equip(2, Tools.NONE)
		item.kept = false
		if not item.reachable:
			wrong.append("%s isn't there" % item.name)
			continue
		var called := item.name
		_place(item.global_position)
		await tap(SLASH)
		await frames(12)
		if not is_instance_valid(item) or not item.reachable:
			wrong.append("%s goes by walking over it" % called)
			continue
		var had := _wealth()
		_room().hud._note.text = ""
		_note_taken(_path(), item)
		if not _stand_next_to(item):
			wrong.append("no room next to %s" % called)
			continue
		await tap(BARE)
		if not await _until_taken(item):
			wrong.append("%s can't be reached" % called)
			continue
		await frames(2)
		var told := _room().hud._note.text
		if _wealth() == had:
			wrong.append("%s is worth nothing" % called)
		elif (_wealth()["had"] != had["had"]) and (told == "" or told.contains("\n") == _room().wordless):
			wrong.append("%s says \"%s\"" % [called, told])
	_expect("what you find takes a tentacle, and only that", wrong)


## Pearls and scrap show on the counters, and of the rest you're told.
func _wealth() -> Dictionary:
	return {"pearls": Game.pearls, "materials": Game.materials.duplicate(), "had": Unlocks.all().filter(Game.has) + Trinkets.found() + Keepsakes.found()}


# ---------------------------------------------------------------- what's remembered

func _still_done(room: String) -> void:
	await _enter(room)
	_expect("back later, all of that is still done", _undone(room))


func _saved(rooms: Array[String]) -> void:
	_where = "everywhere"
	Game.save_progress()
	Game.to_title()
	await frames(60)
	Game.continue_game()
	await frames(60)
	var undone: Array[String] = []
	for room in rooms:
		await _enter(room)
		undone += _undone(room)
	_expect("...and after loading too", undone)
	Game.new_game()
	await frames(60)
	Game.unlock(Abilities.WALL_CLING)
	var missing: Array[String] = []
	for room in rooms:
		await _enter(room)
		for path: NodePath in _taken.get(room, []):
			var thing := _room().get_node_or_null(path)
			if thing == null or thing is LoreNote and (thing as LoreNote).was_read():
				missing.append(str(path))
	_expect("...but a new game has it all again", missing)


func _note_taken(room: String, thing: Node) -> void:
	var paths: Array = _taken.get_or_add(room, [])
	var path := _room().get_path_to(thing)
	if path not in paths:
		paths.append(path)


func _undone(room: String) -> Array[String]:
	var undone: Array[String] = []
	for path: NodePath in _taken.get(room, []):
		var thing := _room().get_node_or_null(path)
		if thing is LoreNote:
			if not (thing as LoreNote).was_read():
				undone.append(str(path))
		elif thing is Pickup:
			if (thing as Pickup).visible:
				undone.append(str(path))
		elif thing != null:
			undone.append(str(path))
	return undone


## One that was open before you came in just is: it doesn't open again in front of you. And
## one that shuts while it's still opening ends up shut.
func _doors(rooms: Array[String]) -> void:
	_where = "everywhere"
	Game.set_fate(Radula.RADULA, Radula.Fate.LET_GO)
	Game.remember(&"hoop_secret", true)
	Game.remember(CaveExit.CLEARED, true)
	var wrong: Array[String] = []
	var open := 0
	for room in rooms:
		Game.travel(room, "", _player())
		await get_tree().scene_changed
		await frames(1)
		for door: Barrier in _all("Barrier"):
			if door.open:
				open += 1
				if door._visual.scale.y > 0.01:
					wrong.append("%s in %s" % [door.name, room.get_file()])
		await frames(40)
	_expect("doors that are open are open from the start (%d of them)" % open, wrong)
	var barrier := (load("res://world/barrier.tscn") as PackedScene).instantiate() as Barrier
	_room().add_child(barrier)
	barrier.open_up()
	await frames(5)
	barrier.close()
	await frames(60)
	check("a door that shuts while it opens is shut", is_equal_approx(barrier._visual.scale.y, 1.0) and is_equal_approx(barrier._dots.modulate.a, 1.0)
		and not (barrier.get_node("CollisionShape2D") as CollisionShape2D).disabled)


## What a boss leaves behind, and what has no room of its own.
func _made_by_code() -> void:
	_where = "made by code"
	Game.unlock_everything()
	await _enter(ROOMS + "reef.tscn")
	Game.set_unlocked(Abilities.DASH, false)
	var home := Vector2(560, 700)
	var wrong: Array[String] = []
	for kind: String in ["pickup", "keepsake", "trinket", "pearls", "scrap"]:
		for again in 2:
			var item := (load("res://world/%s.tscn" % kind) as PackedScene).instantiate() as Item
			if item is Pickup:
				(item as Pickup).gives = Abilities.DASH
			item.name = kind
			item.position = home
			_room().add_child(item)
			if item.is_queued_for_deletion():
				wrong.append("the second %s is gone" % kind)
				break
			item.kept = true
			if item.visible or item.reachable:
				wrong.append("%s is there before it's given up" % kind)
			item.give_up(home + Vector2(200, -300))
			await frames(5)
			if not item.visible or item.reachable:
				wrong.append("%s can be grabbed in flight" % kind)
			await frames(65)
			if not item.reachable or item.position.distance_to(home) > 1.0:
				wrong.append("%s doesn't land where it belongs" % kind)
			_stand_next_to(item)
			await tap(BARE)
			if not await _until_taken(item):
				wrong.append("%s can't be reached" % kind)
			await frames(2)
			if kind in ["pickup", "keepsake", "trinket"]:
				break  # you can only have one
	_expect("what's given up flies to its place, and what has no room can be found again", wrong)


# ---------------------------------------------------------------- helpers

func _expect(what: String, wrong: Array[String]) -> void:
	check("%s: %s%s" % [_where, what, "" if wrong.is_empty() else " [%s]" % ", ".join(wrong)], wrong.is_empty())


func _enter(room: String) -> void:
	_hang_up()
	Game.travel(room, "", _player())
	await frames(40)
	_settle()


## Nobody fights or talks by themselves, and there's nothing else around to grab.
func _settle() -> void:
	_room().set_physics_process(false)
	for thing in _room().find_children("*", "", true, false):
		if not is_instance_valid(thing):
			continue  # it was part of one that's gone
		if thing is Pebble or thing is Creature or thing is PebbleNest:
			thing.free()
		elif thing is Eel or thing is Radula:
			thing.process_mode = Node.PROCESS_MODE_DISABLED


func _all(kind: String) -> Array[Node]:
	return _room().find_children("*", kind, true, false).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())


func _stand_at(spot: Spot) -> void:
	_place(spot.arrival_position(_player().body_size.y))
	await frames(8)


func _stand_next_to(item: Item) -> bool:
	for far: float in [50.0, 35.0, 70.0]:
		for way: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, -0.4), Vector2(1, -0.4), Vector2(0, -1), Vector2(0, 1)]:
			var at := item.global_position + way * far
			if _player()._free_at(at):
				_place(at)
				if _player().tentacles.in_sight(item.global_position):
					_player().facing = 1 if way.x < 0.0 else -1
					return true
	return false


## (Not a lambda: those complain once it's gone.)
func _until_taken(item: Item) -> bool:
	for i in 60:
		if not is_instance_valid(item) or not item.reachable:
			return true
		await get_tree().physics_frame
	return false


func _place(at: Vector2) -> void:
	if _player().is_hidden():
		_player().squeezing.leave()
	_player().tentacles.cancel()
	_player().state = Player.State.NORMAL
	_player().velocity = Vector2.ZERO
	_player().health = _player().max_health
	_player()._invuln_t = 100.0
	_player().squeezing.cooldown = 0.0
	_player().arrive_at(at)
	for arm in _player()._arms:
		arm.cd = 0.0


## Up did something: you're off, in a hole, or somebody's talking.
func _something_happened(room: String) -> bool:
	return Game.is_travelling() or _path() != room or _player().is_hidden() or get_tree().paused


func _bubbles() -> int:
	return _room().find_children("*", "CPUParticles2D", true, false).size()


func _hang_up() -> void:
	for talk in get_tree().root.find_children("*", "Dialog", true, false) + get_tree().root.find_children("*", "CraftMenu", true, false):
		talk.free()


func _path() -> String:
	return get_tree().current_scene.scene_file_path if get_tree().current_scene != null else ""


func _room() -> Level:
	return get_tree().current_scene as Level


func _player() -> Player:
	return _room().player
