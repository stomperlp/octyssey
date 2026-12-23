@tool
class_name Breakable
extends StaticBody2D
## A wall that breaks when something hits it hard enough, a few times (HITS):
##   weak     a pebble thrown at it
##   normal   any weapon
##   strong   only a boulder thrown at it (see Rock)
## Whatever works on the stronger ones works on the weaker ones too, but each hit counts
## as one. The cracks spread with every hit. Leave the room and it's whole again, but once
## broken it stays that way in this saved game. Its origin is on the floor, in the middle.
## For a secret, turn on `secret`, so it looks like the rock around it apart from some fine
## cracks, and give it a `cover` for what's behind.

enum Kind { WEAK, NORMAL, STRONG }  # also how hard something hits, see strike()

const HITS: Array[int] = [3, 4, 3]  # how many it takes, for each kind
const FILL: Array[Color] = [Color(0.4, 0.34, 0.31), Color(0.29, 0.35, 0.42), Color(0.2, 0.19, 0.25)]
const LINE: Array[Color] = [Color(0.66, 0.56, 0.47), Color(0.5, 0.6, 0.7), Color(0.46, 0.42, 0.55)]
const ROCK := Color(0.2, 0.219608, 0.278431)  # like the terrain
const ROCK_LINE := Color(0.33, 0.36, 0.44)
const FADE_TIME := 0.6

@export var kind := Kind.WEAK:  ## what it takes to break it, see above
	set(value):
		kind = value
		_redraw()
@export var size := Vector2(32, 96):  ## a tile is 32
	set(value):
		size = value
		_redraw()
@export var secret := false:  ## looks like rock with fine cracks
	set(value):
		secret = value
		_redraw()
@export var sealed := false:  ## for now it's just rock: no cracks, and nothing breaks it
	set(value):
		sealed = value
		_redraw()
@export var cover: CanvasItem  ## fades away when it breaks

var broken := false
var hits := 0  ## so far

@onready var _shape: CollisionShape2D = $CollisionShape2D
@onready var _visual: Node2D = $Visual


func _ready() -> void:
	_visual.draw.connect(_draw_wall)
	_redraw()
	if Engine.is_editor_hint():
		return
	collision_layer = Player.LAYER_WORLD | Player.LAYER_BREAKABLE
	collision_mask = 0
	add_to_group("shuts")
	var box := RectangleShape2D.new()
	box.size = size
	_shape.shape = box
	_shape.position = Vector2(0, -size.y * 0.5)
	if Once.done("broken", self):
		broken = true
		if cover != null:
			cover.visible = false
		queue_free()


## Something hit it, as hard as it takes to break a wall of that kind. Says if it broke.
func strike(force: Kind) -> bool:
	if broken or sealed:
		return false
	if force < kind:
		_shake_off()
		return false
	hits += 1
	if hits < HITS[kind]:
		_crack()
		return false
	broken = true
	Once.remember("broken", self)
	_shape.set_deferred("disabled", true)
	Puff.pop(get_parent(), _middle(), LINE[kind], 40, size * 0.5)
	Puff.rubble(get_parent(), _middle(), LINE[kind], 30, size * 0.5)
	if cover != null:
		cover.create_tween().tween_property(cover, "modulate:a", 0.0, FADE_TIME)
	queue_free()
	return true


## That did something: bits come off and the cracks spread.
func _crack() -> void:
	Puff.pop(get_parent(), _middle(), LINE[kind], 16, size * 0.45)
	Puff.rubble(get_parent(), _middle(), LINE[kind], 8, size * 0.45)
	_rattle(4.0)
	_flash(Color(1.7, 1.6, 1.4))
	_redraw()


## Not hard enough: a little dust, so you know it's not just rock. But it goes dark instead
## of lighting up, and there's no new crack.
func _shake_off() -> void:
	Puff.pop(get_parent(), _middle(), LINE[kind], 6, size * 0.4)
	_rattle(1.0)
	_flash(Color(0.45, 0.45, 0.5))


func _flash(tint: Color) -> void:
	_visual.modulate = tint
	create_tween().tween_property(_visual, "modulate", Color.WHITE, 0.35)


## Dust trickles out of the cracks: something's behind there.
func crumble() -> void:
	if broken or sealed:
		return
	Puff.pop(get_parent(), _middle(), LINE[kind], 9, size * 0.45)
	Puff.bubbles(get_parent(), _middle(), 4, size * 0.4)
	_rattle(1.5)


func _rattle(far: float) -> void:
	var tween := create_tween()
	for x: float in [far, -far, far * 0.5, 0.0]:
		tween.tween_property(_visual, "position:x", x, 0.03)


func _middle() -> Vector2:
	return global_position + Vector2(0, -size.y * 0.5)


func _redraw() -> void:
	if is_node_ready():
		_visual.queue_redraw()


# Placeholder art: the weaker, the more cracks. Normal ones are bricks, strong ones have
# a thick frame. Every hit adds cracks, and holes where bits came off.
func _draw_wall() -> void:
	var box := Rect2(-size.x * 0.5, -size.y, size.x, size.y)
	var line := ROCK_LINE if secret else LINE[kind]
	_visual.draw_rect(box, ROCK if secret else FILL[kind])
	if not secret:
		if kind == Kind.NORMAL:
			for y in range(16, int(size.y), 16):
				_visual.draw_line(box.position + Vector2(0, y), box.position + Vector2(size.x, y), Color(line, 0.6), 1.0)
		_visual.draw_rect(box.grow(-3.0 if kind == Kind.STRONG else -1.0), line, false, 6.0 if kind == Kind.STRONG else 2.0)
	if sealed:
		return
	var random := RandomNumberGenerator.new()
	random.seed = hash(size) + kind
	for i in hits * 4:
		var hole := Vector2(random.randf_range(-0.4, 0.4) * size.x, -random.randf_range(0.05, 0.95) * size.y)
		_visual.draw_rect(Rect2(hole, Vector2.ONE * random.randf_range(4.0, 8.0)).intersection(box), Color(0, 0, 0, 0.45))
	var cracks: int = [5, 3, 1][kind] + hits * 3
	for i in cracks:
		var at := Vector2(random.randf_range(-0.2, 0.2) * size.x, -size.y * (i + 0.5) / cracks)
		for way: float in [-1.0, 1.0]:
			var crack := PackedVector2Array([at])
			for k in 3:
				var next := crack[-1] + Vector2(way * size.x * 0.13, random.randf_range(-9.0, 9.0))
				crack.append(next.clamp(box.position + Vector2(2, 2), box.end - Vector2(2, 2)))
			_visual.draw_polyline(crack, line, 1.0 if secret and hits == 0 else 2.0)
