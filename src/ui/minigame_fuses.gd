extends "res://src/ui/minigame_demo.gd"

## Minijuego 3: los tres fusibles permanecen verdes después de activarlos.
## Emite `finished(true)` cuando los tres están encendidos; el timer pierde.

@onready var _fuses: Array[Button] = [
	$Overlay/Center/Panel/Margin/Content/FuseBox/Indicators/Fuse1,
	$Overlay/Center/Panel/Margin/Content/FuseBox/Indicators/Fuse2,
	$Overlay/Center/Panel/Margin/Content/FuseBox/Indicators/Fuse3,
]

var _activated: Array[bool] = [false, false, false]


func _ready() -> void:
	_timer.timeout.connect(_finish.bind(false))
	_timer.start(time_limit_seconds)
	_update_time_label()
	for index in _fuses.size():
		_fuses[index].pressed.connect(_on_fuse_pressed.bind(index))
		_update_fuse(index)


func _on_fuse_pressed(index: int) -> void:
	if _activated[index]:
		return
	_activated[index] = true
	_update_fuse(index)
	if not _activated.has(false):
		_finish(true)


## El mismo botón conserva el verde en estados normal, hover y pressed.
func _update_fuse(index: int) -> void:
	var button := _fuses[index]
	var lit := _activated[index]
	button.add_theme_stylebox_override("normal", _fuse_style(lit, false))
	button.add_theme_stylebox_override("hover", _fuse_style(lit, true))
	button.add_theme_stylebox_override("pressed", _fuse_style(lit, false))
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _fuse_style(lit: bool, hovered: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	if lit:
		style.bg_color = Color(0.24, 0.82, 0.38) if hovered else Color(0.16, 0.68, 0.29)
		style.border_color = Color(0.60, 1.0, 0.66)
	else:
		style.bg_color = Color(0.92, 0.35, 0.35) if hovered else Color(0.72, 0.19, 0.21)
		style.border_color = Color(1.0, 0.61, 0.58)
	style.set_border_width_all(3)
	style.set_corner_radius_all(40)
	return style
