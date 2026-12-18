extends CanvasLayer

const ART_SIZE := Vector2(2774, 1500)
const BUTTON_STYLE := preload("res://src/ui/menu_button_style.gd")

@onready var _screen: Control = $Screen
@onready var _artwork: Control = $Screen/Artwork
@onready var _back: Button = $Screen/Artwork/Message/Back


func _ready() -> void:
	BUTTON_STYLE.apply(_back)
	_back.pressed.connect(_return_to_menu)
	_screen.resized.connect(_fit_artwork)
	_fit_artwork()


## El texto y el botón comparten la transformación de la ilustración y su recuadro.
func _fit_artwork() -> void:
	var fit := maxf(_screen.size.x / ART_SIZE.x, _screen.size.y / ART_SIZE.y)
	_artwork.scale = Vector2.ONE * fit
	_artwork.position = (_screen.size - ART_SIZE * fit) * 0.5


func _return_to_menu() -> void:
	queue_free()
	GameManager.go_to_menu()
