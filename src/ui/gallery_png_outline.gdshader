shader_type canvas_item;

// Contorno blanco sobre los bordes alfa de PNG con transparencia.
uniform float outline_pixels : hint_range(1.0, 24.0) = 6.0;

void fragment() {
	vec4 image = texture(TEXTURE, UV);
	vec2 step_uv = TEXTURE_PIXEL_SIZE * outline_pixels;
	float around = 0.0;
	around = max(around, texture(TEXTURE, UV + vec2(step_uv.x, 0.0)).a);
	around = max(around, texture(TEXTURE, UV - vec2(step_uv.x, 0.0)).a);
	around = max(around, texture(TEXTURE, UV + vec2(0.0, step_uv.y)).a);
	around = max(around, texture(TEXTURE, UV - vec2(0.0, step_uv.y)).a);
	around = max(around, texture(TEXTURE, UV + step_uv).a);
	around = max(around, texture(TEXTURE, UV - step_uv).a);
	around = max(around, texture(TEXTURE, UV + vec2(step_uv.x, -step_uv.y)).a);
	around = max(around, texture(TEXTURE, UV + vec2(-step_uv.x, step_uv.y)).a);
	float border = clamp(around - image.a, 0.0, 1.0);
	COLOR = vec4(mix(image.rgb, vec3(1.0), border), max(image.a, border));
}
