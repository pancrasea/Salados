extends "res://src/ui/minigame_demo.gd"

## Minijuego 1: clasificar dos monedas de cada tamaño antes de que acabe
## el tiempo. Conserva `finished(won)` para el flujo de pausa de Main.

const COIN_COUNTS := 2
const COIN_SIZES := 3
const COIN_TEXTURES = [
	preload("res://assets/sprites/minigames/objects/moneda_pequenia.png"),
	preload("res://assets/sprites/minigames/objects/moneda_mediana.png"),
	preload("res://assets/sprites/minigames/objects/moneda_grande.png"),
]

@onready var _coins_area: Control = $Overlay/Center/Panel/Margin/Content/CoinsArea
@onready var _drop_zones: Array[PanelContainer] = [
	$Overlay/Center/Panel/Margin/Content/DropZones/Small,
	$Overlay/Center/Panel/Margin/Content/DropZones/Medium,
	$Overlay/Center/Panel/Margin/Content/DropZones/Large,
]

var _dragged_coin: Panel = null
var _drag_offset: Vector2 = Vector2.ZERO
var _placed_count: int = 0


func _ready() -> void:
	_timer.timeout.connect(_finish.bind(false))
	_timer.start(time_limit_seconds)
	_update_time_label()
	for zone in _drop_zones:
		zone.add_theme_stylebox_override("panel", _zone_style(false))
	_spawn_coins()


## Cada partida mezcla las seis monedas; hay exactamente dos por tamaño.
func _spawn_coins() -> void:
	var categories: Array[int] = []
	for category in COIN_SIZES:
		for _index in COIN_COUNTS:
			categories.append(category)
	categories.shuffle()
	for index in categories.size():
		var category: int = categories[index]
		var width := randi_range(78 + category * 28, 90 + category * 28)
		var height := width
		var coin := Panel.new()
		coin.custom_minimum_size = Vector2(width, height)
		coin.size = coin.custom_minimum_size
		coin.position = Vector2(35 + (index % 3) * 220 + (160 - width) / 2.0, 50 + floori(index / 3.0) * 210)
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
	_drag_offset = get_viewport().get_mouse_position() - coin.global_position
	coin.z_index = 10
	_set_coin_hover(coin, true)
	get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if _dragged_coin == null:
		return
	if event is InputEventMouseMotion:
		var mouse_position := get_viewport().get_mouse_position()
		_dragged_coin.global_position = mouse_position - _drag_offset
		_highlight_drop_zone(mouse_position)
	elif event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		if click.button_index == MOUSE_BUTTON_LEFT and not click.pressed:
			_drop_coin(get_viewport().get_mouse_position())
			get_viewport().set_input_as_handled()


func _highlight_drop_zone(mouse_position: Vector2) -> void:
	for zone in _drop_zones:
		zone.add_theme_stylebox_override("panel", _zone_style(zone.get_global_rect().has_point(mouse_position)))


func _drop_coin(mouse_position: Vector2) -> void:
	var coin := _dragged_coin
	_dragged_coin = null
	var category := int(coin.get_meta("category"))
	var accepted := _drop_zones[category].get_global_rect().has_point(mouse_position)
	if accepted:
		AudioManager.play_sound(AudioManager.SFX.CORRECT_COIN)
		var slots := _drop_zones[category].get_node("Column/Slots") as VBoxContainer
		_coins_area.remove_child(coin)
		slots.add_child(coin)
		coin.z_index = 0
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		# La textura se ajusta al alto del slot: 52 px duplica la moneda apilada.
		coin.custom_minimum_size = Vector2(coin.custom_minimum_size.x, 52)
		(coin.get_node("HoverOverlay") as ColorRect).hide()
		_placed_count += 1
		if _placed_count == COIN_COUNTS * COIN_SIZES:
			_finish(true)
	else:
		AudioManager.play_sound(AudioManager.SFX.HIT)
		var origin: Vector2 = coin.get_meta("origin")
		coin.position = origin
		coin.z_index = 0
		_set_coin_hover(coin, coin.get_global_rect().has_point(mouse_position))
	_highlight_drop_zone(Vector2(-1, -1))
