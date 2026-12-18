class_name LevelOneCinematic extends CanvasLayer

## Se emite al terminar la última diapositiva o al saltar toda la secuencia.
signal finished

const DIALOGUE_SCENE := preload("res://src/ui/DialogueBox.tscn")
const BUTTON_STYLE := preload("res://src/ui/menu_button_style.gd")
const SLIDES_DIR := "res://assets/Limpieza/Cinematica_Nivel_1/"
const LEVEL_FIVE_SLIDES_DIR := "res://assets/sprites/nivel_5_cinematicas/"
const LEVEL_FIVE_BACKGROUND := "res://assets/sprites/ui/fondos/level5.png"
## Cada entrada contiene la ilustración, la primera clave del CSV y sus hablantes.
## N = narrador, L = Lucho, M = Milo, T = pensamiento, P = Pelado, - = plano sin texto.
const SHOTS := [
	["00.png", 1, "NLML"],
	["01.png", 8, "-"],
	["02.png", 9, "N"],
	["03.png", 10, "N"],
	["00.png", 11, "MMLLMMLMLMM"],
	["00.png", 67, "N"],
	["04.jpg", 22, "-"],
	["05.png", 23, "T"],
	["04.jpg", 24, "-"],
	["06.png", 25, "T"],
	["07.png", 26, "-"],
	["08.png", 27, "T"],
	["09.jpg", 28, "L"],
	["00.png", 29, "MNPMPLPNPPPMLMML"],
	["10.jpg", 45, "M"],
	["00.png", 46, "MPPPMPPLPMP"],
	["Fondo calle reciclaje/izqui f.jpg", 57, "N"],
	["Fondo calle reciclaje/frontal f.jpg", 58, "LN"],
	["11.jpg", 60, "P"],
	["Fondo calle reciclaje/dere f.jpg", 61, "LPP"],
	["Fondo calle reciclaje/dere f.jpg", 65, "ML"],
]
const FADE_SECONDS := 0.25
## El epílogo usa sus propias claves del CSV y empieza después de una victoria.
const EPILOGUE_SHOTS := [
	["Fondo calle reciclaje/izqui f.jpg", 1, "LMN"],
	["12.jpg", 4, "LMN"],
	["13.jpg", 7, "LN"],
	["Fondo calle reciclaje/izqui f.jpg", 9, "PMPLPP", true],
	["14.jpg", 15, "LM"],
	["15.jpg", 17, "N"],
	["16.jpg", 18, "P"],
	["17a.jpg", 19, "P"],
	["17b.jpg", 21, "NDLMN"],
]

## Partes del guion del nivel 5. Los planos con ruta absoluta usan el fondo del colegio.
const LEVEL_FIVE_INTRO_SHOTS := [
	[LEVEL_FIVE_BACKGROUND, 1, "MMLM"],
]
const LEVEL_FIVE_INTERLUDE_SHOTS := [
	["01.jpg", 1, "NGMGLNGNM"],
	["02.jpg", 10, "PCCPCCC"],
	[LEVEL_FIVE_BACKGROUND, 17, "MLM"],
	["03.jpg", 20, "K"],
	["04.jpg", 21, "NOLL"],
	["05.jpg", 25, "N"],
	[LEVEL_FIVE_BACKGROUND, 26, "LM"],
	["02.jpg", 28, "PKN"],
	["06.jpg", 31, "PKLMLNLML"],
	[LEVEL_FIVE_BACKGROUND, 40, "ML"],
]
## Desenlaces de la secuencia interactiva futura, separados para que el jefe elija la rama.
const LEVEL_FIVE_BOSS_HIT_SHOTS := [
	[LEVEL_FIVE_BACKGROUND, 0, "NMPNMLMNLN"],
]
const LEVEL_FIVE_BOSS_MISS_SHOTS := [
	[LEVEL_FIVE_BACKGROUND, 1, "MPKML"],
]
const LEVEL_FIVE_EPILOGUE_SHOTS := [
	["07.jpg", 1, "NPKTPM"],
	["8a.jpg", 7, "P"],
	["8b.jpg", 9, "LKSRSLMC"],
	["09.jpg", 17, "N"],
]

## Configurar antes de añadir la escena al árbol para reproducir el epílogo.
var epilogue := false
## Permite reutilizar las transiciones y los diálogos en otro nivel.
var level_id := "level_1"
## Parte A, B, BOSS_HIT, BOSS_MISS o C del nivel 5.
var level_five_part := ""
## Permite al flujo final saltar también las siguientes partes de la historia.
var skipped := false

@onready var _page: TextureRect = $Screen/Slide
@onready var _fade: ColorRect = $Screen/Fade
@onready var _skip: Button = $SkipLayer/Screen/Skip
@onready var _toggle_dialogue: Button = $SkipLayer/Screen/ToggleDialogue
@onready var _previous_dialogue: Button = $SkipLayer/Screen/PreviousDialogue
@onready var _car_horn: AudioStreamPlayer = $CarHorn

var _dialogue: DialogueBox
var _slide_index := 0
var _line_index := 0
var _transition: Tween
var _closing := false
var _shots: Array
var _dialogue_visible := true


func _ready() -> void:
	_shots = EPILOGUE_SHOTS if epilogue else SHOTS
	if level_id == "level_5":
		if level_five_part.is_empty():
			level_five_part = "C" if epilogue else "A"
		match level_five_part:
			"A": _shots = LEVEL_FIVE_INTRO_SHOTS
			"B": _shots = LEVEL_FIVE_INTERLUDE_SHOTS
			"BOSS_HIT": _shots = LEVEL_FIVE_BOSS_HIT_SHOTS
			"BOSS_MISS": _shots = LEVEL_FIVE_BOSS_MISS_SHOTS
			"C": _shots = LEVEL_FIVE_EPILOGUE_SHOTS
	BUTTON_STYLE.apply(_skip)
	BUTTON_STYLE.apply(_toggle_dialogue)
	BUTTON_STYLE.apply(_previous_dialogue)
	_skip.pressed.connect(_skip_all)
	_toggle_dialogue.pressed.connect(_toggle_dialogue_panel)
	_previous_dialogue.pressed.connect(_rewind_dialogue)
	_show_slide()


## Carga solo la diapositiva visible para evitar retener todas las texturas.
func _show_slide() -> void:
	var shot: Array = _shots[_slide_index]
	var slides_dir := LEVEL_FIVE_SLIDES_DIR if level_id == "level_5" else SLIDES_DIR
	var file := str(shot[0])
	_page.texture = load(file if file.begins_with("res://") else slides_dir + file) as Texture2D
	# La primera aparición del Pelado sobre el gusanito inicia su tema musical.
	if level_id == "level_5" and level_five_part == "B" and int(shot[1]) == 10:
		var level := GameManager.selected_level
		if level != null and level.boss_music != null:
			AudioManager.play_boss_music(level.boss_music, level.boss_music_volume_db)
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
	if level_id == "level_5":
		key_format = "L5_" + level_five_part + "_%02d"
	var line := "" if speaker == "-" else tr(key_format % line_number)
	if level_id == "level_1" and epilogue and line_number == 8:
		_car_horn.volume_db = linear_to_db(AudioManager.sfx_volume_scale)
		_car_horn.play()
	match speaker:
		"M": _dialogue.show_line(DialogueBox.Speaker.MILO, line)
		"L": _dialogue.show_line(DialogueBox.Speaker.LUCHO, line)
		"P": _dialogue.show_plain_line(tr("L1_GUY"), line)
		"D": _dialogue.show_plain_line(tr("L1_DEVIL"), line)
		"T": _dialogue.show_plain_line(tr("L1_THOUGHT"), line)
		"G": _dialogue.show_plain_line(tr("L5_SPEAKER_GIRL"), line)
		"C": _dialogue.show_plain_line(tr("L5_SPEAKER_GIRLS"), line)
		"K": _dialogue.show_plain_line("Chokki", line)
		"O": _dialogue.show_plain_line(tr("L5_SPEAKER_OPERATOR"), line)
		"S": _dialogue.show_plain_line(tr("L5_SPEAKER_AGENT"), line)
		"R": _dialogue.show_plain_line(tr("L5_SPEAKER_BOTH"), line)
		_: _dialogue.show_plain_line("", line)
	_dialogue.dismissed.connect(_advance, CONNECT_ONE_SHOT)
	_dialogue.set_panel_visible(_dialogue_visible)
	_previous_dialogue.disabled = _slide_index == 0 and _line_index == 0


func _toggle_dialogue_panel() -> void:
	_dialogue_visible = not _dialogue_visible
	_toggle_dialogue.text = "CINEMATIC_HIDE_DIALOGUE" if _dialogue_visible else "CINEMATIC_SHOW_DIALOGUE"
	if is_instance_valid(_dialogue):
		_dialogue.set_panel_visible(_dialogue_visible)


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
	_change_shot(_slide_index - 1)


## Retrocede una línea y recupera su ilustración; permite atravesar los planos sin texto.
func _rewind_dialogue() -> void:
	if _closing or _previous_dialogue.disabled or not is_instance_valid(_dialogue):
		return
	var previous_slide := _slide_index
	_dialogue.hide()
	_dialogue.queue_free()
	_dialogue = null
	if _line_index > 0:
		_line_index -= 1
		_show_dialogue()
		return
	_slide_index -= 1
	while _slide_index > 0 and _shots[_slide_index][2] == "-":
		_slide_index -= 1
	_line_index = String(_shots[_slide_index][2]).length() - 1
	_change_shot(previous_slide)


## Comparte la transición hacia cualquier ilustración, en ambos sentidos.
func _change_shot(previous_slide: int) -> void:
	if not epilogue and _shots[_slide_index][0] == _shots[previous_slide][0]:
		_show_dialogue()
		return
	_previous_dialogue.disabled = true
	_transition = create_tween()
	_transition.tween_property(_fade, "color:a", 1.0, FADE_SECONDS)
	_transition.tween_callback(_show_slide)


func _skip_all() -> void:
	skipped = true
	_close()


func _close() -> void:
	if _closing:
		return
	_closing = true
	_skip.disabled = true
	_toggle_dialogue.disabled = true
	_previous_dialogue.disabled = true
	if is_instance_valid(_dialogue):
		_dialogue.hide()
		_dialogue.queue_free()
	if _transition != null and _transition.is_valid():
		_transition.kill()
	_transition = create_tween()
	_transition.tween_property(_fade, "color:a", 1.0, FADE_SECONDS)
	_transition.tween_callback(finished.emit)
