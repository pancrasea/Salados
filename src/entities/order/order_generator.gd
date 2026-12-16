class_name OrderGenerator extends Node

## Genera pedidos aleatorios (OrderData) para asignar a clientes recién
## creados. Usado por CustomerSpawner; también se puede invocar generate()
## manualmente desde cualquier script.

## Plato base de los pedidos compuestos (ej. encebollado).
@export var base_item: ItemData
## Ingredientes preparados sorteados con reposición para cada encebollado.
@export var prepared_ingredient_pool: Array[ItemData] = [
	preload("res://resources/items/cebolla_cortada.tres"),
	preload("res://resources/items/pescado_desmenuzado.tres"),
	preload("res://resources/items/yuca_desmenuzada.tres"),
]
@export_range(1, 6, 1) var prepared_ingredient_count: int = 3
## Productos que pueden pedirse solos, sin plato base ni extras.
@export var standalone_pool: Array[ItemData] = []
## Probabilidad de generar un pedido individual cuando hay productos configurados.
@export_range(0.0, 1.0, 0.05) var standalone_chance: float = 0.20
## Pool de agregados posibles para el encebollado.
@export var extras_pool: Array[ItemData] = []
## Probabilidad de sortear agregados para un plato base; 1 conserva la
## distribución original de 0 a max_extras.
@export_range(0.0, 1.0, 0.05) var extras_chance: float = 1.0
## Cantidad máxima de agregados por pedido.
@export_range(0, 5, 1) var max_extras: int = 3
## Cantidad mínima de agregados por pedido.
@export_range(0, 5, 1) var min_extras: int = 0
## El jugo puede acompañar a los toppings sin consumir este límite.
@export_range(0, 5, 1) var max_toppings: int = 3

## En Fácil, la tercera preferencia ocupa el 5 % si hay otras opciones válidas.
var easy_mode: bool = false
const EASY_THIRD_ORDER_CHANCE := 0.05


## Sortea entre las primeras preferencias del arquetipo y limita sus toppings
## al cupo del nivel. Duplica el recurso para no modificar la plantilla.
## Los arquetipos sin preferencias conservan el generador anterior como respaldo.
func generate_for_customer(customer_data: CustomerData, available_options: int, juice_weight: float = 1.0) -> OrderData:
	if customer_data != null and not customer_data.favorite_orders.is_empty():
		var count := mini(clampi(available_options, 1, 3), customer_data.favorite_orders.size())
		var choices: Array[OrderData] = []
		for index in count:
			if customer_data.favorite_orders[index] != null:
				choices.append(customer_data.favorite_orders[index])
		if easy_mode and count == 3 and choices.size() > 1 and customer_data.favorite_orders[2] != null:
			var third_choice: OrderData = choices.pop_back()
			if randf() < EASY_THIRD_ORDER_CHANCE:
				choices.clear()
				choices.append(third_choice)
		if not choices.is_empty():
			# Solo cambia el sorteo entre preferencias existentes del arquetipo.
			var total_weight := 0.0
			for choice in choices:
				total_weight += maxf(juice_weight, 1.0) if _has_juice(choice) else 1.0
			var roll := randf() * total_weight
			var chosen: OrderData = choices.back()
			for choice in choices:
				roll -= maxf(juice_weight, 1.0) if _has_juice(choice) else 1.0
				if roll < 0.0:
					chosen = choice
					break
			var order := chosen.duplicate(true) as OrderData
			# La primera preferencia siempre es el plato base sin jugo ni toppings.
			if chosen == customer_data.favorite_orders[0]:
				order.extras.clear()
			else:
				# La tercera preferencia conserva su jugo; el nivel limita los toppings.
				var allowed_extras: Array[ItemData] = []
				var toppings_added := 0
				for extra in order.extras:
					if extra == null:
						continue
					if extra.item_id == "jugo_naranja":
						allowed_extras.append(extra)
					elif toppings_added < max_toppings:
						allowed_extras.append(extra)
						toppings_added += 1
				order.extras = allowed_extras
			return order
	return generate()


## Reconoce jugo servido solo o como agregado de un plato favorito.
func _has_juice(order: OrderData) -> bool:
	if order.base != null and order.base.item_id == "jugo_naranja":
		return true
	for extra in order.extras:
		if extra != null and extra.item_id == "jugo_naranja":
			return true
	return false


## Devuelve un producto individual o el plato base con extras sin repetición.
## Si no hay pool de individuales, conserva el flujo anterior.
func generate() -> OrderData:
	var order := OrderData.new()
	if not standalone_pool.is_empty() and randf() < standalone_chance:
		order.base = standalone_pool.pick_random()
		return order
	order.base = base_item
	if base_item != null and base_item.item_id == "encebollado" and not prepared_ingredient_pool.is_empty():
		for index in prepared_ingredient_count:
			order.prepared_ingredients.append(prepared_ingredient_pool.pick_random())
	if extras_pool.is_empty() or max_extras <= 0:
		return order
	if extras_chance < 1.0 and randf() >= extras_chance:
		return order

	var pool := extras_pool.duplicate()
	pool.shuffle()
	var count := randi_range(mini(min_extras, max_extras), max_extras)
	var toppings_added := 0
	for index in mini(count, pool.size()):
		var extra: ItemData = pool[index]
		if extra == null:
			continue
		if extra.item_id != "jugo_naranja":
			if toppings_added >= max_toppings:
				continue
			toppings_added += 1
		order.extras.append(extra)
	return order
