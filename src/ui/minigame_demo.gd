extends CanvasLayer
class_name MinigameDemo

## Base compartida por las tres escenas de minijuego. `finished` informa el
## resultado; Main cierra la escena y reanuda la partida.
signal finished(won: bool)

## Tiempo real disponible para completar cada escena; corre con el juego pausado.
@export_range(1.0, 60.0, 1.0) var time_limit_seconds: float = 5.0

var _completed: bool = false
@onready var _timer: Timer = $TimeLimit
@onready var _time_label: Label = $Overlay/Center/Panel/Margin/Content/TimeRow/TimeLabel


func _ready() -> void:
	$Overlay/Center/Panel/Margin/Content/Buttons/WinButton.pressed.connect(_finish.bind(true))
	$Overlay/Center/Panel/Margin/Content/Buttons/LoseButton.pressed.connect(_finish.bind(false))
	_timer.timeout.connect(_finish.bind(false))
	_timer.start(time_limit_seconds)
	_update_time_label()
	$Overlay/Center/Panel/Margin/Content/Buttons/WinButton.grab_focus()


func _process(_delta: float) -> void:
	_update_time_label()


func _update_time_label() -> void:
	_time_label.text = tr("MINIGAME_TIME").format({"seconds": maxi(int(ceil(_timer.time_left)), 0)})


func _finish(won: bool) -> void:
	if _completed:
		return
	_completed = true
	_timer.stop()
	finished.emit(won)
