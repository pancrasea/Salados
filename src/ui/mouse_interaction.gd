extends CanvasLayer

## Navegación horizontal circular: A/← retrocede, D/→ avanza.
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

## Autoload GameManager resuelto por ruta (ver hud.gd).
var _game_manager: Node = null
var _warning_tweens: Dictionary = {}
var _flash_tweens: Dictionary = {}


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
		return
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	match key_event.keycode:
		KEY_A, KEY_LEFT:
			_guided_turn(-1)
		KEY_D, KEY_RIGHT:
			_guided_turn(1)
		_:
			return
	get_viewport().set_input_as_handled()


func _on_left_gui_input(event: InputEvent) -> void:
	if _game_manager != null and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_guided_turn(-1)


func _on_right_gui_input(event: InputEvent) -> void:
	if _game_manager != null and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_guided_turn(1)


## Parpadeo continuo de una flecha mientras una estación necesita atención.
## Desactivarlo restaura de inmediato el color normal.
func set_arrow_warning(side: int, enabled: bool) -> void:
	# Los avisos de reposición pertenecen únicamente a corte y emplatado.
	if enabled and (_game_manager == null or int(_game_manager.call("current_side")) != SIDE_LEFT):
		enabled = false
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
	if _game_manager == null or int(_game_manager.call("current_side")) != SIDE_LEFT:
		return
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
	if side != SIDE_LEFT:
		for warning_side in _warning_tweens.keys():
			set_arrow_warning(warning_side, false)
		for flash_side in _flash_tweens.keys():
			var flash := _flash_tweens[flash_side] as Tween
			if flash != null:
				flash.kill()
			_arrow_for_side(flash_side).modulate = Color.WHITE
		_flash_tweens.clear()
	seccion_actual.text = tr("NAV_SECTION").format({"section": _side_name(side)})
	left.show()
	right.show()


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

## La guía limita la navegación al objetivo actual; el juego normal no cambia.
func _guided_turn(direction: int) -> void:
	var main := _game_manager.get("main") as Node
	if is_instance_valid(main) and not main.call("tutorial_allows_turn", direction):
		return
	_game_manager.call("turn_left" if direction < 0 else "turn_right")
