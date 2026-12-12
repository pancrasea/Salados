shader_type canvas_item;

uniform float reveal : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// El barrido parte de la esquina inferior derecha del área con arte.
	vec2 from_corner = vec2(
		(1.0 - UV.x) * 1920.0 / 809.0,
		1.0 - UV.y * 1080.0 / 711.0
	);
	float diagonal = dot(clamp(from_corner, vec2(0.0), vec2(1.0)), vec2(0.5));
	float edge = mix(-0.04, 1.04, reveal);
	COLOR.a *= 1.0 - smoothstep(edge - 0.035, edge + 0.035, diagonal);
}
