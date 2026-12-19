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
const SPEAKER_SCALE := 1.05
## Tamaño de reposo de Milo; el resalte al hablar se multiplica sobre él.
const MILO_BASE_SCALE := 0.9
const SPEAKER_FOCUS_SECONDS := 0.2
## Relevo del lado derecho: sale un personaje y luego entra el otro.
const SWAP_OUT_SECONDS := 0.15
const SWAP_IN_SECONDS := 0.2
const INACTIVE_SPEAKER_TINT := Color(0.8, 0.8, 0.8, 1.0)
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
	["01.jpg", 1, "GGMGL"],
	["01.jpg", 7, "G"],
	["01.jpg", 9, "M"],
	["02.jpg", 10, "PCCPCCC"],
	[LEVEL_FIVE_BACKGROUND, 17, "MLM"],
	["03.jpg", 20, "K"],
	["04.jpg", 22, "OLL"],
	["05.jpg", 26, "LM"],
	["02.jpg", 28, "PK"],
	["06.jpg", 31, "PK"],
	[LEVEL_FIVE_BACKGROUND, 33, "LML"],
	[LEVEL_FIVE_BACKGROUND, 37, "LMLM"],
]
const LEVEL_FIVE_EPILOGUE_SHOTS := [
	["07.jpg", 2, "PKTPM"],
	["8a.jpg", 7, "P"],
	["8b.jpg", 9, "LKSRSLMC"],
	["09.jpg", 17, "N"],
]

## Expresión de Lucho por clave del CSV, también cuando reacciona a otro hablante.
## Las líneas ausentes usan el retrato neutral de la escena.
const LUCHO_EXPRESSIONS := {
	"L1_STORY_13": "asustado",
	"L1_STORY_14": "asustado",
	"L1_STORY_15": "asustado",
	"L1_STORY_17": "emocionado",
	"L1_STORY_29": "decidido",
	"L1_STORY_36": "asustado",
	"L1_STORY_41": "asustado",
	"L1_STORY_42": "asustado",
	"L1_STORY_43": "asustado",
	"L1_STORY_44": "asustado",
	"L1_STORY_49": "asustado",
	"L1_STORY_50": "asustado",
	"L1_STORY_59": "asustado",
	"L1_STORY_65": "decidido",
	"L1_STORY_66": "decidido",
	"L1_EPILOGUE_01": "emocionado",
	"L1_EPILOGUE_02": "emocionado",
	"L1_EPILOGUE_10": "emocionado",
	"L1_EPILOGUE_12": "decidido",
	"L1_EPILOGUE_13": "decidido",
	"L5_A_04": "emocionado",
	"L5_B_17": "asustado",
	"L5_B_18": "aterrado",
	"L5_B_19": "asustado",
	"L5_B_33": "asustado",
	"L5_B_34": "asustado",
	"L5_B_37": "asustado",
	"L5_B_38": "asustado",
	"L5_B_39": "emocionado",
	"L5_B_40": "decidido",
}

## Expresión del Pelado en sus propias líneas; las ausentes usan el retrato confiado.
## Mientras otro habla conserva la de su última línea.
const PELADO_EXPRESSIONS := {
	"L1_STORY_35": "vanidoso",
	"L1_STORY_37": "travieso",
	"L1_STORY_38": "selfie",
	"L1_STORY_39": "travieso",
	"L1_STORY_47": "vanidoso",
	"L1_STORY_48": "travieso",
	"L1_STORY_49": "travieso",
	"L1_STORY_52": "travieso",
	"L1_STORY_54": "vanidoso",
	"L1_STORY_62": "travieso",
	"L1_STORY_63": "selfie",
	"L1_EPILOGUE_09": "selfie",
	"L1_EPILOGUE_11": "travieso",
	"L1_EPILOGUE_13": "vanidoso",
	"L1_EPILOGUE_14": "travieso",
}

## Expresión de Milo por clave del CSV, también cuando reacciona a otro hablante.
## Las líneas ausentes conservan la última expresión del plano.
const MILO_EXPRESSIONS := {
	"L1_STORY_01": "feliz",
	"L1_STORY_03": "conversador",
	"L1_STORY_11": "emocionado",
	"L1_STORY_12": "conversador",
	"L1_STORY_13": "confundido",
	"L1_STORY_15": "emocionado",
	"L1_STORY_16": "sassy",
	"L1_STORY_17": "feliz",
	"L1_STORY_18": "emocionado",
	"L1_STORY_19": "irritado",
	"L1_STORY_20": "emocionado",
	"L1_STORY_21": "conversador",
	"L1_STORY_67": "conversador",
	"L1_STORY_29": "feliz",
	"L1_STORY_30": "curioso",
	"L1_STORY_32": "molesto",
	"L1_STORY_40": "sassy",
	"L1_STORY_41": "confundido",
	"L1_STORY_42": "relajado",
	"L1_STORY_43": "conversador",
	"L1_STORY_44": "irritado",
	"L1_STORY_46": "feliz",
	"L1_STORY_50": "relajado",
	"L1_STORY_55": "conversador",
	"L1_STORY_57": "curioso",
	"L1_STORY_58": "curioso",
	"L1_STORY_59": "aterrado",
	"L1_STORY_61": "feliz",
	"L1_STORY_65": "emocionado",
	"L1_EPILOGUE_01": "feliz",
	"L1_EPILOGUE_02": "sassy",
	"L1_EPILOGUE_03": "relajado",
	"L1_EPILOGUE_10": "feliz",
	"L5_A_01": "conversador",
	"L5_A_02": "curioso",
	"L5_A_03": "relajado",
	"L5_A_04": "emocionado",
	"L5_B_17": "molesto",
	"L5_B_19": "confundido",
	"L5_B_33": "irritado",
	"L5_B_34": "molesto",
	"L5_B_35": "irritado",
	"L5_B_37": "sassy",
	"L5_B_38": "molesto",
	"L5_B_39": "emocionado",
	"L5_B_40": "emocionado",
}

const MILO_SPRITES_DIR := "res://assets/sprites/MILO_SPRITES/"
## Recorte común: mantiene el tamaño de Milo y el apoyo de los pies entre expresiones.
const MILO_REGION_SIZE := Vector2(700, 880)
## Esquina superior izquierda del recorte de cada expresión en su imagen de 1080x1080.
const MILO_REGIONS := {
	"aterrado": Vector2(157, 161),
	"confundido": Vector2(161, 158),
	"conversador": Vector2(117, 168),
	"curioso": Vector2(155, 149),
	"emocionado": Vector2(148, 167),
	"feliz": Vector2(148, 167),
	"irritado": Vector2(144, 161),
	"molesto": Vector2(170, 156),
	"relajado": Vector2(85, 170),
	"sassy": Vector2(126, 157),
}

## Retratos con el mismo recorte para que Lucho no cambie de tamaño ni de apoyo.
@export var lucho_asustado: Texture2D
@export var lucho_aterrado: Texture2D
@export var lucho_decidido: Texture2D
@export var lucho_emocionado: Texture2D
## Regiones de diablo_sin_fondo.png, alineadas por los pies y del mismo tamaño.
@export var pelado_travieso: Texture2D
@export var pelado_vanidoso: Texture2D
@export var pelado_selfie: Texture2D

## Configurar antes de añadir la escena al árbol para reproducir el epílogo.
var epilogue := false
## Permite reutilizar las transiciones y los diálogos en otro nivel.
var level_id := "level_1"
## Parte A, B o C del nivel 5.
var level_five_part := ""
## Permite al flujo final saltar también las siguientes partes de la historia.
var skipped := false

@onready var _page: TextureRect = $Screen/Slide
@onready var _lucho: TextureRect = $Screen/Characters/LuchoSlot/Lucho
@onready var _lucho_neutral: Texture2D = _lucho.texture
@onready var _milo: TextureRect = $Screen/Characters/MiloSlot/Milo
@onready var _milo_neutral: Texture2D = _milo.texture
## Comparte el espacio de Milo; solo uno de los dos lo ocupa a la vez.
@onready var _pelado: TextureRect = $Screen/Characters/MiloSlot/Pelado
@onready var _right_character: TextureRect = _milo
@onready var _fade: ColorRect = $Screen/Fade
@onready var _skip: Button = $SkipLayer/Screen/Skip
@onready var _toggle_dialogue: Button = $SkipLayer/Screen/ToggleDialogue
@onready var _previous_dialogue: Button = $SkipLayer/Screen/PreviousDialogue
@onready var _car_horn: AudioStreamPlayer = $CarHorn

@onready var _pelado_neutral: Texture2D = _pelado.texture

var _dialogue: DialogueBox
var _milo_expression := ""
var _slide_index := 0
var _line_index := 0
var _transition: Tween
var _speaker_focus: Tween
var _character_swap: Tween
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
	_lucho.hide()
	_milo.hide()
	_pelado.hide()
	_right_character = _right_character_for_line()
	# Lucho debe entrar con la expresión de la línea que se mostrará.
	_update_lucho_expression()
	_update_milo_expression()
	_update_pelado_expression()
	_transition = create_tween()
	_transition.tween_property(_fade, "color:a", 0.0, FADE_SECONDS)
	# Los retratos acompañan los fondos de la tienda, la calle y el colegio.
	if (level_id == "level_1" and (file == "00.png" or file.begins_with("Fondo calle reciclaje/"))) \
	or (level_id == "level_5" and file == LEVEL_FIVE_BACKGROUND):
		_animate_characters(_transition, true)
	_transition.tween_callback(_show_dialogue)


func _base_scale(portrait: TextureRect) -> Vector2:
	return Vector2.ONE * (MILO_BASE_SCALE if portrait == _milo else 1.0)


## Escala desde los pies para que el personaje siga apoyado en el mismo sitio.
func _rest_portrait(portrait: TextureRect) -> void:
	portrait.pivot_offset = Vector2(portrait.size.x * 0.5, portrait.size.y)
	portrait.scale = _base_scale(portrait)


## Desplaza los retratos desde sus respectivos lados sin alterar sus tamaños de editor.
func _animate_characters(animation: Tween, entering: bool) -> void:
	if _speaker_focus != null and _speaker_focus.is_valid():
		_speaker_focus.kill()
	if _character_swap != null and _character_swap.is_valid():
		_character_swap.kill()
	var portraits := [_lucho, _right_character] if entering else [_lucho, _milo, _pelado]
	for portrait: TextureRect in portraits:
		if portrait.texture == null:
			continue
		var outside_x := get_viewport().get_visible_rect().size.x * (-1.0 if portrait == _lucho else 1.0)
		if entering:
			_rest_portrait(portrait)
			portrait.modulate = Color.WHITE
			portrait.position.x = outside_x
			portrait.show()
		elif not portrait.visible:
			continue
		animation.parallel().tween_property(portrait, "position:x", 0.0 if entering else outside_x, FADE_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if entering else Tween.EASE_IN)
		if not entering:
			animation.parallel().tween_property(portrait, "scale", _base_scale(portrait), FADE_SECONDS)


## Milo o el Pelado, según quién habló último en el plano; Milo si ninguno lo hizo.
## Depende solo de la línea actual para que también funcione al retroceder.
func _right_character_for_line() -> TextureRect:
	var speakers: String = _shots[_slide_index][2]
	for index in range(_line_index, -1, -1):
		match speakers[index]:
			"P": return _pelado
			"M": return _milo
	return _milo


## Releva al personaje de la derecha cuando el otro toma la palabra.
func _swap_right_character() -> void:
	var next := _right_character_for_line()
	if next == _right_character or not _right_character.visible:
		return
	if _character_swap != null and _character_swap.is_valid():
		_character_swap.kill()
	var previous := _right_character
	_right_character = next
	var outside_x := get_viewport().get_visible_rect().size.x * 0.5
	# Si un clic rápido interrumpió el relevo anterior, continúa desde donde quedó.
	if not next.visible:
		next.position.x = outside_x
		_rest_portrait(next)
		next.modulate = INACTIVE_SPEAKER_TINT
		next.show()
	_character_swap = create_tween().set_trans(Tween.TRANS_CUBIC)
	_character_swap.tween_property(previous, "position:x", outside_x, SWAP_OUT_SECONDS).set_ease(Tween.EASE_IN)
	_character_swap.tween_callback(previous.hide)
	_character_swap.tween_property(next, "position:x", 0.0, SWAP_IN_SECONDS).set_ease(Tween.EASE_OUT)


## Resalta al hablante sin desplazar sus pies ni acumular escala al repetir líneas.
func _focus_speaker(speaker: String) -> void:
	if not _lucho.visible and not _right_character.visible:
		return
	if _speaker_focus != null and _speaker_focus.is_valid():
		_speaker_focus.kill()
	_speaker_focus = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for portrait: TextureRect in [_lucho, _milo, _pelado]:
		if not portrait.visible:
			continue
		portrait.pivot_offset = Vector2(portrait.size.x * 0.5, portrait.size.y)
		var speaking := (portrait == _lucho and speaker == "L") or (portrait == _milo and speaker == "M") \
			or (portrait == _pelado and speaker == "P")
		_speaker_focus.tween_property(portrait, "scale", _base_scale(portrait) * (SPEAKER_SCALE if speaking else 1.0), SPEAKER_FOCUS_SECONDS)
		_speaker_focus.tween_property(portrait, "modulate", Color.WHITE if speaking else INACTIVE_SPEAKER_TINT, SPEAKER_FOCUS_SECONDS)


## Clave del CSV de la línea actual; incluye los planos sin texto.
func _line_key(line_index: int = _line_index) -> String:
	var key_format := "L1_EPILOGUE_%02d" if epilogue else "L1_STORY_%02d"
	if level_id == "level_5":
		key_format = "L5_" + level_five_part + "_%02d"
	return key_format % (int(_shots[_slide_index][1]) + line_index)


## Depende solo de la línea actual, así que también es correcta al retroceder.
func _update_lucho_expression() -> void:
	match LUCHO_EXPRESSIONS.get(_line_key(), ""):
		"asustado": _lucho.texture = lucho_asustado
		"aterrado": _lucho.texture = lucho_aterrado
		"decidido": _lucho.texture = lucho_decidido
		"emocionado": _lucho.texture = lucho_emocionado
		_: _lucho.texture = _lucho_neutral


## Busca hacia atrás la última expresión del plano; sirve también al retroceder.
## Carga solo la imagen visible: las diez juntas ocuparían casi 47 MB de memoria
## gráfica, demasiado para algunos teléfonos en la versión web.
func _update_milo_expression() -> void:
	var expression := ""
	for index in range(_line_index, -1, -1):
		expression = MILO_EXPRESSIONS.get(_line_key(index), "")
		if not expression.is_empty():
			break
	if expression == _milo_expression:
		return
	_milo_expression = expression
	if expression.is_empty():
		_milo.texture = _milo_neutral
		return
	var portrait := AtlasTexture.new()
	portrait.atlas = load(MILO_SPRITES_DIR + "MILO %s.png" % expression) as Texture2D
	portrait.region = Rect2(MILO_REGIONS[expression], MILO_REGION_SIZE)
	portrait.filter_clip = true
	_milo.texture = portrait


## Busca hacia atrás la última línea del Pelado en el plano; sirve también al retroceder.
func _update_pelado_expression() -> void:
	var expression := ""
	var speakers: String = _shots[_slide_index][2]
	for index in range(_line_index, -1, -1):
		if speakers[index] == "P":
			expression = PELADO_EXPRESSIONS.get(_line_key(index), "")
			break
	match expression:
		"travieso": _pelado.texture = pelado_travieso
		"vanidoso": _pelado.texture = pelado_vanidoso
		"selfie": _pelado.texture = pelado_selfie
		_: _pelado.texture = _pelado_neutral


func _show_dialogue() -> void:
	_dialogue = DIALOGUE_SCENE.instantiate() as DialogueBox
	_dialogue.layer = layer + 1
	add_child(_dialogue)
	var shot: Array = _shots[_slide_index]
	var speakers: String = shot[2]
	var speaker := speakers[_line_index]
	_update_lucho_expression()
	_update_milo_expression()
	_update_pelado_expression()
	_swap_right_character()
	_focus_speaker(speaker)
	var line_number := int(shot[1]) + _line_index
	var line := "" if speaker == "-" else tr(_line_key())
	if level_id == "level_1" and epilogue and line_number == 8:
		_car_horn.volume_db = linear_to_db(AudioManager.sfx_volume_scale)
		_car_horn.play()
	match speaker:
		"M": _dialogue.show_line(DialogueBox.Speaker.MILO, line)
		"L": _dialogue.show_line(DialogueBox.Speaker.LUCHO, line)
		"P": _dialogue.show_colored_line(DialogueBox.TabColor.RED, tr("L1_GUY"), line)
		"D": _dialogue.show_colored_line(DialogueBox.TabColor.RED, tr("L1_DEVIL"), line)
		"T": _dialogue.show_colored_line(DialogueBox.TabColor.YELLOW, tr("L1_THOUGHT"), line)
		"G": _dialogue.show_colored_line(DialogueBox.TabColor.YELLOW, tr("L5_SPEAKER_GIRL"), line)
		"C": _dialogue.show_colored_line(DialogueBox.TabColor.YELLOW, tr("L5_SPEAKER_GIRLS"), line)
		"K": _dialogue.show_colored_line(DialogueBox.TabColor.ORANGE, "Chokki", line)
		"O": _dialogue.show_colored_line(DialogueBox.TabColor.ORANGE, tr("L5_SPEAKER_OPERATOR"), line)
		"S": _dialogue.show_colored_line(DialogueBox.TabColor.RED, tr("L5_SPEAKER_AGENT"), line)
		"R": _dialogue.show_colored_line(DialogueBox.TabColor.YELLOW, tr("L5_SPEAKER_BOTH"), line)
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
	if (not epilogue or level_id == "level_5") and _shots[_slide_index][0] == _shots[previous_slide][0]:
		_show_dialogue()
		return
	_previous_dialogue.disabled = true
	_transition = create_tween()
	_transition.tween_property(_fade, "color:a", 1.0, FADE_SECONDS)
	_animate_characters(_transition, false)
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
	_animate_characters(_transition, false)
	_transition.tween_callback(finished.emit)
