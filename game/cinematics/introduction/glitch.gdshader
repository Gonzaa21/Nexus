shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float bands = 28.0;
uniform float max_shift = 0.12;
uniform float rgb_split = 0.012;
uniform float grain = 0.18;

float hash11(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	if (intensity <= 0.001) {
		COLOR = vec4(0.0);
	} else {
		vec2 uv = SCREEN_UV;
		float tick = floor(TIME * 14.0);
		float band = floor(uv.y * bands);
		float hit = step(0.62, hash11(band * 3.7 + tick * 11.3));
		float shift = (hash11(band + tick * 17.0) - 0.5) * 2.0 * max_shift * intensity * hit;
		float split = rgb_split * intensity * hit;

		float r = texture(screen_tex, vec2(clamp(uv.x + shift + split, 0.0, 1.0), uv.y)).r;
		float g = texture(screen_tex, vec2(clamp(uv.x + shift, 0.0, 1.0), uv.y)).g;
		float b = texture(screen_tex, vec2(clamp(uv.x + shift - split, 0.0, 1.0), uv.y)).b;
		vec3 col = vec3(r, g, b);

		float n = hash21(floor(uv * vec2(480.0, 272.0)) + tick);
		col += (n - 0.5) * grain * intensity;
		COLOR = vec4(col, 1.0);
	}
}