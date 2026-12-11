extends Station

## Estación principal: los pilitos fijos crean un topping al hacer clic.
## El pilito Aji conserva el ItemData maiz_tostado usado por los pedidos.
const HOVER_SHADER := preload("res://src/entities/item/cutting_hover_outline.gdshader")
const MONO_PIDIENDO := preload("res://assets/sprites/environment/mono_pidiendo.png")
const MONO_COOLDOWN := preload("res://assets/sprites/environment/mono_cooldown.png")

var _active_toppings: Dictionary = {}
var _hovered_pile: String = ""
var _monkey_hovered: bool = false
var _monkey_pressed: bool = false

@onready var _topping_source: FoodSpawner = $Agregados
@onready var _monkey_area: Area2D = $MonoArea
@onready var _monkey_sprite: Sprite2D = $MonoArea/MonoSprite
@onready var _monkey_overlay: Sprite2D = $MonoArea/MonoSprite/HoverOverlay
@onready var _monkey_price: Label = $MonoArea/PriceLabel


func _ready() -> void:
	_bind_pile($AjiPileArea, "maiz_tostado")
	_bind_pile($LimonPileArea, "limon")
	_bind_pile($ChiflePileArea, "chifle")
	_monkey_area.mouse_entered.connect(_on_monkey_hover.bind(true))
	_monkey_area.mouse_exited.connect(_on_monkey_hover.bind(false))
	_monkey_area.input_event.connect(_on_monkey_input)
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager != null:
		# El nivel controla si hay toppings disponibles y visibles en la estación.
		var level := game_manager.get("selected_level") as LevelConfig
		var toppings_enabled := level == null or level.max_toppings > 0
		for pile in [$Aji, $Aji2, $Aji3, $Limon, $Chifle]:
			pile.visible = toppings_enabled
		for area in [$AjiPileArea, $LimonPileArea, $ChiflePileArea]:
			area.input_pickable = toppings_enabled
		game_manager.connect("salinity_changed", Callable(self, "_refresh_monkey"))
		_refresh_monkey()


func _bind_pile(area: Area2D, item_id: String) -> void:
	area.mouse_entered.connect(_set_pile_hover.bind(item_id, true))
	area.mouse_exited.connect(_set_pile_hover.bind(item_id, false))
	area.input_event.connect(_on_pile_input.bind(area, item_id))


func _pile_sprites(item_id: String) -> Array[Sprite2D]:
	var sprites: Array[Sprite2D] = []
	match item_id:
		"maiz_tostado":
			sprites.append($Aji as Sprite2D)
			sprites.append($Aji2 as Sprite2D)
			sprites.append($Aji3 as Sprite2D)
		"limon": sprites.append($Limon as Sprite2D)
		"chifle": sprites.append($Chifle as Sprite2D)
	return sprites


func _set_pile_hover(item_id: String, enabled: bool) -> void:
	for sprite in _pile_sprites(item_id):
		var outline := sprite.get_node_or_null("HoverOutline") as Sprite2D
		if enabled and outline == null:
			outline = Sprite2D.new()
			outline.name = "HoverOutline"
			outline.texture = sprite.texture
			outline.scale = Vector2.ONE * 1.12
			outline.show_behind_parent = true
			var material := ShaderMaterial.new()
			material.shader = HOVER_SHADER
			outline.material = material
			sprite.add_child(outline)
		elif not enabled and outline != null:
			sprite.remove_child(outline)
			outline.queue_free()
	if enabled:
		_hovered_pile = item_id
		if BaseItem.current_item_dragging == null:
			Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	elif _hovered_pile == item_id:
		_hovered_pile = ""
		if BaseItem.current_item_dragging == null:
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _process(_delta: float) -> void:
	if _hovered_pile != "" and not is_visible_in_tree():
		_set_pile_hover(_hovered_pile, false)
	if _monkey_hovered and not is_visible_in_tree():
		_on_monkey_hover(false)


## El mono pide dinero por encima de media barra; tras pagar conserva su
## sprite de cooldown hasta que la saladez vuelve a superar ese umbral.
func _refresh_monkey(_value: float = 0.0) -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager == null:
		return
	var asking: bool = float(game_manager.get("salinity")) > 50.0 \
		and not bool(game_manager.get("monkey_cooldown"))
	var cooling: bool = bool(game_manager.get("monkey_cooldown")) and not asking
	_monkey_area.visible = asking or cooling
	_monkey_area.input_pickable = asking
	_monkey_sprite.texture = MONO_PIDIENDO if asking else MONO_COOLDOWN
	_monkey_overlay.texture = _monkey_sprite.texture
	_monkey_price.visible = asking
	var level := game_manager.get("selected_level") as LevelConfig
	if level != null:
		_monkey_price.text = "$%d" % level.monkey_cost
	if not asking:
		_on_monkey_hover(false)


func _on_monkey_hover(enabled: bool) -> void:
	_monkey_hovered = enabled
	if not enabled:
		_monkey_pressed = false
	_monkey_overlay.visible = enabled
	_monkey_overlay.modulate.a = 0.65 if _monkey_pressed else 0.4
	if BaseItem.current_item_dragging == null:
		Input.set_default_cursor_shape(
			Input.CURSOR_POINTING_HAND if enabled else Input.CURSOR_ARROW
		)


## El pago se confirma al soltar el clic sobre el mono; sin saldo no cambia
## la barra ni se activa el cooldown.
func _on_monkey_input(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if not (event is InputEventMouseButton):
		return
	var click := event as InputEventMouseButton
	if click.button_index != MOUSE_BUTTON_LEFT or BaseItem.current_item_dragging != null:
		return
	if click.pressed:
		_monkey_pressed = true
		_monkey_overlay.modulate.a = 0.65
	elif _monkey_pressed:
		_monkey_pressed = false
		var game_manager := get_node_or_null("/root/GameManager")
		if game_manager != null:
			game_manager.call("pay_monkey")
		_refresh_monkey()


## Un clic crea una unidad sobre el pilito y empieza a arrastrarla enseguida.
## Mientras esa unidad exista no se generan duplicados del mismo tipo.
func _on_pile_input(_viewport: Node, event: InputEvent, _shape_idx: int, area: Area2D, item_id: String) -> void:
	if not (event is InputEventMouseButton):
		return
	var click := event as InputEventMouseButton
	if click.button_index != MOUSE_BUTTON_LEFT or not click.pressed \
	or BaseItem.current_item_dragging != null:
		return
	var existing := _active_toppings.get(item_id) as BaseItem
	if is_instance_valid(existing):
		return
	var food: ItemData = null
	for candidate in _topping_source.foods:
		if candidate != null and candidate.item_id == item_id:
			food = candidate
			break
	if food == null or _topping_source.item_scene == null:
		return
	var item := _topping_source.item_scene.instantiate() as BaseItem
	if item == null:
		return
	item.data = food
	item.scale = _topping_source.item_scale
	item.z_index = 2
	_topping_source.add_child(item)
	item.global_position = area.global_position
	_fit_topping_click_area(item)
	_active_toppings[item_id] = item
	item.tree_exited.connect(_on_topping_exited.bind(item_id))
	item.begin_drag(true)


func _fit_topping_click_area(item: BaseItem) -> void:
	var collider := item.get_node_or_null("Area2D/CollisionShape2D") as CollisionShape2D
	if collider == null or item.sprite_2d == null or item.sprite_2d.texture == null:
		return
	var shape := collider.shape as RectangleShape2D
	if shape == null:
		return
	var adjusted := shape.duplicate() as RectangleShape2D
	adjusted.size = item.sprite_2d.texture.get_size() * item.sprite_2d.scale.abs() \
		* _topping_source.click_area_visual_factor
	collider.shape = adjusted


func _on_topping_exited(item_id: String) -> void:
	_active_toppings.erase(item_id)
