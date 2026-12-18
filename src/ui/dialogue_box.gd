class_name DialogueBox extends CanvasLayer

## Se emite una sola vez al cerrar la línea. El llamador decide qué abrir después.
signal dismissed()

const CHARACTERS_PER_SECOND: float = 42.0
enum Speaker { LUCHO, MILO }

## Cada textura contiene el marco y el personaje del hablante.
@export var lucho_panel: Texture2D
@export var milo_panel: Texture2D

@onready var _panel: TextureRect = $Screen/Panel
@onready var _plain_background: ColorRect = $Screen/Panel/PlainBackground
@onready var _speaker: Label = $Screen/Panel/Text/Speaker
@onready var _body: Label = $Screen/Panel/Text/Body

var _dismissed: bool = false
var _mouse_pressed: bool = false
var _touch_index: int = -1
var _reveal_tween: Tween


## Muestra el cuadro y el nombre del hablante, y anima la línea ya traducida.
func show_line(speaker: Speaker, body: String) -> void:
	var is_lucho := speaker == Speaker.LUCHO
	_panel.texture = lucho_panel if is_lucho else milo_panel
	_speaker.text = "Lucho" if is_lucho else "Milo"
	_reveal_text(body)


## Presentación sin retrato para narración y personajes sin cuadro propio.
func show_plain_line(speaker_name: String, body: String) -> void:
	_panel.texture = null
	_plain_background.visible = not body.is_empty()
	var content := _speaker.get_parent() as Control
	content.anchor_left = 0.12
	content.anchor_top = 0.50
	content.anchor_right = 0.88
	content.anchor_bottom = 0.94
	_speaker.text = speaker_name
	_speaker.visible = not speaker_name.is_empty()
	_speaker.add_theme_color_override("font_color", Color.WHITE)
	_body.add_theme_color_override("font_color", Color.WHITE)
	_reveal_text(body)


func _reveal_text(body: String) -> void:
	_body.text = body
	# Calcula los saltos de línea con la frase completa antes de mostrar las letras.
	_body.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
	_body.visible_ratio = 0.0 if not body.is_empty() else 1.0
	if not body.is_empty():
		_reveal_tween = create_tween()
		_reveal_tween.tween_property(_body, "visible_ratio", 1.0, body.length() / CHARACTERS_PER_SECOND)


## Permite observar la ilustración sin avanzar el diálogo por accidente.
func set_panel_visible(shown: bool) -> void:
	_panel.visible = shown
	_mouse_pressed = false
	_touch_index = -1


func _on_screen_gui_input(event: InputEvent) -> void:
	if _dismissed or not _panel.visible:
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
