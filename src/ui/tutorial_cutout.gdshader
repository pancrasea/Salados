shader_type canvas_item;
// Borra la sombra del CanvasGroup con la forma exacta del sprite o polígono.
render_mode blend_mul;

uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);

void fragment() {
	vec2 inside = step(region.xy, UV) * step(UV, region.xy + region.zw);
	// El vidrio translúcido también queda libre de sombra.
	COLOR = vec4(1.0 - smoothstep(0.0, 0.2, texture(TEXTURE, UV).a) * inside.x * inside.y);
}
