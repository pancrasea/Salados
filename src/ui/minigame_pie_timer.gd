@tool
class_name MinigamePieTimer extends Area2D

## Reloj visual: la porción rellena representa el tiempo restante. La escena
## de minijuego llama set_progress() usando el mismo Timer que decide la derrota.
## Su CollisionShape2D es la guía editable del centro y tamaño; no colisiona.
@export_range(8.0, 200.0, 1.0) var radius: float = 70.0:
	set(value):
		radius = value
		queue_redraw()
## Actívalo para posiciones ajustadas sobre el fondo tal como se ve en el editor.
## Los relojes antiguos usan directamente las coordenadas de la textura.
@export var use_editor_viewport_coordinates: bool = false

var _fraction: float = 1.0
var _background: TextureRect = null
var _art_transform: Transform2D = Transform2D.IDENTITY
var _last_shape_position: Vector2 = Vector2.INF
var _last_shape_radius: float = -1.0


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_background = get_node_or_null("../Overlay/Background") as TextureRect
	if _background == null:
		_background = get_node_or_null("../Background") as TextureRect
	if _background == null or _background.texture == null:
		return
	_art_transform = global_transform
	if use_editor_viewport_coordinates:
		var editor_size := Vector2(
			float(ProjectSettings.get_setting("display/window/size/viewport_width")),
			float(ProjectSettings.get_setting("display/window/size/viewport_height"))
		)
		if editor_size.x > 0.0 and editor_size.y > 0.0:
			# Quita el ajuste del fondo en la vista de diseño antes de aplicar el de juego.
			_art_transform = _fit_art(editor_size, Vector2.ZERO).affine_inverse() * _art_transform
	_background.resized.connect(_sync_with_background)
	_sync_with_background()


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		return
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null:
		return
	var circle := shape_node.shape as CircleShape2D
	var shape_radius := circle.radius if circle != null else radius
	if shape_node.position != _last_shape_position or shape_radius != _last_shape_radius:
		_last_shape_position = shape_node.position
		_last_shape_radius = shape_radius
		queue_redraw()


func _sync_with_background() -> void:
	if _background == null or _background.size.x <= 0.0 or _background.size.y <= 0.0:
		return
	global_transform = _fit_art(_background.size, _background.global_position) * _art_transform


## Replica el ajuste centrado del TextureRect sin cambiar la forma local del reloj.
func _fit_art(bounds: Vector2, top_left: Vector2) -> Transform2D:
	var art_size := _background.texture.get_size()
	if art_size.x <= 0.0 or art_size.y <= 0.0:
		return Transform2D.IDENTITY
	var fit := minf(bounds.x / art_size.x, bounds.y / art_size.y)
	var art_origin := top_left + (bounds - art_size * fit) * 0.5
	return Transform2D(Vector2.RIGHT * fit, Vector2.DOWN * fit, art_origin)


func set_progress(remaining: float, total: float) -> void:
	_fraction = clampf(remaining / maxf(total, 0.001), 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	var center := shape_node.position if shape_node != null else Vector2.ZERO
	var circle: CircleShape2D = shape_node.shape as CircleShape2D if shape_node != null else null
	var fill_radius := (circle.radius if circle != null else radius) - 4.0
	draw_circle(center, fill_radius, Color(0.08, 0.11, 0.10, 0.9))
	if _fraction <= 0.0:
		return
	var fill := Color(0.22, 0.86, 0.35) if _fraction >= 0.5 else Color(0.93, 0.21, 0.17)
	if _fraction >= 1.0:
		draw_circle(center, fill_radius, fill)
		return
	var wedge := PackedVector2Array([center])
	for step in 33:
		var angle := -PI * 0.5 + TAU * _fraction * float(step) / 32.0
		wedge.append(center + Vector2.from_angle(angle) * fill_radius)
	draw_colored_polygon(wedge, fill)
