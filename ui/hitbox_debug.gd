class_name HitboxDebug
extends Node2D
## Debug overlay (F6 by default): draws the real collision shapes in the level,
## plus the player's live attack/tentacle queries, colour-coded by what they do.
## Shapes are read from the actual CollisionShape2D nodes, so what you see is
## exactly what the physics uses. Does nothing while hidden.

const COLORS := {
	"world": Color(0.45, 0.8, 1.0, 0.9),
	"plank": Color(0.85, 0.6, 0.35, 0.95),
	"slick": Color(0.35, 1.0, 0.6, 0.95),
	"player": Color(0.3, 1.0, 0.4, 1.0),
	"enemy": Color(1.0, 0.65, 0.2, 1.0),
	"damage": Color(1.0, 0.2, 0.25, 1.0),
	"hazard": Color(1.0, 0.2, 0.25, 1.0),
	"hook": Color(0.3, 0.95, 0.9, 1.0),
	"snack": Color(1.0, 0.9, 0.3, 1.0),
	"prop": Color(0.85, 0.85, 0.8, 1.0),
	"slash": Color(1.0, 1.0, 1.0, 1.0),
	"tentacle": Color(1.0, 0.45, 0.8, 1.0),
	"probe": Color(0.6, 0.6, 1.0, 0.5),
}
const REFRESH_TIME := 0.25  # how often to re-scan the level for shapes

var player: Player
var _shapes: Array[CollisionShape2D] = []
var _refresh_t := 0.0
var _font: Font


func _ready() -> void:
	z_index = 100
	_font = ThemeDB.fallback_font
	visible = Settings.get_value("debug", "show_hitboxes", false)
	Debug.hitboxes_toggled.connect(func() -> void: visible = not visible)
	set_process(true)


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = REFRESH_TIME
		_shapes.clear()
		for n in get_parent().find_children("*", "CollisionShape2D", true, false):
			_shapes.append(n as CollisionShape2D)
	queue_redraw()


func _draw() -> void:
	if not visible:
		return
	for cs in _shapes:
		if not is_instance_valid(cs) or cs.disabled or cs.shape == null:
			continue
		var owner_body := cs.get_parent() as CollisionObject2D
		if owner_body == null or not owner_body.is_visible_in_tree() and not owner_body is Player:
			continue
		var kind := _kind(owner_body, cs)
		_draw_shape(cs.shape, cs.global_transform, COLORS[kind], cs.one_way_collision)
	if is_instance_valid(player):
		_draw_player_queries()


func _kind(body: CollisionObject2D, cs: CollisionShape2D) -> String:
	var layer := body.collision_layer
	if body is Area2D:
		if layer & Player.LAYER_HAZARDS:
			return "hazard"
		if body.collision_mask & Player.LAYER_PLAYER:
			return "damage"  # e.g. an enemy's contact-damage area
		return "probe"
	if layer & Player.LAYER_PLAYER:
		return "player"
	if layer & Player.LAYER_ENEMIES:
		return "enemy"
	if layer & Player.LAYER_HOOKS:
		return "hook"
	if layer & Player.LAYER_SNACKS:
		return "snack"
	if layer & Player.LAYER_SLICK:
		return "slick"
	if layer & Player.LAYER_PROPS:
		return "prop"
	if layer & Player.LAYER_ONEWAY or cs.one_way_collision:
		return "plank"
	return "world"


func _draw_shape(shape: Shape2D, xform: Transform2D, color: Color, one_way := false) -> void:
	draw_set_transform_matrix(xform)
	if shape is RectangleShape2D:
		var size := (shape as RectangleShape2D).size
		var rect := Rect2(-size * 0.5, size)
		draw_rect(rect, Color(color, color.a * 0.15), true)
		draw_rect(rect, color, false, 1.5)
		if one_way:
			# Arrow: solid only from above
			draw_line(Vector2(0, -size.y * 0.5), Vector2(0, -size.y * 0.5 - 10), color, 1.5)
			draw_line(Vector2(-4, -size.y * 0.5 - 4), Vector2(0, -size.y * 0.5), color, 1.5)
			draw_line(Vector2(4, -size.y * 0.5 - 4), Vector2(0, -size.y * 0.5), color, 1.5)
	elif shape is CircleShape2D:
		var r := (shape as CircleShape2D).radius
		draw_circle(Vector2.ZERO, r, Color(color, color.a * 0.15))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, color, 1.5)
	else:
		shape.draw(get_canvas_item(), color)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## The player's live queries: these aren't nodes, so the player reports them.
func _draw_player_queries() -> void:
	for q: Dictionary in player.debug_queries():
		var color: Color = COLORS[q["kind"]]
		match q["type"]:
			"rect":
				_draw_shape(q["shape"], q["xform"], color)
			"sweep":
				# Circle swept along a line (the tentacle's actual hit test)
				var from: Vector2 = q["from"]
				var to: Vector2 = q["to"]
				var r: float = q["radius"]
				var n := (to - from).normalized().orthogonal() * r
				draw_line(from + n, to + n, color, 1.5)
				draw_line(from - n, to - n, color, 1.5)
				draw_arc(to, r, 0.0, TAU, 20, color, 1.5)
				draw_arc(from, r, 0.0, TAU, 20, Color(color, 0.4), 1.0)
			"circle":
				draw_arc(q["at"], q["radius"], 0.0, TAU, 24, color, 1.0)
			"poly":
				var pts: PackedVector2Array = q["points"]
				draw_colored_polygon(pts, Color(color, 0.12))
				pts.append(pts[0])
				draw_polyline(pts, color, 1.0)
			"line":
				draw_dashed_line(q["from"], q["to"], color, 1.0, 4.0)
	# State readout above the octopus
	var text := "%s  hp %d  ink %.0f" % [Player.State.keys()[player.state], player.health, player.ink]
	draw_string(_font, player.global_position + Vector2(-100, -44), text, HORIZONTAL_ALIGNMENT_CENTER, 200, 11, Color.WHITE)
