shader_type canvas_item;

uniform float saturation : hint_range(0.0, 2.0) = 1.45;
uniform float brightness : hint_range(0.5, 1.6) = 1.15;
uniform float contrast : hint_range(0.5, 1.5) = 1.05;
uniform vec3 warm_tint = vec3(1.06, 1.0, 0.9);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 col = mix(vec3(l), c.rgb, saturation);
	col = (col - 0.5) * contrast + 0.5;
	col *= brightness * warm_tint;
	COLOR = vec4(clamp(col, 0.0, 1.0), c.a);
}
