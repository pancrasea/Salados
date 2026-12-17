extends CanvasLayer
class_name MinigameDemo

## Base compartida por las escenas de minijuego. `finished` informa el
## resultado; Main cierra la escena y reanuda la partida.
signal finished(won: bool)

## Tiempo real disponible para completar cada escena; corre con el juego pausado.
@export_range(1.0, 60.0, 1.0) var time_limit_seconds: float = 5.0
## Main asigna la configuración antes de que la escena entre al árbol.
var level_config: LevelConfig

var _completed: bool = false
@onready var _timer: Timer = $TimeLimit
@onready var _pie_timer: MinigamePieTimer = _find_pie_timer()
@onready var _time_label: Label = get_node_or_null("Overlay/Center/Panel/Margin/Content/TimeRow/TimeLabel") as Label


func _ready() -> void:
	# Solo la escena demo tiene botones para simular el resultado.
	var demo_buttons := get_node_or_null("Overlay/Center/Panel/Margin/Content/Buttons")
	if demo_buttons != null:
		demo_buttons.get_node("WinButton").pressed.connect(_finish.bind(true))
		demo_buttons.get_node("LoseButton").pressed.connect(_finish.bind(false))
		demo_buttons.get_node("WinButton").grab_focus()
	_timer.timeout.connect(_finish.bind(false))
	_timer.start(time_limit_seconds)
	_update_time_label()


func _process(_delta: float) -> void:
	_update_time_label()


## Coloca las piezas en coordenadas del arte aunque la ventana tenga otro formato.
func _fit_playfield(playfield: Node2D, background: TextureRect) -> void:
	var art_size := background.texture.get_size()
	var fit := minf(background.size.x / art_size.x, background.size.y / art_size.y)
	playfield.global_position = background.global_position + (background.size - art_size * fit) * 0.5
	playfield.scale = Vector2.ONE * fit


## Admite que el reloj editable esté en la raíz o dentro del overlay.
func _find_pie_timer() -> MinigamePieTimer:
	var timer := get_node_or_null("PieTimer") as MinigamePieTimer
	if timer == null:
		timer = get_node_or_null("Overlay/PieTimer") as MinigamePieTimer
	return timer


func _update_time_label() -> void:
	if _pie_timer != null:
		_pie_timer.set_progress(_timer.time_left, time_limit_seconds)
	elif _time_label != null:
		# Respaldo para la escena demo que aún usa texto.
		_time_label.text = tr("MINIGAME_TIME").format({"seconds": maxi(int(ceil(_timer.time_left)), 0)})


func _finish(won: bool) -> void:
	if _completed:
		return
	_completed = true
	_timer.stop()
	finished.emit(won)
