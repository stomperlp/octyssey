class_name SceneBars
extends CanvasLayer
## The black bars at the top and bottom of the screen during a cutscene. The hud moves out
## of the way meanwhile. See Level.play_scene.

const HEIGHT := 78.0
const TIME := 0.45
const HUD_AWAY := -130.0

var hud: Hud
var _in := 0.0  # 0: gone, 1: all the way in
var _tween: Tween
var _top := ColorRect.new()
var _bottom := ColorRect.new()


func _ready() -> void:
	layer = 30  # over the hud, under dialogs and menus
	for bar: ColorRect in [_top, _bottom]:
		bar.color = Color.BLACK
		bar.size = Vector2(GuiScale.SCREEN.x, HEIGHT)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bar)
	_place(0.0)


func show_bars(on: bool) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_place, _in, 1.0 if on else 0.0, TIME)


func _place(how_far: float) -> void:
	_in = how_far
	visible = _in > 0.0
	_top.position.y = (_in - 1.0) * HEIGHT
	_bottom.position.y = GuiScale.SCREEN.y - _in * HEIGHT
	hud.offset.y = _in * HUD_AWAY * GuiScale.amount()
