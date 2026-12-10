shader_type canvas_item;
render_mode blend_mix;

uniform float rain_strength : hint_range(0.0, 1.0) = 0.0;
uniform float tunnel_strength : hint_range(0.0, 1.0) = 0.0;

float random_column(float value) {
	return fract(sin(value * 127.1) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float column = floor(uv.x * 220.0);
	float line = 1.0 - smoothstep(0.06, 0.20, abs(fract(uv.x * 220.0) - 0.5));
	// UV.y crece hacia abajo: restar TIME desplaza cada estela en esa dirección.
	float phase = fract(uv.y * 4.0 - TIME * (1.3 + random_column(column) * 1.2) + random_column(column + 31.0));
	float streak = smoothstep(0.83, 0.88, phase) * (1.0 - smoothstep(0.97, 1.0, phase));
	float rain = line * streak * step(0.68, random_column(column + 83.0)) * 0.24 * rain_strength;

	vec2 from_center = (uv - vec2(0.5)) * vec2(1.45, 1.0);
	float tunnel = smoothstep(0.31, 0.82, length(from_center)) * 0.32 * tunnel_strength;
	float alpha = rain + tunnel * (1.0 - rain);
	vec3 color = mix(vec3(0.58, 0.73, 0.86), vec3(0.01, 0.015, 0.025), tunnel / max(alpha, 0.001));
	COLOR = vec4(color, alpha);
}
