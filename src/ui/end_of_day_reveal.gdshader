shader_type canvas_item;

// La ondulación se disipa al completarse la aparición del fondo.
uniform float reveal : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = UV;
	float strength = (1.0 - reveal) * 0.018;
	uv.x += sin(UV.y * 17.0 + reveal * 9.0) * strength;
	uv.y += cos(UV.x * 14.0 - reveal * 7.0) * strength;
	vec4 artwork = texture(TEXTURE, clamp(uv, vec2(0.001), vec2(0.999)));
	COLOR = vec4(artwork.rgb, artwork.a * reveal);
}
