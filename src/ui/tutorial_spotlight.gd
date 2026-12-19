extends Node2D
## Capa visual sin captura del ratón. Oscurece la pantalla salvo la silueta de
## cada objetivo, bordeada con un contorno verde lima que pulsa.
## Main la actualiza por cuadro: clear_targets(), add_*() y commit().

const OUTLINE_SHADER := preload("res://src/ui/tutorial_outline.gdshader")
const CUTOUT_SHADER := preload("res://src/ui/tutorial_cutout.gdshader")
const SHADE := Color(0.025, 0.035, 0.06, 0.78)
## Lima: se distingue del verde que usan los hovers normales del juego.
const GUIDE_COLOR := Color(0.72, 1.0, 0.12)
## El mismo verde de cutting_hover_outline; responde al cursor sobre el objetivo.
const HOVER_COLOR := Color(0.27, 0.94, 0.43)
const OUTLINE_PIXELS := 7.0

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


## Dibuja una silueta: un sprite (con shader) o un polígono en coordenadas del lienzo.
class Silhouette extends Node2D:
	var target: Dictionary = {}
	var color := Color.WHITE
	var is_cutout := false
	var shader_material := ShaderMaterial.new()

	func _draw() -> void:
		if target.is_empty():
			return
		if target.has("points"):
			_draw_polygon_target()
			return
		var to_canvas: Transform2D = target.transform
		draw_set_transform_matrix(to_canvas)
		var rect: Rect2 = target.rect
		var source: Rect2 = target.source
		# Deja espacio para el halo aunque el arte toque el borde de su textura.
		var padding: Vector2 = Vector2.ZERO if is_cutout else target.texel_outline * 2.5
		var ratio := rect.size / source.size
		rect = rect.grow_individual(padding.x * ratio.x, padding.y * ratio.y, padding.x * ratio.x, padding.y * ratio.y)
		source = source.grow_individual(padding.x, padding.y, padding.x, padding.y)
		# Recorta lo que otro objeto tapa, sin trazar contorno en ese corte.
		var hidden: float = maxf(rect.end.y - target.clip_bottom, 0.0)
		rect.size.y -= hidden
		source.size.y -= hidden / ratio.y
		if rect.size.y <= 0.0:
			return
		if target.flip_h:
			rect.size.x = -rect.size.x
		if target.flip_v:
			rect.size.y = -rect.size.y
		draw_texture_rect_region(target.texture, rect, source, Color.WHITE, false, false)

	func _draw_polygon_target() -> void:
		var points: PackedVector2Array = target.points
		if is_cutout:
			draw_colored_polygon(points, Color.WHITE)
			return
		for ring: Vector2 in [Vector2(2.2, 0.18), Vector2(1.6, 0.3), Vector2(1.0, 1.0)]:
			for polygon in Geometry2D.offset_polygon(points, OUTLINE_PIXELS * ring.x, Geometry2D.JOIN_ROUND):
				draw_colored_polygon(polygon, Color(color, color.a * ring.y))


func _ready() -> void:
	add_child(_group)
	for layer: Node2D in [_shade, _outline_layer, _cutout_layer]:
		_group.add_child(layer)
	add_child(_arrow)
	_shade.draw.connect(func() -> void: _shade.draw_rect(get_viewport_rect(), SHADE))
	_arrow.draw.connect(_draw_arrow)


func _process(delta: float) -> void:
	_phase += delta * 4.0
	_refresh_colors()


func clear_targets() -> void:
	_targets.clear()


func has_targets() -> bool:
	return not _targets.is_empty()


## Admite Sprite2D y AnimatedSprite2D. `hit_shape` es su área de clic, usada solo
## para el color de hover; sin ella se toma el rectángulo del sprite.
## `clip_y` (coordenadas del lienzo) oculta la parte del sprite que queda tapada.
func add_sprite(sprite: Node2D, hit_shape: CollisionShape2D = null, clip_y: float = INF) -> void:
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
		"texel_outline": Vector2.ONE * OUTLINE_PIXELS / scaling,
		"clip_bottom": INF if clip_y == INF else (to_canvas.affine_inverse() * Vector2(to_canvas.origin.x, clip_y)).y,
		"center": to_canvas * rect.get_center(), "hit": hit_shape,
	})


## Para arte sin sprite propio. Los puntos son locales a `node`.
func add_polygon(node: CanvasItem, points: PackedVector2Array, hit_shape: CollisionShape2D = null) -> void:
	var canvas_points := node.get_global_transform_with_canvas() * points
	var center := Vector2.ZERO
	for point in canvas_points:
		center += point / canvas_points.size()
	_targets.append({"points": canvas_points, "center": center, "hit": hit_shape})


func add_circle(node: CanvasItem, center: Vector2, radius: float) -> void:
	var points := PackedVector2Array()
	for index in 48:
		points.append(center + Vector2.from_angle(TAU * index / 48.0) * radius)
	add_polygon(node, points)


## Aplica los objetivos reunidos en este cuadro, reutilizando las siluetas.
func commit() -> void:
	while _outlines.size() < _targets.size():
		_outlines.append(_new_silhouette(_outline_layer, OUTLINE_SHADER, false))
		_cutouts.append(_new_silhouette(_cutout_layer, CUTOUT_SHADER, true))
	for index in _outlines.size():
		var target: Dictionary = _targets[index] if index < _targets.size() else {}
		for silhouette: Silhouette in [_outlines[index], _cutouts[index]]:
			silhouette.target = target
			# El contorno de un polígono ya se dibuja con su color final.
			silhouette.material = null if target.has("points") and not silhouette.is_cutout else silhouette.shader_material
			var region := Vector4(0.0, 0.0, 1.0, 1.0)
			if target.has("texture"):
				var sheet: Vector2 = target.texture.get_size()
				var source: Rect2 = target.source
				region = Vector4(source.position.x / sheet.x, source.position.y / sheet.y, source.size.x / sheet.x, source.size.y / sheet.y)
				if not silhouette.is_cutout:
					silhouette.shader_material.set_shader_parameter("outline_uv", target.texel_outline / sheet)
			silhouette.shader_material.set_shader_parameter("region", region)
			silhouette.queue_redraw()
	_shade.queue_redraw()
	_refresh_colors()


func _new_silhouette(layer: Node2D, shader: Shader, is_cutout: bool) -> Silhouette:
	var silhouette := Silhouette.new()
	silhouette.is_cutout = is_cutout
	silhouette.shader_material.shader = shader
	layer.add_child(silhouette)
	return silhouette


func _refresh_colors() -> void:
	var pulse := 0.8 + 0.2 * sin(_phase)
	for index in mini(_targets.size(), _outlines.size()):
		var color := HOVER_COLOR if _is_hovered(_targets[index]) else Color(GUIDE_COLOR, pulse)
		var outline := _outlines[index]
		outline.color = color
		outline.shader_material.set_shader_parameter("outline_color", color)
		if _targets[index].has("points"):
			outline.queue_redraw()
	_arrow.queue_redraw()


func _is_hovered(target: Dictionary) -> bool:
	var mouse := get_viewport().get_mouse_position()
	if is_instance_valid(target.hit):
		var hit: CollisionShape2D = target.hit
		return hit.shape.get_rect().has_point(hit.get_global_transform_with_canvas().affine_inverse() * mouse)
	if target.has("points"):
		return Geometry2D.is_point_in_polygon(mouse, target.points)
	return (target.rect as Rect2).has_point((target.transform as Transform2D).affine_inverse() * mouse)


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
