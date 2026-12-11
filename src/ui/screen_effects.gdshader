shader_type canvas_item;
render_mode blend_mix;

uniform float rain_strength : hint_range(0.0, 1.0) = 0.0;
uniform float heat_strength : hint_range(0.0, 1.0) = 0.0;
uniform float blackout_strength : hint_range(0.0, 1.0) = 0.0;
uniform float tunnel_strength : hint_range(0.0, 1.0) = 0.0;

float random_column(float value) {
	return fract(sin(value * 127.1) * 43758.5453);
}

float random_cell(vec2 value) {
	return fract(sin(dot(value, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float column = floor(uv.x * 220.0);
	float line = 1.0 - smoothstep(0.06, 0.20, abs(fract(uv.x * 220.0) - 0.5));
	// UV.y crece hacia abajo: restar TIME desplaza cada estela en esa dirección.
	float phase = fract(uv.y * 4.0 - TIME * (1.3 + random_column(column) * 1.2) + random_column(column + 31.0));
	float streak = smoothstep(0.83, 0.88, phase) * (1.0 - smoothstep(0.97, 1.0, phase));
	float rain = line * streak * step(0.68, random_column(column + 83.0)) * 0.24 * rain_strength;

	// Bandas ondulantes y motas blancas que ascienden lentamente con el calor.
	float wave = 0.5 + 0.5 * sin(uv.y * 72.0 - TIME * 3.5 + sin(uv.x * 18.0 + TIME) * 2.0);
	// El tinte soleado usa el 80 % de la opacidad anterior.
	float heat = (0.264 + wave * 0.032) * heat_strength;
	vec2 dust_uv = vec2(uv.x * 52.0, uv.y * 30.0 + TIME * 0.35);
	vec2 dust_cell = floor(dust_uv);
	vec2 dust_point = vec2(random_cell(dust_cell + 13.0), random_cell(dust_cell + 57.0));
	float dust = (1.0 - smoothstep(0.030, 0.110, distance(fract(dust_uv), dust_point)));
	dust *= step(0.965, random_cell(dust_cell + 91.0)) * 0.18 * heat_strength;

	vec2 from_center = (uv - vec2(0.5)) * vec2(1.45, 1.0);
	float tunnel = smoothstep(0.31, 0.82, length(from_center)) * 0.32 * tunnel_strength;
	float blackout = 0.5 * blackout_strength;

	// Composición de capas: el apagón a 1.0 deja el brillo en ~50 %.
	vec3 premultiplied = vec3(0.58, 0.73, 0.86) * rain;
	float alpha = rain;
	premultiplied = vec3(1.0, 0.68, 0.16) * heat + premultiplied * (1.0 - heat);
	alpha = heat + alpha * (1.0 - heat);
	premultiplied = vec3(1.0) * dust + premultiplied * (1.0 - dust);
	alpha = dust + alpha * (1.0 - dust);
	premultiplied *= 1.0 - blackout;
	alpha = blackout + alpha * (1.0 - blackout);
	premultiplied = vec3(0.01, 0.015, 0.025) * tunnel + premultiplied * (1.0 - tunnel);
	alpha = tunnel + alpha * (1.0 - tunnel);
	COLOR = vec4(premultiplied / max(alpha, 0.001), alpha);
}
