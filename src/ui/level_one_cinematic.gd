class_name LevelOneCinematic extends CanvasLayer

## Se emite al terminar la última diapositiva o al saltar toda la secuencia.
signal finished

const DIALOGUE_SCENE := preload("res://src/ui/DialogueBox.tscn")
const BUTTON_STYLE := preload("res://src/ui/menu_button_style.gd")
const SLIDES_DIR := "res://assets/Limpieza/Cinematica_Nivel_1/"
const SLIDE_FILES := [
	"00.png", "01.png", "02.png", "03.png", "04.jpg", "05.png", "06.png",
	"07.png", "08.png", "09.jpg", "10.jpg", "11.jpg", "12.jpg", "13.jpg",
	"14.jpg", "15.jpg", "16.jpg", "17a.jpg", "17b.jpg",
]
const FADE_SECONDS := 0.25

@onready var _page: TextureRect = $Screen/Slide
@onready var _fade: ColorRect = $Screen/Fade
@onready var _skip: Button = $SkipLayer/Screen/Skip

var _dialogue: DialogueBox
var _slide_index := 0
var _transition: Tween
var _closing := false


func _ready() -> void:
	BUTTON_STYLE.apply(_skip)
	_skip.pressed.connect(_skip_all)
	_show_slide()


## Carga solo la diapositiva visible para evitar retener todas las texturas.
func _show_slide() -> void:
	_page.texture = load(SLIDES_DIR + SLIDE_FILES[_slide_index]) as Texture2D
	_transition = create_tween()
	_transition.tween_property(_fade, "color:a", 0.0, FADE_SECONDS)
	_transition.tween_callback(_show_dialogue)


func _show_dialogue() -> void:
	_dialogue = DIALOGUE_SCENE.instantiate() as DialogueBox
	_dialogue.layer = layer + 1
	add_child(_dialogue)
	var speaker := DialogueBox.Speaker.MILO if _slide_index % 2 == 0 else DialogueBox.Speaker.LUCHO
	_dialogue.show_line(speaker, "TEST")
	_dialogue.dismissed.connect(_advance, CONNECT_ONE_SHOT)


func _advance() -> void:
	_dialogue.queue_free()
	_dialogue = null
	_slide_index += 1
	if _slide_index == SLIDE_FILES.size():
		_close()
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
