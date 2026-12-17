class_name OrderData extends Resource

## Un pedido concreto de un cliente: plato base + agregados opcionales.
## La identidad del pedido es su clave canónica (ver key()), no la referencia.
##
## Modelo de contenidos: la clave identifica el CONJUNTO de alimentos del
## plato armado. La zona de espera calcula su clave con key_of_contents().

## Plato base que debe estar en la entrega (ej. encebollado).
@export var base: ItemData
## Agregados que el cliente espera (chifle, limón, maíz tostado o jugo).
## El orden dentro de este array es irrelevante para la comparación.
@export var extras: Array[ItemData] = []
## Tres ingredientes preparados del encebollado; puede repetirse un tipo.
@export var prepared_ingredients: Array[ItemData] = []


## Clave canónica de este pedido; se compara contra ItemData.recipe_key
## del plato armado.
func key() -> String:
	var contents: Array[ItemData] = []
	if base != null:
		contents.append(base)
	contents.append_array(extras)
	return key_of_contents(contents)


## Devuelve true cuando un solo envío completa el pedido.
func matches(item: ItemData) -> bool:
	var delivered := matching_delivery(item)
	return not delivered.is_empty() and delivered.size() == key().split(",", false).size()


## Valida el envío entero contra lo pendiente. Un combo con un agregado
## equivocado o repetido se rechaza completo, sin consumir parte del pedido.
func matching_delivery(item: ItemData, received: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	if item == null:
		return PackedStringArray()
	var pending := key().split(",", false)
	var delivery_key := item.recipe_key if item.recipe_key != "" else _id_for(item)
	var delivered := delivery_key.split(",", false)
	for id in delivered:
		if id not in pending or id in received:
			return PackedStringArray()
		pending.remove_at(pending.find(id))
	if "encebollado" in delivered:
		var correct_preparation := same_prepared_ingredients(item.preparation_ingredients, prepared_ingredients) \
			if not item.preparation_ingredients.is_empty() else item.preparation_key == prepared_key()
		if not correct_preparation:
			return PackedStringArray()
	return delivered


## Identidad del relleno, con repeticiones conservadas y orden irrelevante.
func prepared_key() -> String:
	return key_of_prepared(prepared_ingredients)


static func key_of_prepared(items: Array[ItemData]) -> String:
	var ids: Array[String] = []
	for ingredient in items:
		if ingredient != null:
			ids.append(_id_for(ingredient))
	ids.sort()
	return ",".join(ids)


## Compara multiconjuntos: el orden no cuenta, pero sí las repeticiones.
static func same_prepared_ingredients(a: Array[ItemData], b: Array[ItemData]) -> bool:
	if a.size() != b.size():
		return false
	var counts: Dictionary = {}
	for ingredient in a:
		if ingredient == null:
			return false
		var id := _id_for(ingredient)
		counts[id] = int(counts.get(id, 0)) + 1
	for ingredient in b:
		if ingredient == null:
			return false
		var id := _id_for(ingredient)
		var remaining := int(counts.get(id, 0)) - 1
		if remaining < 0:
			return false
		counts[id] = remaining
	for remaining in counts.values():
		if int(remaining) != 0:
			return false
	return true


## Orden visual fijo para que la cartita y el plato muestren igual combinación.
static func sorted_prepared_ingredients(items: Array[ItemData]) -> Array[ItemData]:
	var sorted := items.duplicate()
	sorted.sort_custom(func(a: ItemData, b: ItemData) -> bool:
		return _id_for(a) < _id_for(b)
	)
	return sorted


## Suma el plato base y sus extras. Un valor negativo usa el precio del recurso.
func price(base_price_override: int = -1) -> int:
	var total: int = 0
	if base != null:
		total += base_price_override if base_price_override >= 0 else base.price
	for extra in extras:
		if extra != null:
			total += extra.price
	return total


## Clave canónica de un conjunto de alimentos: ids únicos ordenados
## unidos por coma. El orden de agregado y las repeticiones no alteran la
## clave; [encebollado, pan, limón] y [limón, encebollado, pan] son el
## mismo plato. Se usa tanto para el pedido (base + extras) como para el
## contenido actual del plato armado.
static func key_of_contents(items: Array[ItemData]) -> String:
	var ids: Array[String] = []
	for item in items:
		if item == null:
			continue
		var id := _id_for(item)
		if id != "" and not ids.has(id):
			ids.append(id)
	ids.sort()
	return ",".join(ids)


## Comodín para construir la clave de un pedido base + extras sin crear
## el array a mano (delega en key_of_contents).
static func key_for(p_base: ItemData, p_extras: Array[ItemData]) -> String:
	var contents: Array[ItemData] = []
	if p_base != null:
		contents.append(p_base)
	contents.append_array(p_extras)
	return key_of_contents(contents)


## Identificador estable de un ítem. Se prefiere item_id porque resource_path
## se pierde al duplicar recursos en runtime (el plato armado duplica su ItemData).
static func _id_for(item: ItemData) -> String:
	if item.item_id != "":
		return item.item_id
	if item.resource_path != "":
		return item.resource_path
	return item.name
