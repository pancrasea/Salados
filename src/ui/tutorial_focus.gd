class_name TutorialFocus extends CanvasLayer

## Resaltado contextual del tutorial. Mantiene visibles los objetivos mientras
## deja pasar el mouse para que el jugador pueda pulsar la flecha iluminada.
const _SHADER_CODE := """
shader_type canvas_item;
uniform vec4 focus_a = vec4(0.0);
uniform vec4 focus_b = vec4(0.0);
uniform vec2 viewport_size = vec2(1280.0, 720.0);
uniform float dim_alpha = 0.72;

bool inside_focus(vec2 point, vec4 focus) {
    return focus.z > 0.0 && point.x >= focus.x && point.y >= focus.y
        && point.x <= focus.x + focus.z && point.y <= focus.y + focus.w;
}

void fragment() {
    vec2 point = UV * viewport_size;
    float alpha = (inside_focus(point, focus_a) || inside_focus(point, focus_b))
        ? 0.0 : dim_alpha;
    COLOR = vec4(0.015, 0.02, 0.025, alpha);
}
"""

class FocusPainter extends Control:

	var targets: Array[CanvasItem] = []
	var arrow_color := Color("#f5d477")

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var rects: Array[Rect2] = []
		for target in targets:
			if is_instance_valid(target) and target.is_visible_in_tree():
				var rect := _target_rect(target).grow(8.0)
				rects.append(rect)
				draw_rect(rect, arrow_color, false, 3.0)
		if rects.size() < 2:
			return
		# Une ambos focos con una flecha para explicar el orden de la acción.
		var start := rects[0].get_center()
		var end := rects[1].get_center()
		var direction := (end - start).normalized()
		var line_end := end - direction * 18.0
		draw_line(start, line_end, arrow_color, 4.0, true)
		var perpendicular := Vector2(-direction.y, direction.x)
		var head := PackedVector2Array([
			end,
			end - direction * 24.0 + perpendicular * 11.0,
			end - direction * 24.0 - perpendicular * 11.0,
		])
		draw_colored_polygon(head, arrow_color)

	func _target_rect(target: CanvasItem) -> Rect2:
		if target is Control:
			return (target as Control).get_global_rect()
		var sprite := target as Sprite2D
		if sprite != null and sprite.texture != null:
			var size := sprite.texture.get_size() * sprite.global_transform.get_scale().abs()
			return Rect2(sprite.get_global_transform_with_canvas().origin - size * 0.5, size)
		return Rect2(target.get_global_transform_with_canvas().origin - Vector2(40.0, 40.0), Vector2(80.0, 80.0))


var _targets: Array[CanvasItem] = []
var _dim: ColorRect
var _painter: FocusPainter
var _message: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 90
	_build_overlay()
	hide()


func _build_overlay() -> void:
	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = _SHADER_CODE
	var material := ShaderMaterial.new()
	material.shader = shader
	_dim.material = material
	add_child(_dim)

	_painter = FocusPainter.new()
	_painter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_painter)

	_message = Label.new()
	_message.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_message.position = Vector2(-430.0, 76.0)
	_message.size = Vector2(860.0, 72.0)
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.add_theme_color_override("font_color", Color("#fff4c7"))
	_message.add_theme_color_override("font_outline_color", Color("#101519"))
	_message.add_theme_constant_override("outline_size", 7)
	_message.add_theme_font_size_override("font_size", 28)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.text = tr("TUTORIAL_FOCUS_ORDER")
	add_child(_message)


## Ilumina los controles recibidos y conserva el input del juego.
func show_targets(targets: Array[CanvasItem], message_key: String = "TUTORIAL_FOCUS_ORDER") -> void:
	_targets.clear()
	for target in targets:
		if target != null and is_instance_valid(target):
			_targets.append(target)
	_painter.targets = _targets
	_message.text = tr(message_key)
	show()
	_update_shader()


func _process(_delta: float) -> void:
	if visible:
		_update_shader()


func _update_shader() -> void:
	if _dim == null:
		return
	var material := _dim.material as ShaderMaterial
	if material == null:
		return
	var size := get_viewport().get_visible_rect().size
	material.set_shader_parameter("viewport_size", size)
	var rects: Array[Rect2] = []
	for target in _targets:
		if is_instance_valid(target) and target.is_visible_in_tree():
			rects.append(_target_rect(target).grow(8.0))
	material.set_shader_parameter("focus_a", _shader_rect(rects[0], size) if rects.size() > 0 else Vector4.ZERO)
	material.set_shader_parameter("focus_b", _shader_rect(rects[1], size) if rects.size() > 1 else Vector4.ZERO)


func _shader_rect(rect: Rect2, _size: Vector2) -> Vector4:
	return Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y)


func _target_rect(target: CanvasItem) -> Rect2:
	if target is Control:
		return (target as Control).get_global_rect()
	var sprite := target as Sprite2D
	if sprite != null and sprite.texture != null:
		var size := sprite.texture.get_size() * sprite.global_transform.get_scale().abs()
		return Rect2(sprite.get_global_transform_with_canvas().origin - size * 0.5, size)
	return Rect2(target.get_global_transform_with_canvas().origin - Vector2(40.0, 40.0), Vector2(80.0, 80.0))


func clear_focus() -> void:
	hide()
	_targets.clear()
	if _painter != null:
		_painter.targets.clear()
