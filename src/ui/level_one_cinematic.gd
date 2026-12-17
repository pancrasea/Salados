class_name LevelOneCinematic extends CanvasLayer

## Se emite al terminar la última diapositiva o al saltar toda la secuencia.
signal finished

const DIALOGUE_SCENE := preload("res://src/ui/DialogueBox.tscn")
const BUTTON_STYLE := preload("res://src/ui/menu_button_style.gd")
const SLIDES_DIR := "res://assets/Limpieza/Cinematica_Nivel_1/"
## Cada entrada contiene la ilustración, la primera clave del CSV y sus hablantes.
## N = narrador, L = Lucho, M = Milo, T = pensamiento, P = Pelado, - = plano sin texto.
const SHOTS := [
	["00.png", 1, "NLMLLMM"],
	["01.png", 8, "-"],
	["02.png", 9, "N"],
	["03.png", 10, "N"],
	["00.png", 11, "MMLLMMLMLMM"],
	["00.png", 67, "N"],
	["04.jpg", 22, "N"],
	["05.png", 23, "T"],
	["04.jpg", 24, "T"],
	["06.png", 25, "T"],
	["07.png", 26, "N"],
	["08.png", 27, "T"],
	["09.jpg", 28, "L"],
	["00.png", 29, "MNPMPLPNPPPMLMML"],
	["10.jpg", 45, "M"],
	["00.png", 46, "MPPPMPPLPMP"],
	["Fondo calle reciclaje/izqui f.jpg", 57, "NLN"],
	["11.jpg", 60, "P"],
	["Fondo calle reciclaje/izqui f.jpg", 61, "LPPNML"],
]
const FADE_SECONDS := 0.25
## El epílogo usa sus propias claves del CSV y empieza después de una victoria.
const EPILOGUE_SHOTS := [
	["Fondo calle reciclaje/izqui f.jpg", 1, "LMN"],
	["12.jpg", 4, "LMN"],
	["13.jpg", 7, "LN"],
	["Fondo calle reciclaje/izqui f.jpg", 9, "PMPLP", true],
	["14.jpg", 14, "PLM"],
	["15.jpg", 17, "N"],
	["16.jpg", 18, "P"],
	["17a.jpg", 19, "PN"],
	["17b.jpg", 21, "NDLMN"],
]

## Configurar antes de añadir la escena al árbol para reproducir el epílogo.
var epilogue := false

@onready var _page: TextureRect = $Screen/Slide
@onready var _fade: ColorRect = $Screen/Fade
@onready var _skip: Button = $SkipLayer/Screen/Skip
@onready var _car_horn: AudioStreamPlayer = $CarHorn

var _dialogue: DialogueBox
var _slide_index := 0
var _line_index := 0
var _transition: Tween
var _closing := false
var _shots: Array


func _ready() -> void:
	_shots = EPILOGUE_SHOTS if epilogue else SHOTS
	BUTTON_STYLE.apply(_skip)
	_skip.pressed.connect(_skip_all)
	_show_slide()


## Carga solo la diapositiva visible para evitar retener todas las texturas.
func _show_slide() -> void:
	var shot: Array = _shots[_slide_index]
	_page.texture = load(SLIDES_DIR + str(shot[0])) as Texture2D
	_page.modulate = Color(0.52, 0.52, 0.57) if shot.size() > 3 and shot[3] else Color.WHITE
	_transition = create_tween()
	_transition.tween_property(_fade, "color:a", 0.0, FADE_SECONDS)
	_transition.tween_callback(_show_dialogue)


func _show_dialogue() -> void:
	_dialogue = DIALOGUE_SCENE.instantiate() as DialogueBox
	_dialogue.layer = layer + 1
	add_child(_dialogue)
	var shot: Array = _shots[_slide_index]
	var speakers: String = shot[2]
	var speaker := speakers[_line_index]
	var line_number := int(shot[1]) + _line_index
	var key_format := "L1_EPILOGUE_%02d" if epilogue else "L1_STORY_%02d"
	var line := "" if speaker == "-" else tr(key_format % line_number)
	if epilogue and line_number == 8:
		_car_horn.volume_db = linear_to_db(AudioManager.sfx_volume_scale)
		_car_horn.play()
	match speaker:
		"M": _dialogue.show_line(DialogueBox.Speaker.MILO, line)
		"L": _dialogue.show_line(DialogueBox.Speaker.LUCHO, line)
		"P": _dialogue.show_plain_line(tr("L1_GUY"), line)
		"D": _dialogue.show_plain_line(tr("L1_DEVIL"), line)
		"T": _dialogue.show_plain_line(tr("L1_THOUGHT"), line)
		_: _dialogue.show_plain_line("", line)
	_dialogue.dismissed.connect(_advance, CONNECT_ONE_SHOT)


func _advance() -> void:
	_dialogue.queue_free()
	_dialogue = null
	_line_index += 1
	var speakers: String = _shots[_slide_index][2]
	if _line_index < speakers.length():
		_show_dialogue()
		return
	_line_index = 0
	_slide_index += 1
	if _slide_index == _shots.size():
		_close()
		return
	if not epilogue and _shots[_slide_index][0] == _shots[_slide_index - 1][0]:
		_show_dialogue()
		return
	_transition = create_tween()
	_transition.tween_property(_fade, "color:a", 1.0, FADE_SECONDS)
	_transition.tween_callback(_show_slide)


func _skip_all() -> void:
	_close()


func _close() -> void:
	if _closing:
		return
	_closing = true
	_skip.disabled = true
	if is_instance_valid(_dialogue):
		_dialogue.hide()
		_dialogue.queue_free()
	if _transition != null and _transition.is_valid():
		_transition.kill()
	_transition = create_tween()
	_transition.tween_property(_fade, "color:a", 1.0, FADE_SECONDS)
	_transition.tween_callback(finished.emit)
