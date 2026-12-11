shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float distortion : hint_range(0.0, 0.6) = 0.30;
uniform float desaturate : hint_range(0.0, 1.0) = 0.35;
uniform vec3 tint = vec3(0.86, 1.0, 0.92);
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.16;
uniform float scanline_count = 136.0;
uniform float vignette : hint_range(0.0, 1.0) = 0.45;
uniform float grain : hint_range(0.0, 0.5) = 0.05;
uniform float flicker : hint_range(0.0, 0.2) = 0.02;
uniform float aberration : hint_range(0.0, 0.02) = 0.0015;

float hash11(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

vec2 barrel(vec2 uv, float k) {
	vec2 cc = uv - 0.5;
	return 0.5 + cc * (1.0 + k * dot(cc, cc));
}

void fragment() {
	vec2 uv = barrel(SCREEN_UV, distortion);
	vec3 col = vec3(0.0);

	if (uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
		col.r = texture(screen_tex, uv + vec2(aberration, 0.0)).r;
		col.g = texture(screen_tex, uv).g;
		col.b = texture(screen_tex, uv - vec2(aberration, 0.0)).b;

		float l = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(l), desaturate) * tint;

		float line = step(0.5, fract(uv.y * scanline_count));
		col *= 1.0 - scanline_strength * line;

		float d = distance(uv, vec2(0.5));
		col *= 1.0 - vignette * smoothstep(0.35, 0.85, d);

		float n = hash21(floor(uv * vec2(480.0, 272.0)) + floor(TIME * 12.0));
		col += (n - 0.5) * grain;
		col *= 1.0 + (hash11(floor(TIME * 20.0)) - 0.5) * flicker;
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}