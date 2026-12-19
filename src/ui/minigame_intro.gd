class_name MinigameIntro extends CanvasLayer

## Entrada común. finished se emite después del aviso para que Main
## instancie el minijuego y arranque su temporizador.
signal finished()
const DIALOGUE_SCENE := preload("res://src/ui/DialogueBox.tscn")

const BACKGROUNDS = [
	preload("res://assets/sprites/minigames/backgrounds/minijuego_monedas.png"),
	preload("res://assets/sprites/minigames/backgrounds/minijuego_moscas.png"),
	preload("res://assets/sprites/minigames/backgrounds/minijuego_fusibles.png"),
	preload("res://assets/sprites/minigames/backgrounds/minijuego_helado.png"),
	preload("res://assets/sprites/minigames/backgrounds/minijuego_limpieza.png"),
	preload("res://assets/sprites/minigames/backgrounds/minijuego_cables.png"),
]
const WORD_KEYS = [
	"MINIGAME_INTRO_COINS", "MINIGAME_INTRO_FLIES", "MINIGAME_INTRO_FUSES",
	"MINIGAME_INTRO_ICE_CREAM", "MINIGAME_INTRO_CLEANING", "MINIGAME_INTRO_WIRES",
]
const EXPLANATION_KEYS = [
	"MINIGAME_COINS_DIALOGUE", "MINIGAME_FLIES_DIALOGUE", "MINIGAME_FUSES_DIALOGUE",
	"MINIGAME_ICE_CREAM_DIALOGUE", "MINIGAME_CLEANING_DIALOGUE", "MINIGAME_WIRES_DIALOGUE",
]

@onready var background: TextureRect = $Screen/Background
@onready var warning: TextureRect = $Screen/Warning
@onready var word: Label = $Screen/Word
var _kind: int = 0
var _scene: PackedScene


## La escena que Main abrirá determina el fondo y la orden de entrada.
func configure(scene: PackedScene) -> void:
	_scene = scene
	match scene.resource_path.get_file().get_basename():
		"Minigame2": _kind = 1
		"Minigame3": _kind = 2
		"MinigameHelado": _kind = 3
		"MinigameLimpieza": _kind = 4
		"MinigameCables": _kind = 5
		_: _kind = 0


func _ready() -> void:
	background.texture = BACKGROUNDS[_kind]
	word.text = tr(WORD_KEYS[_kind])
	word.hide()
	_play_sequence()


func _play_sequence() -> void:
	# Cada actividad se explica una sola vez, antes de iniciar su temporizador.
	var intro_key: String = EXPLANATION_KEYS[_kind]
	if GameManager.should_show_minigame_intro(_scene, intro_key):
		warning.hide()
		await _show_explanation(intro_key)
		if _kind == 5:
			await _show_explanation("MINIGAME_WIRES_REPLY", DialogueBox.Speaker.MILO)
		GameManager.mark_minigame_intro_seen(intro_key)
	# Cinco destellos y tres golpes ocupan 0.85 segundos en total.
	for flash in 5:
		if flash % 2 == 0:
			AudioManager.play_sound(AudioManager.SFX.HIT)
		warning.show()
		await get_tree().create_timer(0.085, true).timeout
		warning.hide()
		await get_tree().create_timer(0.085, true).timeout

	var viewport_size := get_viewport().get_visible_rect().size
	var centered_x := (viewport_size.x - word.size.x) * 0.5
	word.position = Vector2(-word.size.x, (viewport_size.y - word.size.y) * 0.5)
	word.modulate.a = 1.0
	word.show()
	var animation := create_tween()
	animation.tween_property(word, "position:x", centered_x, 0.28)
	animation.tween_property(word, "modulate:a", 0.42, 0.12)
	animation.tween_property(word, "modulate:a", 1.0, 0.12)
	animation.tween_interval(1.0)
	animation.tween_property(word, "position:x", viewport_size.x, 0.3)
	await animation.finished
	finished.emit()


## Las monedas las presenta el cliente; los demás juegos usan su personaje asignado.
func _show_explanation(key: String, speaker_override: int = -1) -> void:
	var dialogue := DIALOGUE_SCENE.instantiate() as DialogueBox
	add_child(dialogue)
	if _kind == 0:
		dialogue.show_colored_line(DialogueBox.TabColor.YELLOW, tr("MINIGAME_COINS_CUSTOMER"), tr(key))
	else:
		var speaker := DialogueBox.Speaker.MILO if _kind in [1, 2] else DialogueBox.Speaker.LUCHO
		if speaker_override >= 0:
			speaker = speaker_override as DialogueBox.Speaker
		dialogue.show_line(speaker, tr(key))
	await dialogue.dismissed
	dialogue.hide()
	dialogue.queue_free()
