extends Control

## Menú de pausa. Vive como hijo de un CanvasLayer en main.tscn con
## process_mode = ALWAYS para capturar input aunque el árbol esté pausado.
## Se activa con Escape (ui_cancel) y llama a main.gd para pausar/reanudar
## el timer del día junto con get_tree().paused.

@onready var settings_overlay: Control = $SettingsOverlay
@onready var music_slider: HSlider = $SettingsOverlay/SettingsPanel/Margin/Content/MusicRow/MusicSlider
@onready var sfx_slider: HSlider = $SettingsOverlay/SettingsPanel/Margin/Content/SfxRow/SfxSlider
@onready var music_value: Label = $SettingsOverlay/SettingsPanel/Margin/Content/MusicRow/MusicValue
@onready var sfx_value: Label = $SettingsOverlay/SettingsPanel/Margin/Content/SfxRow/SfxValue
@onready var settings_title: Label = $SettingsOverlay/SettingsPanel/Margin/Content/Title
@onready var music_label: Label = $SettingsOverlay/SettingsPanel/Margin/Content/MusicRow/MusicLabel
@onready var sfx_label: Label = $SettingsOverlay/SettingsPanel/Margin/Content/SfxRow/SfxLabel
@onready var close_button: Button = $SettingsOverlay/SettingsPanel/Margin/Content/CloseButton
@onready var tutorial_button: Button = $TutorialButton
@onready var restart_button: Button = $RestartButton
## Espacia las muestras para que arrastrar un slider no apile sonidos.
var _last_preview_msec: int = -1000
## La portada usa este panel sin detener ni reanudar un día.
var _opened_from_menu: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_localized_atlas()
	_localize_settings()
	music_slider.value_changed.connect(_on_music_value_changed)
	sfx_slider.value_changed.connect(_on_sfx_value_changed)
	close_button.pressed.connect(_close_settings)
	tutorial_button.pressed.connect(_on_tutorial_button_pressed)
	restart_button.pressed.connect(_on_restart_button_pressed)
	hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_localized_atlas()
		_localize_settings()


func _localize_settings() -> void:
	settings_title.text = tr("PAUSE_AUDIO_TITLE")
	music_label.text = tr("PAUSE_AUDIO_MUSIC")
	sfx_label.text = tr("PAUSE_AUDIO_EFFECTS")
	close_button.text = tr("PAUSE_AUDIO_CLOSE")
	tutorial_button.text = tr("PAUSE_TUTORIAL")
	restart_button.text = tr("LEVEL_RESTART")


## Mantiene las regiones del atlas de pausa al cambiar su PNG por idioma.
func _apply_localized_atlas() -> void:
	var path := tr("MENU_BUTTONS_ATLAS")
	if not ResourceLoader.exists(path):
		path = "res://assets/sprites/ui/buttons/botones-21_es.png"
	var atlas := load(path) as Texture2D
	if atlas == null:
		return
	for button: TextureButton in [%HomeButton, %OptionButton, %ContinueButton]:
		var original := button.texture_normal as AtlasTexture
		if original == null:
			continue
		var localized := original.duplicate() as AtlasTexture
		localized.atlas = atlas
		button.texture_normal = localized


func _unhandled_input(event: InputEvent) -> void:
	if GameManager.minigame_active or (is_instance_valid(GameManager.main) and GameManager.main.is_tutorial_active()):
		return
	if event.is_action_pressed("ui_cancel"):
		if settings_overlay.visible:
			_close_settings()
		elif get_tree().paused:
			if visible:
				_resume_game()
		elif get_node_or_null("/root/Main/SceneLayer/MainMenu") != null:
			open_from_menu()
		else:
			_pause_game()
		get_viewport().set_input_as_handled()


func _pause_game() -> void:
	GameEvents.close_refill_menu.emit()
	AudioManager.play_sound(AudioManager.SFX.PAUSE)
	AudioManager.set_music_muffled(true)
	settings_overlay.hide()
	tutorial_button.visible = not _opened_from_menu
	restart_button.visible = not _opened_from_menu and GameManager.selected_level != null
	show()
	get_tree().paused = true
	# Detener el contador del día mientras está pausado.
	if not _opened_from_menu and is_instance_valid(GameManager.main):
		GameManager.main.on_game_paused()
	%ContinueButton.grab_focus()

## Abre la pausa desde la portada y conserva esa pantalla al cerrar.
func open_from_menu() -> void:
	if visible:
		return
	_opened_from_menu = true
	_pause_game()

func _resume_game() -> void:
	AudioManager.set_music_muffled(false)
	get_tree().paused = false
	settings_overlay.hide()
	hide()
	# Reanudar el contador del día.
	if not _opened_from_menu and is_instance_valid(GameManager.main):
		GameManager.main.on_game_resumed()
	_opened_from_menu = false


func _on_continue_button_pressed() -> void:
	_resume_game()


func _on_restart_button_pressed() -> void:
	AudioManager.set_music_muffled(false)
	hide()
	GameManager.restart_level()

func _on_home_button_pressed() -> void:
	if _opened_from_menu:
		_resume_game()
		return
	AudioManager.set_music_muffled(false)
	get_tree().paused = false
	settings_overlay.hide()
	hide()
	GameManager.go_to_menu()
	

func _on_option_button_pressed() -> void:
	## Carga las preferencias actuales sin volver a guardar ni emitir cambios.
	music_slider.set_value_no_signal(roundf(AudioManager.music_volume_scale * 100.0))
	sfx_slider.set_value_no_signal(roundf(AudioManager.sfx_volume_scale * 100.0))
	_update_volume_labels()
	settings_overlay.show()
	music_slider.grab_focus()


## Reabre el tutorial desde cualquier nivel y mantiene el menú de pausa detrás.
func _on_tutorial_button_pressed() -> void:
	if is_instance_valid(GameManager.main):
		GameManager.main.open_tutorial(true)


func _on_music_value_changed(value: float) -> void:
	AudioManager.set_music_volume(value / 100.0)
	_update_volume_labels()
	_preview_volume(value / 100.0)


func _on_sfx_value_changed(value: float) -> void:
	AudioManager.set_sfx_volume(value / 100.0)
	_update_volume_labels()
	_preview_volume(value / 100.0)


func _preview_volume(scale: float) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_preview_msec < 120:
		return
	_last_preview_msec = now
	AudioManager.play_sound(AudioManager.SFX.CORRECT_COIN, scale)


func _update_volume_labels() -> void:
	music_value.text = "%d%%" % int(music_slider.value)
	sfx_value.text = "%d%%" % int(sfx_slider.value)


func _close_settings() -> void:
	settings_overlay.hide()
	%OptionButton.grab_focus()
