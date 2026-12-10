class_name MinigameFly extends Control

## El Control ocupa el doble del diámetro visible de la mosca para que
## acertar con el mouse sea permisivo. `clicked` se emite una sola vez.
signal clicked(fly: MinigameFly)

@export_range(6.0, 40.0, 1.0) var radius: float = 13.0

var _hovered: bool = false
var _clicked: bool = false


func _ready() -> void:
	size = Vector2.ONE * radius * 4.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))


func _draw() -> void:
	var center := size / 2.0
	if _hovered:
		draw_circle(center, radius + 6.0, Color(0.35, 0.93, 0.47, 0.55))
	draw_circle(center, radius, Color(0.15, 0.11, 0.19))
	draw_arc(center, radius, 0.0, TAU, 24, Color(0.82, 0.47, 0.91), 2.0)


func _set_hover(hovered: bool) -> void:
	_hovered = hovered
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _clicked or not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
		_clicked = true
		clicked.emit(self)
		accept_event()
