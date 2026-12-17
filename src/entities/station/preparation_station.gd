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

var _ingredientes: Array[ItemData] = []
var _producto_actual: BaseItem = null

@onready var ingredientes_en_mesa: Node2D = $IngredientesEnMesa
@onready var clear_button: Button = $ClearButton


func _ready() -> void:
	clear_button.pressed.connect(_on_clear_button_pressed)
	clear_button.disabled = true
	var bell := get_node_or_null("ZonaDespacho/DispatchZone") as DispatchZone
	if bell != null:
		bell.use_click_dispatch(_ready_plates)
	if result_reference != null:
		result_reference.hide()


func _ready_plates() -> Array[BaseItem]:
	var items: Array[BaseItem] = []
	if is_instance_valid(_producto_actual) and not _producto_actual.is_queued_for_deletion():
		items.append(_producto_actual)
	return items


## Descarta lo que quedó en la mesa, incluido el plato listo, sin devolver stock.
func _on_clear_button_pressed() -> void:
	if is_instance_valid(_producto_actual):
		_producto_actual.queue_free()
	_ingredientes.clear()
	_dibujar_ingredientes()

## BaseItem consulta esto para indicar si el drop en la mesa será aceptado.
func can_receive_ingredient(item: ItemData) -> bool:
	if item == null or recipe == null or recipe.final_product == null:
		return false
	if guided_mode >= 0:
		if guided_mode == 1:
			if _is_liquid(item):
				return false
			for ingredient in _ingredientes:
				if _misma_identidad(ingredient, item):
					return false
		elif guided_mode == 2:
			if not _is_liquid(item):
				return false
		else:
			return false
	if is_instance_valid(_producto_actual):
		return false
	if _is_liquid(item):
		for ingrediente in _ingredientes:
			if _is_liquid(ingrediente):
				return false
		return true
	if _prepared_on_table().size() >= _prepared_count():
		return false
	for allowed in _prepared_pool():
		if _misma_identidad(allowed, item):
			return true
	return false

## Consume un ingrediente válido por clic o drop; completa con sopa y tres
## preparados, incluso si se repite un mismo tipo.
func recibir_ingrediente(item: ItemData) -> bool:
	if not can_receive_ingredient(item):
		return false
	_ingredientes.append(item)
	if _has_liquid() and _prepared_on_table().size() == _prepared_count():
		if not _crear_encebollado():
			_ingredientes.pop_back()
			return false
		_ingredientes.clear()
	AudioManager.play_sound(AudioManager.SFX.PICKUP)
	_dibujar_ingredientes()
	ingredient_added.emit(item)
	return true


func _is_liquid(item: ItemData) -> bool:
	return item != null and item.item_id == "liquido_sopa"


func _has_liquid() -> bool:
	for ingredient in _ingredientes:
		if _is_liquid(ingredient):
			return true
	return false


func _prepared_on_table() -> Array[ItemData]:
	var prepared: Array[ItemData] = []
	for ingredient in _ingredientes:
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
func _dibujar_ingredientes() -> void:
	_actualizar_boton_limpiar()
	for hijo in ingredientes_en_mesa.get_children():
		ingredientes_en_mesa.remove_child(hijo)
		hijo.queue_free()
	var cantidad := _ingredientes.size()
	for indice in range(cantidad):
		var textura := _ingredientes[indice].icon
		if textura == null:
			continue
		var icono := Sprite2D.new()
		icono.texture = textura
		icono.scale = Vector2.ONE * (90.0 / maxf(textura.get_size().x, textura.get_size().y))
		icono.position = Vector2((indice - (cantidad - 1) * 0.5) * 110.0, 0.0)
		ingredientes_en_mesa.add_child(icono)

func _crear_encebollado() -> bool:
	if result_scene == null:
		return false
	var producto := result_scene.instantiate() as BaseItem
	if producto == null:
		push_error("PreparationStation.result_scene debe heredar de BaseItem.")
		return false
	producto.data = recipe.final_product.duplicate() as ItemData
	producto.drag_enabled = false
	producto.data.preparation_ingredients = _prepared_on_table()
	producto.data.preparation_key = OrderData.key_of_prepared(producto.data.preparation_ingredients)
	producto.position = ingredientes_en_mesa.position
	if result_reference != null:
		producto.position = to_local(result_reference.global_position)
	# Agranda solo el resultado de esta mesa, incluido su área para arrastrarlo.
	producto.scale = Vector2.ONE * 2.0
	add_child(producto)
	if result_reference != null and producto.sprite_2d != null:
		producto.sprite_2d.global_transform = result_reference.global_transform
		# La fila solo baja en el plato de la mesa, que está a escala 2.
		var badges := producto.get_node_or_null("PreparationBadges") as Node2D
		if badges != null:
			badges.position.y += 40.0 / producto.scale.y
	producto.use_reference_hitbox(result_hitbox)
	_producto_actual = producto
	producto.tree_exited.connect(_on_producto_retirado, CONNECT_ONE_SHOT)
	encebollado_preparado.emit()
	return true


## Al descartar o despachar el plato, la mesa vuelve a aceptar ingredientes.
func _on_producto_retirado() -> void:
	_producto_actual = null
	_actualizar_boton_limpiar()


func _actualizar_boton_limpiar() -> void:
	if is_instance_valid(clear_button):
		clear_button.disabled = guided_mode >= 0 or (_ingredientes.is_empty() and not is_instance_valid(_producto_actual))
