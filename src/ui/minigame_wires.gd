extends MinigameDemo

const HOVER_SHADER := preload("res://src/entities/item/cutting_hover_outline.gdshader")

## Cada fila de arte define un cable y su pareja por color y símbolo.
const WIRE_ART := [
	[
		preload("res://assets/sprites/minigames/objects/cables/Entrada amarilla.png"), Rect2(18, 21, 127, 49),
		preload("res://assets/sprites/minigames/objects/cables/Salida amarilla.png"), Rect2(10, 15, 127, 49),
		preload("res://assets/sprites/minigames/objects/cables/cable amarillo.png"), Rect2(24, 22, 486, 48),
	],
	[
		preload("res://assets/sprites/minigames/objects/cables/Entrada azul.png"), Rect2(12, 17, 127, 49),
		preload("res://assets/sprites/minigames/objects/cables/Salida azul.png"), Rect2(10, 19, 127, 49),
		preload("res://assets/sprites/minigames/objects/cables/cable azul.png"), Rect2(18, 21, 486, 48),
	],
	[
		preload("res://assets/sprites/minigames/objects/cables/Entrada roja.png"), Rect2(16, 19, 127, 49),
		preload("res://assets/sprites/minigames/objects/cables/Salida roja.png"), Rect2(16, 23, 127, 49),
		preload("res://assets/sprites/minigames/objects/cables/Cable rojo.png"), Rect2(15, 16, 486, 48),
	],
	[
		preload("res://assets/sprites/minigames/objects/cables/Entrada verde.png"), Rect2(16, 20, 127, 49),
		preload("res://assets/sprites/minigames/objects/cables/Salida verde.png"), Rect2(13, 16, 127, 49),
		preload("res://assets/sprites/minigames/objects/cables/cable verde.png"), Rect2(15, 19, 486, 48),
	],
]
const ROW_Y := 485.0
const ROW_SPACING := 130.0
const LEFT_EDGE := 651.0
const PLUG_X := 764.0
const SOCKET_X := 1195.0
const PLUG_BACK_OFFSET := Vector2(-57.0, 0.0)
const SOCKET_SNAP_OFFSET := Vector2(-113.0, 0.0)

## Longitud máxima del cable como múltiplo del ancho original del sprite.
@export_range(1.0, 5.0, 0.1) var max_extension_multiplier: float = 3.0

class Wire:
	var plug: Sprite2D
	var socket: Sprite2D
	var body: Sprite2D
	var plug_highlight: Sprite2D
	var socket_highlight: Sprite2D
	var anchor: Vector2
	var home: Vector2
	var connected: bool = false


@onready var _background: TextureRect = $Overlay/Background
@onready var _playfield: Node2D = $Overlay/Playfield

var _wires: Array[Wire] = []
var _dragged: Wire
var _grab_offset: Vector2
var _connections := 0


func _ready() -> void:
	_background.resized.connect(_fit_playfield.bind(_playfield, _background))
	_fit_playfield(_playfield, _background)
	_spawn_wires()
	super._ready()


## Baraja las salidas en la columna derecha y conserva la pareja de cada entrada.
func _spawn_wires() -> void:
	var count := level_config.minigame_wire_count if level_config != null else WIRE_ART.size()
	var selected_art := WIRE_ART.duplicate()
	selected_art.shuffle()
	var socket_rows: Array[int] = []
	for index in count:
		socket_rows.append(index)
	socket_rows.shuffle()
	var highlight_material := ShaderMaterial.new()
	highlight_material.shader = HOVER_SHADER
	var first_row := ROW_Y + (WIRE_ART.size() - count) * ROW_SPACING * 0.5
	for index in count:
		var art: Array = selected_art[index]
		var row_y := first_row + index * ROW_SPACING
		var wire := Wire.new()
		wire.home = Vector2(PLUG_X, row_y)
		wire.anchor = Vector2(LEFT_EDGE, row_y)
		wire.plug = _make_sprite(art[0], art[1], 2)
		wire.socket = _make_sprite(art[2], art[3], 1)
		wire.plug_highlight = _add_highlight(wire.plug, highlight_material)
		wire.socket_highlight = _add_highlight(wire.socket, highlight_material)
		wire.socket.position = Vector2(SOCKET_X, first_row + socket_rows[index] * ROW_SPACING)
		wire.body = _make_sprite(art[4], art[5], 0)
		wire.body.centered = false
		wire.body.offset.y = -art[5].size.y * 0.5
		wire.body.position = wire.anchor
		wire.body.scale.y = 0.55
		_place_plug(wire, wire.home)
		_wires.append(wire)


func _make_sprite(texture: Texture2D, region: Rect2, order: int) -> Sprite2D:
	var trimmed := AtlasTexture.new()
	trimmed.atlas = texture
	trimmed.region = region
	trimmed.filter_clip = true
	var sprite := Sprite2D.new()
	sprite.texture = trimmed
	sprite.z_index = order
	_playfield.add_child(sprite)
	return sprite


## El contorno sigue a su conector y conserva visible el símbolo original.
func _add_highlight(connector: Sprite2D, material: ShaderMaterial) -> Sprite2D:
	var highlight := Sprite2D.new()
	highlight.texture = connector.texture
	highlight.material = material
	highlight.scale = Vector2(1.1, 1.24)
	highlight.show_behind_parent = true
	highlight.hide()
	connector.add_child(highlight)
	return highlight


func _process(delta: float) -> void:
	super._process(delta)
	var hovered := _find_plug_at(_playfield.get_local_mouse_position()) if _dragged == null else null
	for wire in _wires:
		wire.plug_highlight.visible = wire == hovered
		wire.socket_highlight.visible = wire == _dragged and _can_snap(wire)


func _input(event: InputEvent) -> void:
	if _completed:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var point := _playfield.make_canvas_position_local(event.position)
		if event.pressed:
			_grab_plug(point)
		elif _dragged != null:
			_drop_plug(point)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragged != null:
		_place_plug(_dragged, _playfield.make_canvas_position_local(event.position) + _grab_offset)
		get_viewport().set_input_as_handled()


func _grab_plug(point: Vector2) -> void:
	_dragged = _find_plug_at(point)
	if _dragged == null:
		return
	_grab_offset = _dragged.plug.position - point
	_dragged.plug.z_index = 3
	get_viewport().set_input_as_handled()


func _find_plug_at(point: Vector2) -> Wire:
	for wire in _wires:
		if not wire.connected and _contains_point(wire.plug, point):
			return wire
	return null


func _contains_point(sprite: Sprite2D, point: Vector2) -> bool:
	return sprite.get_rect().grow(12.0).has_point(point - sprite.position)


## El aviso de encaje y la suelta usan la misma salida y zona de detección.
func _can_snap(wire: Wire) -> bool:
	return _contains_point(wire.socket, wire.plug.position)


## El cuerpo parte del anclaje fijo y termina detrás de la cabeza móvil.
func _place_plug(wire: Wire, position: Vector2) -> void:
	var back := position + PLUG_BACK_OFFSET
	back.x = maxf(back.x, wire.anchor.x + 1.0)
	var span := back - wire.anchor
	var original_length := wire.body.texture.get_width()
	span = span.limit_length(original_length * max_extension_multiplier)
	wire.plug.position = wire.anchor + span - PLUG_BACK_OFFSET
	wire.body.rotation = span.angle()
	wire.body.scale.x = span.length() / original_length


## Soltar sobre una salida distinta devuelve la entrada a su fila original.
func _drop_plug(point: Vector2) -> void:
	var wire := _dragged
	_dragged = null
	wire.plug.z_index = 2
	_place_plug(wire, point + _grab_offset)
	if not _can_snap(wire):
		_place_plug(wire, wire.home)
		return
	_place_plug(wire, wire.socket.position + SOCKET_SNAP_OFFSET)
	wire.connected = true
	_connections += 1
	if _connections == _wires.size():
		_finish(true)
