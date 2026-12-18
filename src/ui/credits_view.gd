extends Control

## Se emite al terminar o continuar desde los créditos de la victoria final.
signal finished

var after_victory := false
var _closing := false

## El encuadre de cámara virtual se conserva a cualquier resolución.
const CAMERA_SIZE := Vector2(1920.0, 1080.0)
const VIDEO_NATIVE_SIZE := Vector2(1842.0, 3000.0)
const SCROLL_DURATION := 120.0
const BUTTON_STYLE := preload("res://src/ui/menu_button_style.gd")

@onready var _camera_frame: Control = $CameraFrame
@onready var _scroll_content: Control = $CameraFrame/ScrollContent
@onready var _video: VideoStreamPlayer = $CameraFrame/ScrollContent/CreditsVideo
@onready var _back: Button = $CameraFrame/Back


func _ready() -> void:
	BUTTON_STYLE.apply(_back)
	if after_victory:
		_back.text = "MENU_CONTINUE"
	_back.pressed.connect(_go_back)
	resized.connect(_fit_camera)
	_fit_camera()
	# Mantiene la proporción del video y desplaza toda su altura visible en 120 s.
	_video.size = Vector2(CAMERA_SIZE.x, VIDEO_NATIVE_SIZE.y * CAMERA_SIZE.x / VIDEO_NATIVE_SIZE.x)
	_video.position = Vector2.ZERO
	_scroll_content.size = _video.size
	_scroll_content.position = Vector2.ZERO
	_video.play()
	var travel := maxf(_video.size.y - CAMERA_SIZE.y, 0.0)
	var scroll := create_tween().set_trans(Tween.TRANS_LINEAR)
	scroll.tween_property(_scroll_content, "position:y", -travel, SCROLL_DURATION)
	if after_victory:
		scroll.finished.connect(_go_back)


func _fit_camera() -> void:
	var fit := minf(size.x / CAMERA_SIZE.x, size.y / CAMERA_SIZE.y)
	_camera_frame.scale = Vector2.ONE * fit
	_camera_frame.position = (size - CAMERA_SIZE * fit) * 0.5


func _go_back() -> void:
	if _closing:
		return
	_closing = true
	if after_victory:
		finished.emit()
	else:
		GameManager.go_to_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()
