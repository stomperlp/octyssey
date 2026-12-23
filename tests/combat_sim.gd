extends Node
## Tuning aid for enemies with attacks: simulated players fight one in the combat
## room, pressing real inputs and reacting with a human-like delay, and we count
## what happens. Use it after changing attack timings. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/combat_sim.tscn -- snapper
##   godot --headless --fixed-fps 60 --path . res://tests/combat_sim.tscn -- lancer
##   ...or puffer, "both" (snapper + lancer) or "reef" (puffer + snapper)
##
## Bots:
##   idle    stands still: nearly every attack should land
##   masher  walks in and slashes, never dodges: should pay for it
##   dash / jump / walk / block   fights, and answers each windup that way
## "hit%" is hits taken per attack thrown.

const TILE := 32
const FLOOR_Y := 15 * TILE
const ROUNDS := 6
const TIME_LIMIT := 30.0
const HELD: Array[String] = ["move_left", "move_right", "move_up", "jump", "arm_1", "arm_2", "dash"]

var level: Node2D
var player: Player
var enemies: Array[Attacker] = []
var enemy: Attacker  # the one the bot is dealing with right now
var hits := 0
var _held := {}
var _attack_wait := 0
var _counted := {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := args[0] if args.size() > 0 else "snapper"
	seed(1)
	print("%s\n  bot      react   hit%%  hits/fight  attacks  win%%  time to kill" % kind)
	await _fight(kind, "idle", 0.0, 2)
	await _fight(kind, "masher", 0.0, ROUNDS)
	for style: String in ["dash", "jump", "walk", "block"]:
		for react: float in [0.2, 0.25, 0.3, 0.35, 0.4]:
			await _fight(kind, style, react, ROUNDS)
	get_tree().quit()


func _fight(kind: String, style: String, react: float, rounds: int) -> void:
	var attacks := 0
	var total_hits := 0
	var wins := 0
	var win_time := 0.0
	for r in rounds:
		await _set_up(kind, r)
		var t := 0.0
		var limit := 12.0 if style == "idle" else TIME_LIMIT
		var seen := 0.0
		var delay := react + randf_range(-0.03, 0.03)
		var thrown := 0
		while t < limit:
			await get_tree().physics_frame
			t += 1.0 / 60.0
			enemies.assign(enemies.filter(func(e: Variant) -> bool: return is_instance_valid(e) and not e.is_queued_for_deletion()))
			if enemies.is_empty():
				wins += 1
				win_time += t
				break
			_pick_enemy()
			for e in enemies:
				if e.attacks_started != _counted.get(e, 0):
					_counted[e] = e.attacks_started
					thrown += 1
			# (you wait for a lancer's aim to lock before you move)
			if enemy.is_attacking() and not (enemy is Lancer and not (enemy as Lancer).is_locked()):
				if seen == 0.0:
					delay = react + randf_range(-0.03, 0.03)
				seen += 1.0 / 60.0
			else:
				seen = 0.0
			_think(style, seen > 0.0 and seen >= delay)
		attacks += thrown
		total_hits += hits
	_press_only([])
	print("  %-7s  %4.2f  %4.0f%%  %8.1f  %8.1f  %4.0f%%  %s" % [style, react,
		100.0 * total_hits / maxi(attacks, 1), float(total_hits) / rounds, float(attacks) / rounds,
		100.0 * wins / rounds, "%.1f s" % (win_time / wins) if wins > 0 else "-"])


func _set_up(kind: String, r: int) -> void:
	_press_only([])
	if level != null:
		level.queue_free()
		await get_tree().process_frame
	level = (load("res://levels/combat_room.tscn") as PackedScene).instantiate()
	for n in level.get_children():
		if n is Creature or n is Gate:  # (the bots press up)
			level.remove_child(n)
			n.free()
	add_child(level)
	player = level.get_node("Player")
	var side := 1 if r % 2 == 0 else -1
	enemies.clear()
	_counted.clear()
	for k: String in (["snapper", "lancer"] if kind == "both" else ["puffer", "snapper"] if kind == "reef" else [kind]):
		enemy = (load("res://enemies/%s.tscn" % k) as PackedScene).instantiate()
		enemy.position = Vector2(13 * TILE + side * (140 + r * 12 + enemies.size() * 60), FLOOR_Y - (90 if enemy.floats else 20))
		level.add_child(enemy)
		enemies.append(enemy)
	player.global_position = Vector2(13 * TILE - side * 100, FLOOR_Y - 21)
	hits = 0
	_attack_wait = 0
	await get_tree().physics_frame
	player.health = 99
	var last := [99]
	player.health_changed.connect(func(now: int, _max: int) -> void:
		if now < last[0]:
			hits += 1
		last[0] = now)


## Whoever is attacking gets the attention; otherwise the closest one.
func _pick_enemy() -> void:
	enemy = enemies[0]
	for e in enemies:
		if e.is_attacking():
			enemy = e
			return
		if absf(e.global_position.x - player.global_position.x) < absf(enemy.global_position.x - player.global_position.x):
			enemy = e


## One frame of a bot's decisions.
func _think(style: String, sees_attack: bool) -> void:
	if style == "idle":
		return
	var keys: Array[String] = []
	var dx := enemy.global_position.x - player.global_position.x
	var toward := "move_right" if dx > 0.0 else "move_left"
	var away := "move_left" if dx > 0.0 else "move_right"
	if style != "masher" and sees_attack:
		match style:
			"walk":
				keys.append(_off_the_line(toward, away))
			"block":
				# Turn to it first, then hold the shield
				keys.append("arm_1" if signf(player.facing) == signf(dx) else toward)
			"dash":
				keys.append(_off_the_line(toward, away))
				if enemy.phase == Attacker.Phase.WINDUP or absf(dx) < 160.0:
					keys.append("dash")
			"jump":
				# Close attack: hop back over it. Charge: wait for it, then jump over.
				if enemy is Lancer:
					keys.append("jump")
					keys.append(_off_the_line(toward, away))
				elif enemy.attack_range.x < 150.0 or enemy.phase == Attacker.Phase.STRIKE or enemy._progress() > 0.8:
					keys.append("jump")
					keys.append(away if enemy.attack_range.x < 150.0 else toward)
		_press_only(keys)
		return
	# Neutral: get into slash range, face it, slash at a human pace
	var gap := absf(dx) - enemy.half_size().x
	var facing_it := signf(player.facing) == signf(dx)
	var dy := enemy.global_position.y - player.global_position.y
	if enemy.floats and dy < -30.0:
		# Up there: get under it and slash upward, jumping if it's too high
		_attack_wait -= 1
		if absf(dx) > 24.0:
			keys.append(toward)
		elif dy < -80.0:
			keys.append("jump")
		if absf(dx) < 40.0 and dy > -100.0:
			keys.append("move_up")
			if _attack_wait <= 0:
				keys.append("arm_2")
				_attack_wait = 24
		_press_only(keys)
		return
	var perched := player.is_on_floor() and enemy.global_position.y - player.global_position.y > 45.0
	if gap > 58.0 or not facing_it or perched:
		keys.append(toward)
	_attack_wait -= 1
	if gap < 66.0 and facing_it and _attack_wait <= 0:
		keys.append("arm_2")
		_attack_wait = 24
	_press_only(keys)


## A lancer coming from the side: go under its line. From above: get out from under.
func _off_the_line(toward: String, away: String) -> String:
	if enemy is not Lancer:
		return away
	var aim := (enemy as Lancer)._aim
	return toward if absf(aim.x) > absf(aim.y) * 1.2 else away


func _press_only(keys: Array[String]) -> void:
	for key in HELD:
		var want := key in keys
		if want and not _held.get(key, false):
			Input.action_press(key)
		elif not want and _held.get(key, false):
			Input.action_release(key)
		_held[key] = want
