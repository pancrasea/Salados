shader_type canvas_item;

void fragment() {
	float alpha = texture(TEXTURE, UV).a;
	COLOR = vec4(0.27, 0.94, 0.43, alpha * 0.95);
}
