extends Control

## Se emite al terminar o continuar desde los créditos de la victoria final.
signal finished

var after_victory := false
var _closing := false

## El encuadre de cámara virtual se conserva a cualquier resolución.
const CAMERA_SIZE := Vector2(1920.0, 1080.0)
const VIDEO_NATIVE_SIZE := Vector2(1842.0, 3000.0)
## Tiempo de recorrido del alto del video; el texto que lo exceda conserva esa velocidad.
const SCROLL_DURATION := 120.0
## Mantener pulsado reduce el recorrido a unos 16 segundos.
const FAST_SCROLL_MULTIPLIER := 9.0
const HINT_DURATION := 5.0
## Ganancia igualada a la música de nivel antes del volumen elegido por el jugador.
const MUSIC_BASE_DB := -7.665
const BUTTON_STYLE := preload("res://src/ui/menu_button_style.gd")

@onready var _camera_frame: Control = $CameraFrame
@onready var _scroll_content: Control = $CameraFrame/ScrollContent
@onready var _video: VideoStreamPlayer = $CameraFrame/ScrollContent/CreditsVideo
@onready var _credits_text: Control = $CameraFrame/ScrollContent/CreditsText
@onready var _back: Button = $CameraFrame/Back
@onready var _speed_hint: Label = $CameraFrame/SpeedHint
@onready var _credits_music: AudioStreamPlayer = $CreditsMusic
var _scroll: Tween
var _hint_elapsed := 0.0
var _resume_previous_music := false
var _held_touch := -1


func _ready() -> void:
	_resume_previous_music = AudioManager.pause_music()
	var track := _credits_music.stream as AudioStreamMP3
	if track != null:
		track.loop = true
	_credits_music.volume_db = MUSIC_BASE_DB + linear_to_db(AudioManager.music_volume_scale) if AudioManager.music_volume_scale > 0.0 else -80.0
	_credits_music.play()
	BUTTON_STYLE.apply(_back)
	if after_victory:
		_back.text = "MENU_CONTINUE"
	_back.pressed.connect(_go_back)
	resized.connect(_fit_camera)
	_fit_camera()
	# Mantiene la proporción del video; el texto sigue más abajo, sobre PaperExtension.
	_video.size = Vector2(CAMERA_SIZE.x, VIDEO_NATIVE_SIZE.y * CAMERA_SIZE.x / VIDEO_NATIVE_SIZE.x)
	_video.position = Vector2.ZERO
	var content_height := maxf(_video.size.y, _credits_text.size.y)
	_scroll_content.size = Vector2(CAMERA_SIZE.x, content_height)
	_scroll_content.position = Vector2.ZERO
	_video.play()
	var travel := content_height - CAMERA_SIZE.y
	var duration := SCROLL_DURATION * travel / (_video.size.y - CAMERA_SIZE.y)
	_scroll = create_tween().set_trans(Tween.TRANS_LINEAR)
	_scroll.tween_property(_scroll_content, "position:y", -travel, duration)
	if after_victory:
		_scroll.finished.connect(_go_back)


## Mantener pulsado acelera solo el desplazamiento, sin saltar los créditos.
func _process(delta: float) -> void:
	_hint_elapsed += delta
	_speed_hint.visible = _hint_elapsed < HINT_DURATION
	_speed_hint.modulate.a = 0.35 + 0.65 * absf(sin(_hint_elapsed * TAU))
	if _scroll != null and _scroll.is_running():
		var fast := _held_touch >= 0 or Input.is_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		_scroll.set_speed_scale(FAST_SCROLL_MULTIPLIER if fast else 1.0)


## Permite mantener el gesto incluso cuando el dispositivo no emula el ratón.
func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null:
		return
	if touch.pressed and _held_touch < 0:
		_held_touch = touch.index
	elif not touch.pressed and touch.index == _held_touch:
		_held_touch = -1


func _fit_camera() -> void:
	var fit := minf(size.x / CAMERA_SIZE.x, size.y / CAMERA_SIZE.y)
	_camera_frame.scale = Vector2.ONE * fit
	_camera_frame.position = (size - CAMERA_SIZE * fit) * 0.5


func _go_back() -> void:
	if _closing:
		return
	_closing = true
	_credits_music.stop()
	if after_victory:
		finished.emit()
	else:
		GameManager.go_to_menu()


## El menú o el resumen recuperan el control del audio al salir de la vista.
func _exit_tree() -> void:
	if _resume_previous_music:
		AudioManager.resume_music()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()
