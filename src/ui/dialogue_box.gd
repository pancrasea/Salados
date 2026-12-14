class_name DialogueBox extends CanvasLayer

## Se emite una sola vez al cerrar la línea. El llamador decide qué abrir después.
signal dismissed()

const CHARACTERS_PER_SECOND: float = 42.0

@onready var _portrait: TextureRect = $Screen/Panel/Row/PortraitFrame/Portrait
@onready var _speaker: Label = $Screen/Panel/Row/Text/Speaker
@onready var _body: Label = $Screen/Panel/Row/Text/Body

var _dismissed: bool = false
var _mouse_pressed: bool = false
var _touch_index: int = -1
var _reveal_tween: Tween


## Carga el retrato y los textos ya traducidos después de añadir la escena al árbol.
func show_line(portrait: Texture2D, speaker: String, body: String) -> void:
	_portrait.texture = portrait
	_speaker.text = speaker
	_body.text = body
	# Calcula los saltos de línea con la frase completa antes de mostrar las letras.
	_body.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
	_body.visible_ratio = 0.0 if not body.is_empty() else 1.0
	if not body.is_empty():
		_reveal_tween = create_tween()
		_reveal_tween.tween_property(_body, "visible_ratio", 1.0, body.length() / CHARACTERS_PER_SECOND)


func _on_screen_gui_input(event: InputEvent) -> void:
	if _dismissed:
		return
	var click := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_mouse_pressed = true
			return
		if not _mouse_pressed:
			return
	elif touch != null:
		if touch.pressed:
			_touch_index = touch.index
			return
		if touch.canceled or touch.index != _touch_index:
			return
	else:
		return
	# Exige un toque completo en esta caja para que su liberación no salte la siguiente.
	get_viewport().set_input_as_handled()
	_mouse_pressed = false
	_touch_index = -1
	if _reveal_tween != null and _reveal_tween.is_running():
		_reveal_tween.kill()
		_body.visible_ratio = 1.0
		return
	_dismissed = true
	dismissed.emit()
