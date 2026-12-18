extends Station
class_name PreparationStation

## La mesa exige líquido de sopa y tres preparados del pool del nivel.
## Los preparados pueden repetirse; su combinación viaja con el encebollado.
@export var recipe: RecipeData = preload("res://resources/recipes/encebollado.tres")

## Emite cuando el plato terminado ya puede recogerse de la mesa.
signal encebollado_preparado()
## Notifica el ingrediente admitido en mesa, incluido el líquido.
signal ingredient_added(item: ItemData)
## -1: juego libre; 0: bloqueada; 1: preparados únicos; 2: solo caldo; 3: despacho.
var guided_mode: int = -1:
	set(value):
		guided_mode = value
		_actualizar_boton_limpiar()
@export var result_scene: PackedScene = preload("res://src/entities/item/base_item.tscn")
## La referencia se ve en el editor y define la posición y tamaño del plato real.
@export var result_reference: Sprite2D
## Forma que hereda el plato listo para recogerse, independiente de su sprite.
@export var result_hitbox: CollisionShape2D
## Segundo espacio opcional, con geometría editable e ingredientes independientes.
@export var second_ingredient_table: Node2D
@export var second_result_reference: Sprite2D
@export var second_result_hitbox: CollisionShape2D

## Cada espacio conserva su propia receta hasta despacharla o limpiarla.
class PlatingSlot:
	var ingredients: Array[ItemData] = []
	var product: BaseItem
	var table: Node2D
	var reference: Sprite2D
	var hitbox: CollisionShape2D

	func _init(table_node: Node2D, reference_sprite: Sprite2D, reference_hitbox: CollisionShape2D) -> void:
		table = table_node
		reference = reference_sprite
		hitbox = reference_hitbox

var _slots: Array[PlatingSlot] = []

@onready var ingredientes_en_mesa: Node2D = $IngredientesEnMesa
@onready var clear_button: Button = $ClearButton


func _ready() -> void:
	_slots.append(PlatingSlot.new(ingredientes_en_mesa, result_reference, result_hitbox))
	if second_ingredient_table != null:
		_slots.append(PlatingSlot.new(second_ingredient_table, second_result_reference, second_result_hitbox))
	clear_button.pressed.connect(_on_clear_button_pressed)
	clear_button.disabled = true
	var bell := get_node_or_null("ZonaDespacho/DispatchZone") as DispatchZone
	if bell != null:
		bell.use_click_dispatch(_ready_plates)
	for slot in _slots:
		if slot.reference != null:
			slot.reference.hide()


func _ready_plates() -> Array[BaseItem]:
	var items: Array[BaseItem] = []
	for slot in _slots:
		if is_instance_valid(slot.product) and not slot.product.is_queued_for_deletion():
			items.append(slot.product)
	return items


## Descarta lo que quedó en la mesa, incluido el plato listo, sin devolver stock.
func _on_clear_button_pressed() -> void:
	for slot in _slots:
		if is_instance_valid(slot.product):
			slot.product.queue_free()
		slot.ingredients.clear()
		_dibujar_ingredientes(slot)

## BaseItem consulta esto para indicar si el drop en la mesa será aceptado.
func can_receive_ingredient(item: ItemData) -> bool:
	return _find_slot(item) != null


## Cada clic llena el primer espacio que aún admite ese tipo de ingrediente.
## Durante el tutorial solo se usa el espacio original.
func _find_slot(item: ItemData) -> PlatingSlot:
	if item == null or recipe == null or recipe.final_product == null or _slots.is_empty():
		return null
	if guided_mode >= 0:
		if guided_mode == 1:
			if _is_liquid(item):
				return null
			for ingredient in _slots[0].ingredients:
				if _misma_identidad(ingredient, item):
					return null
		elif guided_mode == 2:
			if not _is_liquid(item):
				return null
		else:
			return null
	var liquid := _is_liquid(item)
	if not liquid and not _prepared_pool().any(func(allowed: ItemData) -> bool: return _misma_identidad(allowed, item)):
		return null
	var count := 1 if guided_mode >= 0 else _slots.size()
	for index in mini(count, _slots.size()):
		var slot := _slots[index]
		if is_instance_valid(slot.product):
			continue
		if liquid and not _has_liquid(slot):
			return slot
		if not liquid and _prepared_on_table(slot).size() < _prepared_count():
			return slot
	return null

## Consume un ingrediente válido por clic o drop; completa con sopa y tres
## preparados, incluso si se repite un mismo tipo.
func recibir_ingrediente(item: ItemData) -> bool:
	var slot := _find_slot(item)
	if slot == null:
		return false
	slot.ingredients.append(item)
	if _has_liquid(slot) and _prepared_on_table(slot).size() == _prepared_count():
		if not _crear_encebollado(slot):
			slot.ingredients.pop_back()
			return false
		slot.ingredients.clear()
	AudioManager.play_sound(AudioManager.SFX.PICKUP)
	_dibujar_ingredientes(slot)
	ingredient_added.emit(item)
	return true


func _is_liquid(item: ItemData) -> bool:
	return item != null and item.item_id == "liquido_sopa"


func _has_liquid(slot: PlatingSlot) -> bool:
	for ingredient in slot.ingredients:
		if _is_liquid(ingredient):
			return true
	return false


func _prepared_on_table(slot: PlatingSlot) -> Array[ItemData]:
	var prepared: Array[ItemData] = []
	for ingredient in slot.ingredients:
		if not _is_liquid(ingredient):
			prepared.append(ingredient)
	return prepared


func _prepared_count() -> int:
	var game_manager := get_node_or_null("/root/GameManager")
	var level: LevelConfig = null
	if game_manager != null:
		level = game_manager.get("selected_level") as LevelConfig
	return level.prepared_ingredient_count if level != null else 3


func _prepared_pool() -> Array[ItemData]:
	var game_manager := get_node_or_null("/root/GameManager")
	var level: LevelConfig = null
	if game_manager != null:
		level = game_manager.get("selected_level") as LevelConfig
	if level != null and not level.prepared_ingredient_pool.is_empty():
		return level.prepared_ingredient_pool
	var fallback: Array[ItemData] = []
	for ingredient in recipe.require_ingredients:
		if not _is_liquid(ingredient):
			fallback.append(ingredient)
	return fallback

func _misma_identidad(a: ItemData, b: ItemData) -> bool:
	if a == null or b == null:
		return false
	if a.item_id != "" and b.item_id != "":
		return a.item_id == b.item_id
	return a.resource_path == b.resource_path

## Los ingredientes pendientes quedan visibles en la mesa sin necesitar plato.
func _dibujar_ingredientes(slot: PlatingSlot) -> void:
	_actualizar_boton_limpiar()
	for hijo in slot.table.get_children():
		slot.table.remove_child(hijo)
		hijo.queue_free()
	var cantidad := slot.ingredients.size()
	for indice in range(cantidad):
		var textura := slot.ingredients[indice].icon
		if textura == null:
			continue
		var icono := Sprite2D.new()
		icono.texture = textura
		icono.scale = Vector2.ONE * (90.0 / maxf(textura.get_size().x, textura.get_size().y))
		icono.position = Vector2((indice - (cantidad - 1) * 0.5) * 110.0, 0.0)
		slot.table.add_child(icono)

func _crear_encebollado(slot: PlatingSlot) -> bool:
	if result_scene == null:
		return false
	var producto := result_scene.instantiate() as BaseItem
	if producto == null:
		push_error("PreparationStation.result_scene debe heredar de BaseItem.")
		return false
	producto.data = recipe.final_product.duplicate() as ItemData
	producto.drag_enabled = false
	producto.data.preparation_ingredients = _prepared_on_table(slot)
	producto.data.preparation_key = OrderData.key_of_prepared(producto.data.preparation_ingredients)
	producto.position = to_local(slot.table.global_position)
	if slot.reference != null:
		producto.position = to_local(slot.reference.global_position)
	# Agranda solo el resultado de esta mesa, incluido su área para arrastrarlo.
	producto.scale = Vector2.ONE * 2.0
	add_child(producto)
	if slot.reference != null and producto.sprite_2d != null:
		producto.sprite_2d.global_transform = slot.reference.global_transform
		# La fila solo baja en el plato de la mesa, que está a escala 2.
		var badges := producto.get_node_or_null("PreparationBadges") as Node2D
		if badges != null:
			badges.position.y += 40.0 / producto.scale.y
	producto.use_reference_hitbox(slot.hitbox)
	slot.product = producto
	producto.tree_exited.connect(_on_producto_retirado.bind(slot), CONNECT_ONE_SHOT)
	encebollado_preparado.emit()
	return true


## Al descartar o despachar el plato, la mesa vuelve a aceptar ingredientes.
func _on_producto_retirado(slot: PlatingSlot) -> void:
	slot.product = null
	_actualizar_boton_limpiar()


func _actualizar_boton_limpiar() -> void:
	if is_instance_valid(clear_button):
		clear_button.disabled = guided_mode >= 0 or not _slots.any(func(slot: PlatingSlot) -> bool: return not slot.ingredients.is_empty() or is_instance_valid(slot.product))
