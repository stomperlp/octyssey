class_name Unseen
extends Sprite2D
## Darkness over everything you haven't seen yet: what's behind a wall stays hidden until you've
## been where you can look at it, and from then on it's visible for good. MapMaker says what that
## is, so this and the map always agree. The rock around what you've seen shows too, and fades
## into the dark further in, so a hollow behind it doesn't give itself away.
## One pixel for each tile, made smooth by the shader.

const FADE_TIME := 0.35  # seconds
const COLOR := Color(0.045, 0.055, 0.085)
const SHADER := "
shader_type canvas_item;
uniform sampler2D rock : filter_linear, repeat_disable;
uniform vec3 dark : source_color;

void fragment() {
	float seen = texture(TEXTURE, UV).r;
	float near = seen;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * 0.7853982;
		near = max(near, texture(TEXTURE, UV + vec2(cos(angle), sin(angle)) * TEXTURE_PIXEL_SIZE * 1.1).r);
	}
	float shown = max(seen, near * texture(rock, UV).r);
	COLOR = vec4(dark, 1.0 - smoothstep(0.1, 0.8, shown));
}
"

var _shown: PackedByteArray  # how visible each tile is, row by row
var _size := Vector2i.ZERO
var _coming := {}  # tile (its place in _shown) -> how visible it is so far, 0 to 1
var _picture: ImageTexture


func _init(room: Dictionary, terrain: Terrain) -> void:
	name = "Unseen"
	_size = room["size"]
	_shown = _bytes(room["seen"])
	_picture = ImageTexture.create_from_image(_image(_shown))
	texture = _picture
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	centered = false
	z_index = 60
	scale = Vector2(terrain.tile_set.tile_size)
	position = Vector2(terrain.get_used_rect().position) * scale
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = SHADER
	paint.set_shader_parameter("rock", ImageTexture.create_from_image(_image(terrain.rock_map())))
	paint.set_shader_parameter("dark", COLOR)
	material = paint


func _process(delta: float) -> void:
	visible = not Debug.see_all
	if _coming.is_empty():
		return
	for tile: int in _coming.keys():
		_coming[tile] += delta / FADE_TIME
		_shown[tile] = int(minf(_coming[tile], 1.0) * 255.0)
		if _coming[tile] >= 1.0:
			_coming.erase(tile)
	_picture.update(_image(_shown))


## You've just seen these for the first time.
func reveal(tiles: Array[Vector2i], at_once := false) -> void:
	for tile in tiles:
		_coming[tile.y * _size.x + tile.x] = 1.0 if at_once else 0.0


## How visible a tile is, 0 to 255.
func shows(tile: Vector2i) -> int:
	return _shown[tile.y * _size.x + tile.x]


func _image(bytes: PackedByteArray) -> Image:
	return Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_L8, bytes)


## From one bit for each tile (see WorldMap) to one byte.
func _bytes(bits: PackedByteArray) -> PackedByteArray:
	var eight: Array[PackedByteArray] = []
	for byte in 256:
		var eight_tiles := PackedByteArray()
		for i in 8:
			eight_tiles.append(255 if (byte >> i) & 1 else 0)
		eight.append(eight_tiles)
	var out := PackedByteArray()
	for byte in bits:
		out.append_array(eight[byte])
	out.resize(_size.x * _size.y)
	return out
