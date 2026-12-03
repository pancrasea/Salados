extends Control
@onready var main_container: Panel = $MainContainer
@onready var video: VideoStreamPlayer = $VideoStreamPlayer
@onready var skip_btn: Button = $SkipBtn
@onready var language_select: OptionButton = $LanguageSelect
@onready var continue_button: Button = %ContinueButton

const LANGUAGE_CODES = ["es", "en", "pt_BR"]
const LANGUAGE_SETTINGS_PATH: String = "user://settings.cfg"
const SPANISH_BUTTON_ATLAS: String = "res://assets/sprites/ui/buttons/botones-21_es.png"
const SPANISH_CINEMATIC: String = "res://assets/cinematic_es.ogv"

func _ready() -> void:
	var resume_level := GameManager.get_resume_level()
	continue_button.disabled = resume_level == null or not GameManager.is_level_unlocked(resume_level)
	language_select.add_item("Español")
	language_select.add_item("English")
	language_select.add_item("Português (BR)")
	var settings := ConfigFile.new()
	var locale := "es"
	if settings.load(LANGUAGE_SETTINGS_PATH) == OK:
		locale = str(settings.get_value("language", "locale", "es"))
	if locale not in LANGUAGE_CODES:
		locale = "es"
	TranslationServer.set_locale(locale)
	language_select.select(LANGUAGE_CODES.find(locale))
	language_select.item_selected.connect(_on_language_selected)
	_apply_menu_atlas()
	_apply_cinematic()
	AudioManager.play_music(AudioManager.MUSIC.MAIN_THEME)


## Guarda el idioma elegido y actualiza los atlas del menú al instante.
func _on_language_selected(index: int) -> void:
	if index < 0 or index >= LANGUAGE_CODES.size():
		return
	var locale: String = LANGUAGE_CODES[index]
	TranslationServer.set_locale(locale)
	var settings := ConfigFile.new()
	settings.load(LANGUAGE_SETTINGS_PATH)
	settings.set_value("language", "locale", locale)
	settings.save(LANGUAGE_SETTINGS_PATH)
	_apply_menu_atlas()
	_apply_cinematic()


## Cada idioma usa una copia del mismo atlas y conserva sus regiones originales.
## Si falta una variante, muestra el arte español hasta reemplazar el PNG.
func _apply_menu_atlas() -> void:
	var atlas_path := tr("MENU_BUTTONS_ATLAS")
	if not ResourceLoader.exists(atlas_path):
		atlas_path = SPANISH_BUTTON_ATLAS
	var atlas := load(atlas_path) as Texture2D
	if atlas == null:
		return
	for button: TextureButton in [%PlayButton, %GalleryButton, %ExitButton]:
		for property in ["texture_normal", "texture_hover"]:
			var original := button.get(property) as AtlasTexture
			if original == null:
				continue
			var localized := original.duplicate() as AtlasTexture
			localized.atlas = atlas
			button.set(property, localized)


## El CSV elige el archivo .ogv; las tres copias conservan el video actual hasta reemplazarlas.
func _apply_cinematic() -> void:
	var path := tr("MENU_CINEMATIC")
	if not FileAccess.file_exists(path):
		path = SPANISH_CINEMATIC
	var localized_stream := VideoStreamTheora.new()
	localized_stream.file = path
	video.stream = localized_stream

func _on_play_button_pressed() -> void:
	GameManager.go_to_level_select()
	AudioManager.play_sound(AudioManager.SFX.UI_CONFIRM)


func _on_continue_button_pressed() -> void:
	GameManager.continue_level()
	AudioManager.play_sound(AudioManager.SFX.UI_CONFIRM)


func _on_gallery_button_pressed() -> void:
	pass # Replace with function body.


func _on_exit_button_pressed() -> void:
	get_tree().quit()


func _on_option_button_pressed() -> void:
	pass # Replace with function body.


func _on_skip_btn_pressed() -> void:
	video.stop()

	GameManager.go_to_level_select()
	AudioManager.play_sound(AudioManager.SFX.UI_CONFIRM)

	main_container.visible = true
	skip_btn.visible = false

