extends Control
@onready var main_container: Panel = $MainContainer
@onready var video: VideoStreamPlayer = $VideoStreamPlayer
@onready var skip_btn: Button = $SkipBtn
@onready var language_select: OptionButton = $LanguageSelect
@onready var difficulty_select: OptionButton = $DifficultySelect
@onready var continue_button: Button = %ContinueButton

const LANGUAGE_CODES = ["es", "en", "pt_BR"]
const LANGUAGE_SETTINGS_PATH: String = "user://settings.cfg"
const BUTTON_STYLE = preload("res://src/ui/menu_button_style.gd")
const SELECT_OPTION_FONT_SIZE := 30
const SELECT_OPTION_SPACING := 12

func _ready() -> void:
	var resume_level := GameManager.get_resume_level()
	continue_button.disabled = resume_level == null or not GameManager.is_level_unlocked(resume_level)
	language_select.add_item("Español")
	language_select.add_item("English")
	language_select.add_item("Português (BR)")
	# El desplegable usa fuentes propias, independientes del botón.
	for selector: OptionButton in [language_select, difficulty_select]:
		var popup := selector.get_popup()
		popup.add_theme_font_size_override("font_size", SELECT_OPTION_FONT_SIZE)
		popup.add_theme_constant_override("v_separation", SELECT_OPTION_SPACING)
		popup.about_to_popup.connect(_match_popup_width.bind(selector), CONNECT_DEFERRED)
	var settings := ConfigFile.new()
	var locale := "es"
	if settings.load(LANGUAGE_SETTINGS_PATH) == OK:
		locale = str(settings.get_value("language", "locale", "es"))
	if locale not in LANGUAGE_CODES:
		locale = "es"
	TranslationServer.set_locale(locale)
	language_select.select(LANGUAGE_CODES.find(locale))
	language_select.item_selected.connect(_on_language_selected)
	# Conserva la mecánica elegida en partidas anteriores aunque cambie el nombre.
	GameManager.easy_mode = bool(settings.get_value("gameplay", "easy_mode", true))
	_refresh_difficulty_options()
	difficulty_select.item_selected.connect(_on_difficulty_selected)
	for button: Button in [%PlayButton, %ContinueButton, %GalleryButton, %ExitButton, %CreditsButton]:
		BUTTON_STYLE.apply(button)
		# El menú usa el 80 % del tamaño del botón Omitir de la cinemática.
		button.custom_minimum_size = Vector2(234.0, 67.0)
		for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			var style := button.get_theme_stylebox(state) as StyleBoxTexture
			style.content_margin_left = 32.0
			style.content_margin_right = 32.0
			style.content_margin_top = 16.0
			style.content_margin_bottom = 16.0
	BUTTON_STYLE.apply_text_colors(skip_btn)
	BUTTON_STYLE.apply_text_colors(language_select)
	BUTTON_STYLE.apply_text_colors(difficulty_select)
	# La portada es visual: conserva la música del menú y repite el video.
	video.finished.connect(_on_portada_video_finished)
	video.play()
	AudioManager.play_music(AudioManager.MUSIC.MAIN_THEME)


## Alinea las opciones con el ancho del selector, en coordenadas de pantalla.
func _match_popup_width(selector: OptionButton) -> void:
	var popup := selector.get_popup()
	var width := roundi(selector.size.x * selector.get_screen_transform().get_scale().x)
	popup.min_size.x = width
	popup.size.x = width


## Guarda el idioma elegido; Godot vuelve a traducir los textos de los botones.
func _on_language_selected(index: int) -> void:
	if index < 0 or index >= LANGUAGE_CODES.size():
		return
	var locale: String = LANGUAGE_CODES[index]
	TranslationServer.set_locale(locale)
	_refresh_difficulty_options()
	var settings := ConfigFile.new()
	settings.load(LANGUAGE_SETTINGS_PATH)
	settings.set_value("language", "locale", locale)
	settings.save(LANGUAGE_SETTINGS_PATH)


## Actualiza los nombres traducidos y refleja la preferencia guardada.
func _refresh_difficulty_options() -> void:
	difficulty_select.clear()
	difficulty_select.add_item(tr("MENU_DIFFICULTY_NORMAL"))
	difficulty_select.add_item(tr("MENU_DIFFICULTY_HARD"))
	difficulty_select.select(0 if GameManager.easy_mode else 1)


func _on_difficulty_selected(index: int) -> void:
	GameManager.easy_mode = index == 0
	var settings := ConfigFile.new()
	settings.load(LANGUAGE_SETTINGS_PATH)
	settings.set_value("gameplay", "easy_mode", GameManager.easy_mode)
	settings.save(LANGUAGE_SETTINGS_PATH)


## Reinicia el fondo al terminar sin afectar la música ni los botones.
func _on_portada_video_finished() -> void:
	video.play()

func _on_play_button_pressed() -> void:
	GameManager.go_to_level_select()
	AudioManager.play_sound(AudioManager.SFX.UI_CONFIRM)


func _on_continue_button_pressed() -> void:
	GameManager.continue_level()
	AudioManager.play_sound(AudioManager.SFX.UI_CONFIRM)


func _on_gallery_button_pressed() -> void:
	GameManager.main.call("show_gallery")
	AudioManager.play_sound(AudioManager.SFX.UI_CONFIRM)


func _on_exit_button_pressed() -> void:
	get_tree().quit()


func _on_credits_button_pressed() -> void:
	AudioManager.play_sound(AudioManager.SFX.UI_CONFIRM)
	GameManager.main.call("show_credits")


func _on_option_button_pressed() -> void:
	var pause_menu := get_node_or_null("/root/Main/PauseLayer/MenuPause")
	if pause_menu != null:
		pause_menu.call("open_from_menu")


func _on_skip_btn_pressed() -> void:
	video.stop()

	GameManager.go_to_level_select()
	AudioManager.play_sound(AudioManager.SFX.UI_CONFIRM)

	main_container.visible = true
	skip_btn.visible = false
