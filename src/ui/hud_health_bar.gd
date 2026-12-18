@tool
extends Control

## Atlas del marco con corazón y las cuatro variantes de cada unidad de HP.
const ATLAS := preload("res://assets/sprites/ui/BarraVida.png")
const FRAME := Rect2(40, 40, 1084, 239)
const CHANNEL := Rect2(175, 84, 905, 149)
const SEGMENTS: Array[Rect2] = [
	Rect2(222, 327, 99, 155),
	Rect2(362, 327, 99, 155),
	Rect2(504, 327, 99, 155),
	Rect2(644, 327, 99, 155),
]

var _health := 10
var _max_health := 10


func _ready() -> void:
	resized.connect(queue_redraw)


## Cada unidad restante ocupa un segmento; la vida se vacía desde la derecha.
func set_health(health: int, max_health: int) -> void:
	_max_health = maxi(max_health, 1)
	_health = clampi(health, 0, _max_health)
	queue_redraw()


func _draw() -> void:
	# Dibujar en coordenadas del atlas conserva la alineación al escalar el nodo.
	var atlas_scale := size / FRAME.size
	draw_set_transform(-FRAME.position * atlas_scale, 0.0, atlas_scale)
	draw_rect(CHANNEL, Color("#49435e"))
	var ratio := float(_health) / _max_health
	var color_index := 0
	if ratio <= 0.2:
		color_index = 3
	elif ratio <= 0.3:
		color_index = 2
	elif ratio <= 0.5:
		color_index = 1
	var segment_width := CHANNEL.size.x / _max_health
	for index in _health:
		var segment := Rect2(CHANNEL.position + Vector2(index * segment_width, 0), Vector2(segment_width, CHANNEL.size.y))
		draw_texture_rect_region(ATLAS, segment, SEGMENTS[color_index])
	# El marco se pinta encima para conservar las esquinas y el corazón.
	draw_texture_rect_region(ATLAS, FRAME, FRAME)
