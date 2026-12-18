extends "res://src/ui/minigame_demo.gd"

## Minijuego 1: clasificar las monedas sorteadas antes de que acabe
## el tiempo. Conserva `finished(won)` para el flujo de pausa de Main.

const COIN_SIZES := 3
const STACKED_COIN_SIZE := Vector2(104, 104)
const COIN_TEXTURES = [
	preload("res://assets/sprites/minigames/objects/moneda_pequenia.png"),
	preload("res://assets/sprites/minigames/objects/moneda_mediana.png"),
	preload("res://assets/sprites/minigames/objects/moneda_grande.png"),
]

@onready var _coins_area: Control = $Overlay/Center/Panel/Margin/Content/CoinsArea
@onready var _background: TextureRect = $Overlay/Background
@onready var _coin_layout: Control = $Overlay/Center
@onready var _drop_zones: Array[PanelContainer] = [
	$Overlay/Center/Panel/Margin/Content/DropZones/Small,
	$Overlay/Center/Panel/Margin/Content/DropZones/Medium,
	$Overlay/Center/Panel/Margin/Content/DropZones/Large,
]
@onready var _drop_hitboxes: Array[CollisionShape2D] = [
	$Overlay/Center/Panel/Margin/Content/DropZones/Hitboxes/Small,
	$Overlay/Center/Panel/Margin/Content/DropZones/Hitboxes/Medium,
	$Overlay/Center/Panel/Margin/Content/DropZones/Hitboxes/Large,
]

var _dragged_coin: Panel = null
var _drag_offset: Vector2 = Vector2.ZERO
var _placed_count: int = 0
var _coin_count: int = 6
var _design_size: Vector2


func _ready() -> void:
	_design_size = _coin_layout.size
	_background.resized.connect(_fit_coin_layout)
	_fit_coin_layout()
	if level_config != null:
		_coin_count = level_config.minigame_coin_count
	_timer.timeout.connect(_finish.bind(false))
	_timer.start(time_limit_seconds)
	_update_time_label()
	for index in _drop_zones.size():
		var zone := _drop_zones[index]
		zone.add_theme_stylebox_override("panel", _zone_style(false))
		# El rectángulo visible y el área de entrega usan el collider del editor.
		var hitbox := _drop_hitboxes[index]
		var dimensions := (hitbox.shape as RectangleShape2D).size * hitbox.scale.abs()
		zone.position = hitbox.position - dimensions * 0.5
		zone.size = dimensions
	_spawn_coins()


## Proyecta las posiciones del editor al mismo rectángulo que dibuja el fondo.
func _fit_coin_layout() -> void:
	var art_size := _background.texture.get_size()
	var design_fit := minf(_design_size.x / art_size.x, _design_size.y / art_size.y)
	var runtime_fit := minf(_background.size.x / art_size.x, _background.size.y / art_size.y)
	var scale_ratio := runtime_fit / design_fit
	_coin_layout.position = _background.position + (_background.size - _design_size * scale_ratio) * 0.5
	_coin_layout.scale = Vector2.ONE * scale_ratio


## Reparte las monedas entre tamaños y sortea sus posiciones por separado.
func _spawn_coins() -> void:
	var categories: Array[int] = []
	var sizes := [0, 1, 2]
	sizes.shuffle()
	for index in _coin_count:
		categories.append(sizes[index % COIN_SIZES])
	categories.shuffle()
	for index in categories.size():
		var category: int = categories[index]
		var width := randi_range(78 + category * 28, 90 + category * 28)
		var height := width
		var coin := Panel.new()
		coin.custom_minimum_size = Vector2(width, height)
		coin.size = coin.custom_minimum_size
		coin.position = _random_coin_position(coin.size)
		coin.mouse_filter = Control.MOUSE_FILTER_STOP
		coin.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		coin.add_theme_stylebox_override("panel", _coin_style())
		coin.set_meta("category", category)
		coin.set_meta("origin", coin.position)
		_coins_area.add_child(coin)
		var sprite := TextureRect.new()
		sprite.texture = COIN_TEXTURES[category]
		sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin.add_child(sprite)
		sprite.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		# El velo verde marca toda la superficie que se puede arrastrar.
		var hover := ColorRect.new()
		hover.name = "HoverOverlay"
		hover.color = Color(0.39, 0.95, 0.54, 0.25)
		hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hover.hide()
		coin.add_child(hover)
		hover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		coin.mouse_entered.connect(_set_coin_hover.bind(coin, true))
		coin.mouse_exited.connect(_set_coin_hover.bind(coin, false))
		coin.gui_input.connect(_on_coin_gui_input.bind(coin))


## Prueba varias posiciones y conserva la que más separa las monedas.
func _random_coin_position(coin_size: Vector2) -> Vector2:
	var limit := (_coins_area.size - coin_size).max(Vector2.ZERO)
	var best := Vector2.ZERO
	var best_distance := -INF
	for attempt in 40:
		var position := Vector2(randf_range(0.0, limit.x), randf_range(0.0, limit.y))
		var center := position + coin_size * 0.5
		var spacing := INF
		for coin: Control in _coins_area.get_children():
			var edge_gap := (center - (coin.position + coin.size * 0.5)).abs() - (coin_size + coin.size) * 0.5
			spacing = minf(spacing, maxf(edge_gap.x, edge_gap.y))
		if spacing >= 6.0:
			return position
		if spacing > best_distance:
			best = position
			best_distance = spacing
	return best

func _coin_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	return style


func _zone_style(highlighted: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.45, 0.94, 0.55, 0.12) if highlighted else Color(0, 0, 0, 0)
	style.border_color = Color(0.45, 0.94, 0.55, 0.9) if highlighted else Color(0.74, 0.56, 0.87, 0.25)
	style.set_border_width_all(3)
	return style


func _set_coin_hover(coin: Panel, active: bool) -> void:
	if coin.get_parent() != _coins_area:
		return
	var hover := coin.get_node("HoverOverlay") as ColorRect
	hover.visible = active or coin == _dragged_coin


func _on_coin_gui_input(event: InputEvent, coin: Panel) -> void:
	if _dragged_coin != null or not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if click.button_index != MOUSE_BUTTON_LEFT or not click.pressed:
		return
	_dragged_coin = coin
	_drag_offset = _coins_area.get_local_mouse_position() - coin.position
	coin.z_index = 10
	_set_coin_hover(coin, true)
	get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if _dragged_coin == null:
		return
	if event is InputEventMouseMotion:
		var mouse_position := get_viewport().get_mouse_position()
		_dragged_coin.position = _coins_area.make_canvas_position_local(mouse_position) - _drag_offset
		_highlight_drop_zone(mouse_position)
	elif event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		if click.button_index == MOUSE_BUTTON_LEFT and not click.pressed:
			_drop_coin(get_viewport().get_mouse_position())
			get_viewport().set_input_as_handled()


func _highlight_drop_zone(mouse_position: Vector2) -> void:
	for index in _drop_zones.size():
		_drop_zones[index].add_theme_stylebox_override("panel", _zone_style(_contains_drop_point(index, mouse_position)))


## Lee el collider editable directamente en su espacio local, independiente del contenido apilado.
func _contains_drop_point(index: int, mouse_position: Vector2) -> bool:
	var hitbox := _drop_hitboxes[index]
	var dimensions := (hitbox.shape as RectangleShape2D).size
	return Rect2(-dimensions * 0.5, dimensions).has_point(hitbox.make_canvas_position_local(mouse_position))


## Comprueba el punto en el espacio local, también cuando el tablero se escala.
func _contains_pointer(control: Control, mouse_position: Vector2) -> bool:
	return Rect2(Vector2.ZERO, control.size).has_point(control.make_canvas_position_local(mouse_position))


func _drop_coin(mouse_position: Vector2) -> void:
	var coin := _dragged_coin
	_dragged_coin = null
	var category := int(coin.get_meta("category"))
	var accepted := _contains_drop_point(category, mouse_position)
	if accepted:
		AudioManager.play_sound(AudioManager.SFX.CORRECT_COIN)
		var slots := _drop_zones[category].get_node("Column/Slots") as HBoxContainer
		_coins_area.remove_child(coin)
		slots.add_child(coin)
		coin.z_index = 0
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# Evita expandir el rectángulo pequeño por encima de su collider.
		var max_side := minf(STACKED_COIN_SIZE.x, _drop_zones[category].size.y - 6.0)
		coin.custom_minimum_size = Vector2.ONE * max_side
		coin.size = coin.custom_minimum_size
		(coin.get_node("HoverOverlay") as ColorRect).hide()
		_placed_count += 1
		if _placed_count == _coin_count:
			_finish(true)
	else:
		AudioManager.play_sound(AudioManager.SFX.HIT)
		var origin: Vector2 = coin.get_meta("origin")
		coin.position = origin
		coin.z_index = 0
		_set_coin_hover(coin, _contains_pointer(coin, mouse_position))
	_highlight_drop_zone(Vector2(-1, -1))
