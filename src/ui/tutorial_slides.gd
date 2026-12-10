class_name TutorialSlides extends CanvasLayer

## Modal de tres páginas. Funciona con el árbol pausado y emite finished al
## cerrar la última; Main decide si debe reanudar la partida o volver a pausa.
signal finished()

const PAGES = [
	preload("res://assets/sprites/ui/T_1.png"),
	preload("res://assets/sprites/ui/T_2.png"),
	preload("res://assets/sprites/ui/T_3.png"),
]

@onready var page: TextureRect = $Screen/Page
@onready var hint: Label = $Screen/Hint
var _page_index: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hint.text = tr("TUTORIAL_CLICK_NEXT")
	_show_page()


## La pantalla completa recibe el clic; los hijos visuales ignoran el mouse.
func _on_screen_gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT or not click.pressed:
		return
	get_viewport().set_input_as_handled()
	_page_index += 1
	if _page_index >= PAGES.size():
		finished.emit()
	else:
		_show_page()


func _show_page() -> void:
	page.texture = PAGES[_page_index]
