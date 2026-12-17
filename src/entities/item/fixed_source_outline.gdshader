shader_type canvas_item;

// Delinea cada silueta del sprite sin escalar ni desplazar el conjunto.
void fragment() {
	vec2 step_uv = TEXTURE_PIXEL_SIZE * 12.0;
	float alpha = texture(TEXTURE, UV).a;
	float edge = 0.0;
	for (int sample_index = 0; sample_index < 8; sample_index++) {
		float angle = float(sample_index) * 0.785398;
		vec2 direction = vec2(cos(angle), sin(angle));
		edge = max(edge, texture(TEXTURE, UV + direction * step_uv).a);
	}
	COLOR = vec4(0.27, 0.94, 0.43, max(edge - alpha, 0.0) * 0.95);
}
