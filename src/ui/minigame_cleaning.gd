extends MinigameDemo

const STAINS: Array[Texture2D] = [
	preload("res://assets/sprites/minigames/objects/limpieza/Mancha_1.png"),
	preload("res://assets/sprites/minigames/objects/limpieza/Mancha_2.png"),
	preload("res://assets/sprites/minigames/objects/limpieza/Mancha_3.png"),
	preload("res://assets/sprites/minigames/objects/limpieza/Mancha_4.png"),
]
const CLOTH := preload("res://assets/sprites/minigames/objects/limpieza/trapo.png")
const STAIN_SCALE := 0.8
const CLOTH_REACH := 65.0
const SCRUBS_PER_STAIN := 3
## Esta zona queda dentro de la superficie y deja libre el soporte del trapo.
const STAIN_AREA := Rect2(480.0, 295.0, 810.0, 600.0)

@onready var _background: TextureRect = $Overlay/Background
@onready var _playfield: Node2D = $Overlay/Playfield

var _cloth: Sprite2D
var _stains: Dictionary[Sprite2D, int] = {}
var _following_cursor := false


func _ready() -> void:
	_background.resized.connect(_fit_playfield.bind(_playfield, _background))
	_fit_playfield(_playfield, _background)
	_spawn_stains()
	_cloth = Sprite2D.new()
	_cloth.texture = CLOTH
	_cloth.scale = Vector2.ONE * 0.85
	_cloth.position = Vector2(1515, 550)
	_playfield.add_child(_cloth)
	super._ready()


## Sortea una posición por cuadrante para que las cuatro manchas queden separadas.
func _spawn_stains() -> void:
	var shuffled := STAINS.duplicate()
	shuffled.shuffle()
	var cell_size := STAIN_AREA.size * 0.5
	for index in shuffled.size():
		var cell_origin := STAIN_AREA.position + Vector2(index % 2, floori(index / 2.0)) * cell_size
		var center := cell_origin + cell_size * Vector2(randf_range(0.31, 0.69), randf_range(0.32, 0.68))
		var stain := Sprite2D.new()
		stain.texture = shuffled[index]
		stain.scale = Vector2.ONE * STAIN_SCALE
		stain.position = center
		_playfield.add_child(stain)
		_stains[stain] = 0


func _input(event: InputEvent) -> void:
	if _completed:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var point := _playfield.make_canvas_position_local(event.position)
		_following_cursor = true
		_move_cloth(point, point)
		get_viewport().set_input_as_handled()
	elif _following_cursor and event is InputEventMouseMotion:
		_move_cloth(_cloth.position, _playfield.make_canvas_position_local(event.position))
		get_viewport().set_input_as_handled()


## Cuenta una pasada al entrar en la mancha, incluso si el cursor la cruza
## entre eventos. El trapo debe salir antes de que otra pasada cuente.
func _move_cloth(from: Vector2, to: Vector2) -> void:
	_cloth.position = to
	if from.is_equal_approx(to):
		return
	for stain: Sprite2D in _stains.keys():
		var texture_size := stain.texture.get_size()
		var reach := CLOTH_REACH + minf(texture_size.x, texture_size.y) * STAIN_SCALE * 0.3
		if from.distance_to(stain.position) <= reach:
			continue
		var closest := Geometry2D.get_closest_point_to_segment(stain.position, from, to)
		if closest.distance_to(stain.position) > reach:
			continue
		_stains[stain] += 1
		if _stains[stain] == SCRUBS_PER_STAIN:
			_stains.erase(stain)
			stain.queue_free()
		else:
			stain.modulate.a = 1.0 - float(_stains[stain]) / SCRUBS_PER_STAIN
	if _stains.is_empty():
		_finish(true)
