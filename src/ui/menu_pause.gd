extends Control

## Menú de pausa. Vive como hijo de un CanvasLayer en main.tscn con
## process_mode = ALWAYS para capturar input aunque el árbol esté pausado.
## Se activa con Escape (ui_cancel) y llama a main.gd para pausar/reanudar
## el timer del día junto con get_tree().paused.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_localized_atlas()
	hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_localized_atlas()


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
	if GameManager.minigame_active:
		return
	if event.is_action_pressed("ui_cancel"):
		if get_tree().paused:
			_resume_game()
		else:
			_pause_game()
		get_viewport().set_input_as_handled()


func _pause_game() -> void:
	show()
	get_tree().paused = true
	# Detener el contador del día mientras está pausado.
	if is_instance_valid(GameManager.main):
		GameManager.main.on_game_paused()
	%ContinueButton.grab_focus()

func _resume_game() -> void:
	get_tree().paused = false
	hide()
	# Reanudar el contador del día.
	if is_instance_valid(GameManager.main):
		GameManager.main.on_game_resumed()


func _on_continue_button_pressed() -> void:
	_resume_game()

func _on_home_button_pressed() -> void:
	get_tree().paused = false
	hide()
	GameManager.go_to_menu()
	

func _on_option_button_pressed() -> void:
	pass
