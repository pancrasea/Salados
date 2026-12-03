extends Station

## Estación principal: los pilitos fijos crean un topping al hacer clic.
## El pilito Aji conserva el ItemData maiz_tostado usado por los pedidos.
const HOVER_SHADER := preload("res://src/entities/item/cutting_hover_outline.gdshader")

var _active_toppings: Dictionary = {}
var _hovered_pile: String = ""

@onready var _topping_source: FoodSpawner = $Agregados


func _ready() -> void:
	_bind_pile($AjiPileArea, "maiz_tostado")
	_bind_pile($LimonPileArea, "limon")
	_bind_pile($ChiflePileArea, "chifle")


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
