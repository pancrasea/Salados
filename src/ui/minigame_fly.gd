class_name MinigameFly extends Control

## El Control ocupa el doble del diámetro visible de la mosca para que
## acertar con el mouse sea permisivo. `clicked` se emite una sola vez.
signal clicked(fly: MinigameFly)
enum ColorVariant { RED, GREEN, BLACK }

const RED_TEXTURE := preload("res://assets/sprites/minigames/objects/mosca_roja.png")
const GREEN_TEXTURE := preload("res://assets/sprites/minigames/objects/mosca_verde.png")
const BLACK_TEXTURE := preload("res://assets/sprites/minigames/objects/mosca.png")

@export_range(6.0, 80.0, 1.0) var radius: float = 13.0
## Define tanto el sprite como el patrón de movimiento elegido por Minigame2.
@export var color_variant: ColorVariant = ColorVariant.RED

var _hovered: bool = false
var _clicked: bool = false


func _ready() -> void:
	size = Vector2.ONE * radius * 4.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))


func _draw() -> void:
	var center := size / 2.0
	if _hovered:
		draw_circle(center, radius + 6.0, Color(0.35, 0.93, 0.47, 0.55))
	var sprite := RED_TEXTURE
	match color_variant:
		ColorVariant.GREEN: sprite = GREEN_TEXTURE
		ColorVariant.BLACK: sprite = BLACK_TEXTURE
	var sprite_size := sprite.get_size() * (radius * 2.0 / maxf(sprite.get_width(), sprite.get_height()))
	draw_texture_rect(sprite, Rect2(center - sprite_size * 0.5, sprite_size), false)


func _set_hover(hovered: bool) -> void:
	_hovered = hovered
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _clicked or not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
		_clicked = true
		clicked.emit(self)
		accept_event()
