extends CanvasLayer
class_name MinigameDemo

## Modal temporal de minijuego. `finished` solo informa el resultado elegido;
## Main cierra el modal y reanuda la partida.
signal finished(won: bool)

var _completed: bool = false


func _ready() -> void:
	$Overlay/Center/Panel/Margin/Content/Buttons/WinButton.pressed.connect(_finish.bind(true))
	$Overlay/Center/Panel/Margin/Content/Buttons/LoseButton.pressed.connect(_finish.bind(false))
	$Overlay/Center/Panel/Margin/Content/Buttons/WinButton.grab_focus()


func _finish(won: bool) -> void:
	if _completed:
		return
	_completed = true
	finished.emit(won)
