extends CanvasLayer

## Navegación horizontal con topes: A/← retrocede, D/→ avanza.
## Corte/emplatado queda a la izquierda, clientes al centro y jugos a la derecha.

@onready var left: Control = $left
@onready var right: Control = $right
@onready var buttom: Control = $buttom
@onready var top: Control = $top
@onready var seccion_actual: Label = $SeccionActual

## Valores de GameManager.Side (FRONT, LEFT, RIGHT, BACK) repetidos como
## constantes locales para no depender del identificador global GameManager en
## arranques headless con `--script`.
const SIDE_FRONT: int = 0
const SIDE_LEFT: int = 1
const SIDE_RIGHT: int = 2
const SIDE_BACK: int = 3
const SWIPE_MIN_DISTANCE: float = 100.0
const SWIPE_HORIZONTAL_RATIO: float = 1.5
const SWIPE_BLOCKER_GROUP: StringName = &"station_swipe_blocker"

## Autoload GameManager resuelto por ruta (ver hud.gd).
var _game_manager: Node = null
var _warning_tweens: Dictionary = {}
var _flash_tweens: Dictionary = {}
var _swipe_finger: int = -1
var _swipe_origin: Vector2
var _swipe_last_position: Vector2
var _swipe_blocked: bool = false


func _ready() -> void:
	buttom.hide()
	top.hide()
	_game_manager = get_node_or_null("/root/GameManager")
	if _game_manager == null:
		return
	var station_signal: Signal = _game_manager.get("station_changed")
	station_signal.connect(_on_station_changed)
	_on_station_changed(int(_game_manager.call("current_side")))


## Atajos activos solo durante la partida; no repite al mantener la tecla.
func _input(event: InputEvent) -> void:
	if not visible or get_tree().paused or _game_manager == null:
		_swipe_finger = -1
		return
	if event is InputEventScreenTouch:
		_on_swipe_touch(event)
		return
	if event is InputEventScreenDrag:
		_track_swipe(event.index, event.position)
		return
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	match key_event.keycode:
		KEY_A, KEY_LEFT:
			_game_manager.call("turn_left")
		KEY_D, KEY_RIGHT:
			_game_manager.call("turn_right")
		_:
			return
	get_viewport().set_input_as_handled()


## Evalúa el gesto al levantar el dedo para permitir que se cancele al cruzar una zona.
func _on_swipe_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		if _swipe_finger != -1:
			_swipe_blocked = true
			return
		_swipe_finger = event.index
		_swipe_origin = event.position
		_swipe_last_position = event.position
		_swipe_blocked = false
		_track_swipe(event.index, event.position)
		return
	if event.index != _swipe_finger:
		return
	_track_swipe(event.index, event.position)
	_swipe_finger = -1
	if event.canceled or _swipe_blocked:
		return
	var delta := event.position - _swipe_origin
	if absf(delta.x) < SWIPE_MIN_DISTANCE or absf(delta.x) < absf(delta.y) * SWIPE_HORIZONTAL_RATIO:
		return
	# El dedo desplaza la vista actual y trae la estación del lado opuesto.
	_game_manager.call("turn_left" if delta.x > 0.0 else "turn_right")


## Invalida todo el gesto si arrastra un objeto o atraviesa una zona reservada.
func _track_swipe(finger: int, next_position: Vector2) -> void:
	if finger != _swipe_finger or _swipe_blocked:
		return
	if is_instance_valid(BaseItem.current_item_dragging) or not get_viewport().get_visible_rect().has_point(next_position):
		_swipe_blocked = true
		return
	for blocker in get_tree().get_nodes_in_group(SWIPE_BLOCKER_GROUP):
		if _swipe_crosses_blocker(blocker as CanvasItem, _swipe_last_position, next_position):
			_swipe_blocked = true
			return
	_swipe_last_position = next_position


## Convierte el recorrido a coordenadas locales para respetar la escala de cada estación.
func _swipe_crosses_blocker(blocker: CanvasItem, from: Vector2, to: Vector2) -> bool:
	if blocker == null:
		return false
	if not blocker.is_visible_in_tree():
		# Algunas zonas de trabajo solo muestran sus objetos; su rectángulo guía está oculto.
		var station := blocker.get_parent() as Station
		if not blocker.get_meta(&"swipe_when_hidden", false) or station == null or not station.is_visible_in_tree():
			return false
	var bounds: Rect2
	if blocker is CollisionShape2D:
		var collision := blocker as CollisionShape2D
		var area := collision.get_parent() as Area2D
		var rectangle := collision.shape as RectangleShape2D
		if collision.disabled or area == null or not area.input_pickable or rectangle == null:
			return false
		bounds = Rect2(-rectangle.size * 0.5, rectangle.size)
	elif blocker is Control:
		bounds = Rect2(Vector2.ZERO, (blocker as Control).size)
	else:
		return false
	var inverse := blocker.get_global_transform_with_canvas().affine_inverse()
	var start := inverse * from
	var end := inverse * to
	if bounds.has_point(start) or bounds.has_point(end):
		return true
	if start == end:
		return false
	var top_right := Vector2(bounds.end.x, bounds.position.y)
	var bottom_left := Vector2(bounds.position.x, bounds.end.y)
	return Geometry2D.segment_intersects_segment(start, end, bounds.position, top_right) != null \
		or Geometry2D.segment_intersects_segment(start, end, top_right, bounds.end) != null \
		or Geometry2D.segment_intersects_segment(start, end, bounds.end, bottom_left) != null \
		or Geometry2D.segment_intersects_segment(start, end, bottom_left, bounds.position) != null


func _on_left_gui_input(event: InputEvent) -> void:
	if _game_manager != null and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_game_manager.call("turn_left")


func _on_right_gui_input(event: InputEvent) -> void:
	if _game_manager != null and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_game_manager.call("turn_right")


## Parpadeo continuo de una flecha mientras una estación necesita atención.
## Desactivarlo restaura de inmediato el color normal.
func set_arrow_warning(side: int, enabled: bool) -> void:
	var arrow := _arrow_for_side(side)
	if arrow == null:
		return
	if not enabled:
		var active := _warning_tweens.get(side) as Tween
		if active != null:
			active.kill()
		_warning_tweens.erase(side)
		arrow.modulate = Color.WHITE
		return
	if _warning_tweens.has(side):
		return
	var tween := create_tween().set_loops()
	tween.tween_property(arrow, "modulate", Color(1.0, 0.2, 0.2, 0.25), 0.38)
	tween.tween_property(arrow, "modulate", Color(1.0, 0.2, 0.2, 1.0), 0.38)
	_warning_tweens[side] = tween


## Aviso corto tras un clic rechazado por falta de espacio.
func flash_arrow(side: int) -> void:
	var arrow := _arrow_for_side(side)
	if arrow == null:
		return
	var previous := _flash_tweens.get(side) as Tween
	if previous != null:
		previous.kill()
	arrow.modulate = Color.WHITE
	var tween := create_tween()
	for pulse in 4:
		tween.tween_property(arrow, "modulate", Color(1.0, 0.2, 0.2, 0.25), 0.14)
		tween.tween_property(arrow, "modulate", Color.WHITE, 0.14)
	_flash_tweens[side] = tween


func _arrow_for_side(side: int) -> Control:
	match side:
		SIDE_FRONT: return $top/Flecha
		SIDE_LEFT: return $left/Flecha
		SIDE_RIGHT: return $right/Flecha
		SIDE_BACK: return $buttom/Flecha
	return null


func _on_station_changed(side: int) -> void:
	_swipe_finger = -1
	seccion_actual.text = tr("NAV_SECTION").format({"section": _side_name(side)})
	# Los botones desaparecen al llegar al extremo correspondiente.
	left.visible = side != SIDE_LEFT
	right.visible = side != SIDE_BACK


## Nombre visible de cada lado para la etiqueta de sección actual.
func _side_name(side: int) -> String:
	match side:
		SIDE_FRONT:
			return tr("NAV_FRONT")
		SIDE_LEFT:
			return tr("NAV_LEFT")
		SIDE_RIGHT:
			return tr("NAV_RIGHT")
		SIDE_BACK:
			return tr("NAV_BACK")
	return "DESCONOCIDA"
