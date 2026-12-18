extends "res://src/ui/minigame_demo.gd"

## Minijuego 3: cada fusible alterna entre apagado y encendido al pulsarlo.
## Emite `finished(true)` cuando los tres están encendidos; el timer pierde.

const FUSE_OFF := preload("res://assets/sprites/minigames/objects/fusible_apagado.png")
const FUSE_ON := preload("res://assets/sprites/minigames/objects/fusible_encendid.png")

@onready var _fuses: Array[Button] = [
	$Overlay/Center/Panel/Margin/Content/FuseBox/Indicators/Fuse1,
	$Overlay/Center/Panel/Margin/Content/FuseBox/Indicators/Fuse2,
	$Overlay/Center/Panel/Margin/Content/FuseBox/Indicators/Fuse3,
]

var _activated: Array[bool] = [false, false, false]


func _ready() -> void:
	var count := level_config.minigame_fuse_count if level_config != null else 3
	# Reutiliza los mismos botones y distribuye los adicionales dentro de la caja.
	for index in range(_fuses.size(), count):
		var button := _fuses[0].duplicate() as Button
		button.name = "Fuse%d" % (index + 1)
		_fuses[0].get_parent().add_child(button)
		_fuses.append(button)
		_activated.append(false)
	if count > 3:
		for button in _fuses:
			button.custom_minimum_size.y = 70.0 * 3.0 / count
	_activated[1] = level_config != null and level_config.minigame_middle_fuse_on
	_timer.timeout.connect(_finish.bind(false))
	_timer.start(time_limit_seconds)
	_update_time_label()
	for index in _fuses.size():
		_fuses[index].pressed.connect(_on_fuse_pressed.bind(index))
		_update_fuse(index)


func _on_fuse_pressed(index: int) -> void:
	if _completed:
		return
	AudioManager.play_sound(AudioManager.SFX.HIT)
	_activated[index] = not _activated[index]
	_update_fuse(index)
	if not _activated.has(false):
		_finish(true)


## Conserva la hitbox del botón mientras cambia el arte del fusible.
func _update_fuse(index: int) -> void:
	var button := _fuses[index]
	button.icon = FUSE_ON if _activated[index] else FUSE_OFF
	var empty_style := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, empty_style)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
