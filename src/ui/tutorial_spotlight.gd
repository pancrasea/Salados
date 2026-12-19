extends Node2D
## Capa visual sin captura del ratón. Oscurece la pantalla salvo la silueta de
## cada objetivo, con un contorno verde liso (sin halo ni pulso, por rendimiento web).
## Main la actualiza por cuadro: clear_targets(), add_*() y commit().

const CUTOUT_SHADER := preload("res://src/ui/tutorial_cutout.gdshader")
## Verde plano de una sola lectura de textura, el mismo de los hovers del juego.
const OUTLINE_SHADER := preload("res://src/entities/item/cutting_hover_outline.gdshader")
const OUTLINE_COLOR := Color(0.27, 0.94, 0.43, 0.95)
const OUTLINE_PIXELS := 7.0
const SHADE := Color(0.025, 0.035, 0.06, 0.78)
## Color de la flecha de navegación.
const GUIDE_COLOR := Color(0.72, 1.0, 0.12)

## Sentido de la flecha adicional de navegación: -1, 0 (sin flecha) o 1.
var direction: int = 0
var _phase: float = 0.0
var _targets: Array[Dictionary] = []
var _outlines: Array[Silhouette] = []
var _cutouts: Array[Silhouette] = []
## El grupo compone sombra, contornos y recortes antes de pasar a la pantalla.
var _group := CanvasGroup.new()
var _shade := Node2D.new()
var _outline_layer := Node2D.new()
var _cutout_layer := Node2D.new()
var _arrow := Node2D.new()


## Dibuja una silueta, como contorno o como recorte: un sprite (con shader) o un polígono en coordenadas del lienzo.
class Silhouette extends Node2D:
	var target: Dictionary = {}
	var is_cutout := false
	var shader_material := ShaderMaterial.new()

	func _draw() -> void:
		if target.is_empty():
			return
		if target.has("points"):
			_draw_polygon_target()
			return
		var to_canvas: Transform2D = target.transform
		var rect: Rect2 = target.rect
		var source: Rect2 = target.source
		var ratio := rect.size / source.size
		# Recorta lo que otro objeto tapa.
		var hidden: float = maxf(rect.end.y - target.clip_bottom, 0.0)
		rect.size.y -= hidden
		source.size.y -= hidden / ratio.y
		if rect.size.y <= 0.0:
			return
		if target.flip_h:
			rect.size.x = -rect.size.x
		if target.flip_v:
			rect.size.y = -rect.size.y
		if is_cutout:
			draw_set_transform_matrix(to_canvas)
			draw_texture_rect_region(target.texture, rect, source, Color.WHITE, false, false)
			return
		# Ocho copias desplazadas forman el borde; el recorte borra el interior.
		for index in 8:
			var offset := Vector2.from_angle(TAU * index / 8.0) * OUTLINE_PIXELS
			# No asoma por debajo del objeto que tapa al sprite.
			if target.clip_bottom != INF and offset.y > 0.1:
				continue
			draw_set_transform_matrix(Transform2D(0.0, offset) * to_canvas)
			draw_texture_rect_region(target.texture, rect, source, Color.WHITE, false, false)

	func _draw_polygon_target() -> void:
		if is_cutout:
			draw_colored_polygon(target.points, Color.WHITE)
			return
		for polygon in Geometry2D.offset_polygon(target.points, OUTLINE_PIXELS, Geometry2D.JOIN_ROUND):
			draw_colored_polygon(polygon, OUTLINE_COLOR)


func _ready() -> void:
	add_child(_group)
	for layer: Node2D in [_shade, _outline_layer, _cutout_layer]:
		_group.add_child(layer)
	add_child(_arrow)
	_shade.draw.connect(func() -> void: _shade.draw_rect(get_viewport_rect(), SHADE))
	_arrow.draw.connect(_draw_arrow)


func _process(delta: float) -> void:
	_phase += delta * 4.0
	_arrow.queue_redraw()


func clear_targets() -> void:
	_targets.clear()


func has_targets() -> bool:
	return not _targets.is_empty()


## Admite Sprite2D y AnimatedSprite2D. `_hit_shape` se conserva por compatibilidad
## con quienes llaman; ya no se usa porque el contorno no cambia con el cursor.
## `clip_y` (coordenadas del lienzo) oculta la parte del sprite que queda tapada.
func add_sprite(sprite: Node2D, _hit_shape: CollisionShape2D = null, clip_y: float = INF) -> void:
	if not is_instance_valid(sprite) or not sprite.is_visible_in_tree():
		return
	var texture: Texture2D
	if sprite is AnimatedSprite2D:
		texture = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	else:
		texture = (sprite as Sprite2D).texture
	if texture == null:
		return
	var size := texture.get_size()
	var rect := Rect2(sprite.offset - (size * 0.5 if sprite.centered else Vector2.ZERO), size)
	var source := Rect2(Vector2.ZERO, size)
	if texture is AtlasTexture:
		var atlas := texture as AtlasTexture
		source = atlas.region
		rect = Rect2(rect.position + atlas.margin.position, source.size)
		texture = atlas.atlas
	var to_canvas := sprite.get_global_transform_with_canvas()
	var scaling := to_canvas.get_scale().abs()
	if is_zero_approx(scaling.x) or is_zero_approx(scaling.y):
		return
	_targets.append({
		"texture": texture, "rect": rect, "source": source, "transform": to_canvas,
		"flip_h": sprite.flip_h, "flip_v": sprite.flip_v,
		"clip_bottom": INF if clip_y == INF else (to_canvas.affine_inverse() * Vector2(to_canvas.origin.x, clip_y)).y,
		"center": to_canvas * rect.get_center(),
	})


## Para arte sin sprite propio. Los puntos son locales a `node`.
func add_polygon(node: CanvasItem, points: PackedVector2Array, _hit_shape: CollisionShape2D = null) -> void:
	var canvas_points := node.get_global_transform_with_canvas() * points
	var center := Vector2.ZERO
	for point in canvas_points:
		center += point / canvas_points.size()
	_targets.append({"points": canvas_points, "center": center})


func add_circle(node: CanvasItem, center: Vector2, radius: float) -> void:
	var points := PackedVector2Array()
	for index in 48:
		points.append(center + Vector2.from_angle(TAU * index / 48.0) * radius)
	add_polygon(node, points)


## Aplica los objetivos reunidos en este cuadro, reutilizando las siluetas.
func commit() -> void:
	while _cutouts.size() < _targets.size():
		_outlines.append(_new_silhouette(_outline_layer, OUTLINE_SHADER, false))
		_cutouts.append(_new_silhouette(_cutout_layer, CUTOUT_SHADER, true))
	for index in _cutouts.size():
		var target: Dictionary = _targets[index] if index < _targets.size() else {}
		var outline := _outlines[index]
		var cutout := _cutouts[index]
		outline.target = target
		cutout.target = target
		# El contorno de un polígono ya se dibuja con su color final, sin shader.
		outline.material = null if target.has("points") else outline.shader_material
		var region := Vector4(0.0, 0.0, 1.0, 1.0)
		if target.has("texture"):
			var sheet: Vector2 = target.texture.get_size()
			var source: Rect2 = target.source
			region = Vector4(source.position.x / sheet.x, source.position.y / sheet.y, source.size.x / sheet.x, source.size.y / sheet.y)
		cutout.shader_material.set_shader_parameter("region", region)
		outline.queue_redraw()
		cutout.queue_redraw()
	_shade.queue_redraw()
	_arrow.queue_redraw()


func _new_silhouette(layer: Node2D, shader: Shader, is_cutout: bool) -> Silhouette:
	var silhouette := Silhouette.new()
	silhouette.is_cutout = is_cutout
	silhouette.shader_material.shader = shader
	silhouette.material = silhouette.shader_material
	layer.add_child(silhouette)
	return silhouette


## Una flecha adicional apunta directamente al botón de navegación.
func _draw_arrow() -> void:
	if direction == 0 or _targets.is_empty():
		return
	var center: Vector2 = _targets[0].center - Vector2(direction * (115.0 + 12.0 * sin(_phase)), 0)
	var points := PackedVector2Array()
	for point: Vector2 in [Vector2(-42,-15), Vector2(5,-15), Vector2(5,-34), Vector2(48,0), Vector2(5,34), Vector2(5,15), Vector2(-42,15)]:
		points.append(center + Vector2(point.x * direction, point.y))
	_arrow.draw_colored_polygon(points, Color(GUIDE_COLOR, 0.8 + 0.2 * sin(_phase)))
	points.append(points[0])
	_arrow.draw_polyline(points, Color(0.06, 0.15, 0.03), 4.0, true)
