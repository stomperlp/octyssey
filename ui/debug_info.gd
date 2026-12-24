class_name DebugInfo
extends CanvasLayer
## Debug overlay (F4 by default): where you are and what's going on, in numbers, and over
## everything you can fight how much health it has left and what it's up to.

const FONT_SIZE := 13
const TEXT := Color(0.8, 1.0, 0.85)

var _paper := Control.new()
var _lines := Label.new()


func _ready() -> void:
	layer = 35  # over the HUD, under dialogs and menus
	process_mode = Node.PROCESS_MODE_ALWAYS
	_paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.draw.connect(_draw_numbers)
	add_child(_paper)
	_lines.position = Vector2(20, 470)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.modulate = TEXT
	_lines.add_theme_font_size_override("font_size", FONT_SIZE)
	_lines.add_theme_constant_override("outline_size", 5)
	_lines.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(_lines)


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	visible = Debug.info and player != null
	if visible:
		_lines.text = "\n".join(_about(player))
		_paper.queue_redraw()


func _about(player: Player) -> Array[String]:
	var room := player.owner as Level
	var at := player.global_position
	var out: Array[String] = [
		"%s   (%s)" % [room.title, room.scene_file_path.get_file()],
		"at %d, %d   tile %d, %d" % [at.x, at.y, floori(at.x / 32.0), floori(at.y / 32.0)],
		"speed %d, %d   %s%s" % [player.velocity.x, player.velocity.y, Player.State.keys()[player.state].to_lower(), ", on the floor" if player.is_on_floor() else ""],
		"hearts %d of %d   ink %d" % [player.health, player.max_health, player.ink],
		"comes back to %s" % (Game.rest_gate if Game.rest_gate != "" else "the start"),
		"%d enemies   %d fps   game speed %d %%" % [Debug.opponents().size(), Engine.get_frames_per_second(), roundi(Game.speed * 100.0)],
	]
	var cheats := Debug.what_is_on()
	if not cheats.is_empty():
		out.append(", ".join(cheats))
	return out


func _draw_numbers() -> void:
	var font := ThemeDB.fallback_font
	var to_screen := get_viewport().canvas_transform
	for thing in Debug.opponents():
		var text := "%d / %d" % [thing.get("health"), thing.get("max_health")]
		var doing := _state_of(thing)
		var at := to_screen * (thing.global_position + Vector2(0, -44))
		for line: String in ([doing, text] if doing != "" else [text]):
			var wide := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
			var from := (at - Vector2(wide * 0.5, 0)).round()
			_paper.draw_string_outline(font, from, line, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 5, Color.BLACK)
			_paper.draw_string(font, from, line, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT)
			at.y -= 15.0


## Bosses have states with names.
func _state_of(thing: Node2D) -> String:
	if thing is Eel:
		return Eel.State.keys()[(thing as Eel).state].to_lower()
	if thing is Radula:
		return Radula.State.keys()[(thing as Radula).state].to_lower()
	return ""
