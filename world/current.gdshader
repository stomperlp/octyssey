shader_type canvas_item;
// Streaks drifting along a stream. UV is in pixels: x across it, y along it from where it
// comes out. The faster it is, the longer and brighter they are.

uniform vec2 size = vec2(128.0, 320.0);
uniform float speed = 400.0;

const float LANE = 10.0;

float random(float of) {
	return fract(sin(of * 91.7) * 4375.5);
}

void fragment() {
	float lane = floor(UV.x / LANE);
	float own = random(lane + 1.0);
	float strength = clamp(speed / 400.0, 0.25, 1.5);
	float gap = 130.0 + 150.0 * own;
	float along = fract((UV.y - TIME * speed * (0.45 + 0.3 * own)) / gap + own * 7.0);
	float streak = smoothstep(0.55 - 0.3 * strength, 0.92, along) * (1.0 - smoothstep(0.92, 0.97, along));
	streak *= 1.0 - smoothstep(0.8, 1.8, abs(fract(UV.x / LANE) - 0.5) * LANE);
	streak *= step(0.3, random(lane + 40.0));
	float edge = smoothstep(0.0, 16.0, UV.x) * smoothstep(0.0, 16.0, size.x - UV.x);
	edge *= smoothstep(0.0, 24.0, UV.y) * smoothstep(0.0, 96.0, size.y - UV.y);
	COLOR = vec4(COLOR.rgb, edge * (0.05 + 0.05 * strength + 0.4 * strength * streak));
}
