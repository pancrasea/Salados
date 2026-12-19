shader_type canvas_item;

// Contorno del tutorial: borde sólido y halo suave alrededor de la silueta.
uniform vec4 outline_color : source_color = vec4(0.72, 1.0, 0.12, 1.0);
// Recorte del atlas en UV (posición y tamaño): evita leer sprites vecinos.
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
// Grosor del borde sólido en UV; compensa la escala de cada sprite.
uniform vec2 outline_uv = vec2(0.01);

float silhouette(sampler2D art, vec2 uv) {
	vec2 inside = step(region.xy, uv) * step(uv, region.xy + region.zw);
	// El umbral bajo cuenta el vidrio translúcido como parte de la silueta.
	return smoothstep(0.08, 0.2, texture(art, uv).a) * inside.x * inside.y;
}

void fragment() {
	float solid = silhouette(TEXTURE, UV);
	float halo = 0.0;
	for (int index = 0; index < 16; index++) {
		float angle = float(index) * 0.392699;
		vec2 offset = vec2(cos(angle), sin(angle)) * outline_uv;
		solid = max(solid, silhouette(TEXTURE, UV + offset));
		halo += silhouette(TEXTURE, UV + offset * 1.7) + silhouette(TEXTURE, UV + offset * 2.4);
	}
	float strength = max(solid, halo / 32.0 * 0.9);
	COLOR = vec4(outline_color.rgb, outline_color.a * strength);
}
