extends Node
class_name Inventario

## Inventario genérico de unidades de `ItemData`, con clave por `item_id`
## (fallback `resource_path`). Maneja una cantidad disponible por ítem y,
## opcionalmente, un **cupo diario** que se repone con `reset_dia()`.
##
## Usos actuales:
## - `GameManager.materia_prima`: materia prima de la Sección 2, con cupo diario
##   (configurado desde `RunBalance.stock_limits`).
## - `AlmacenPreparados`: ingredientes preparados de la Sección 3, con cupo
##   `max_por_item` para no acumular más de lo que la fuente puede mostrar.
##
## La señal `inventario_actualizado` avisa a las fuentes (`FoodSpawner`) para
## que muestren u oculten un ingrediente según haya stock.
signal inventario_actualizado(item: ItemData, cantidad: int)

## clave -> int (cupo diario). Solo se guardan los ítems con límite.
var _limites: Dictionary = {}
## clave -> unidades iniciales al comenzar el día.
var _iniciales: Dictionary = {}
## clave -> ItemData, para poder emitir la señal sin depender del llamador.
var _items: Dictionary = {}
## clave -> int (unidades disponibles ahora).
var _cantidades: Dictionary = {}
## Cupo máximo por ítem (0 = sin límite). `agregar` recorta a este valor y no
## supera el cupo; lo usa `AlmacenPreparados` para acotar los preparados.
var max_por_item: int = 0


## Los inventarios especializados pueden dar cupos distintos por ingrediente.
func cupo_de(_item: ItemData) -> int:
	return max_por_item


## Define cupo y stock inicial. `inicial = -1` inicia lleno; `limite <= 0`
## quita el cupo del ítem.
func configurar_limite(item: ItemData, limite: int, inicial: int = -1) -> void:
	var clave := _clave_de(item)
	if clave == "":
		return
	_items[clave] = item
	if limite > 0:
		_limites[clave] = limite
		_iniciales[clave] = clampi(inicial if inicial >= 0 else limite, 0, limite)
	else:
		_limites.erase(clave)
		_iniciales.erase(clave)


## Limpia la configuración del nivel anterior antes de aplicar nuevos cupos.
func limpiar_limites() -> void:
	_limites.clear()
	_iniciales.clear()
	_cantidades.clear()
	_items.clear()
	inventario_actualizado.emit(null, 0)


## Registra unidades disponibles. Devuelve la cantidad resultante. Si
## `max_por_item` está definido, no supera ese cupo (y no emite aviso si ya
## estaba lleno).
func agregar(item: ItemData, cantidad: int = 1) -> int:
	var clave := _clave_de(item)
	if clave == "" or cantidad <= 0:
		push_warning("Inventario: ItemData sin item_id ni resource_path, o cantidad no positiva.")
		return 0
	_items[clave] = item
	var actual: int = int(_cantidades.get(clave, 0))
	var total: int = actual + cantidad
	var cupo := cupo_de(item)
	if cupo > 0:
		total = mini(total, cupo)
	if total == actual:
		return actual
	_cantidades[clave] = total
	inventario_actualizado.emit(item, total)
	return total


## True si se pueden añadir `cantidad` unidades del ítem sin superar el cupo
## máximo por ítem (si `max_por_item` es 0, siempre hay espacio).
func hay_espacio(item: ItemData, cantidad: int = 1) -> bool:
	var cupo := cupo_de(item)
	if cupo <= 0:
		return true
	return cantidad_de(item) + cantidad <= cupo


## Consume `cantidad` unidades. Devuelve true solo si había stock suficiente
## (en cuyo caso descuenta; si no, deja el inventario intacto).
func consumir(item: ItemData, cantidad: int = 1) -> bool:
	var clave := _clave_de(item)
	if clave == "" or cantidad <= 0:
		return false
	var disponible: int = int(_cantidades.get(clave, 0))
	if disponible < cantidad:
		return false
	disponible -= cantidad
	_items[clave] = item
	if disponible > 0:
		_cantidades[clave] = disponible
	else:
		_cantidades.erase(clave)
	inventario_actualizado.emit(item, disponible)
	return true


func cantidad_de(item: ItemData) -> int:
	var clave := _clave_de(item)
	if clave == "":
		return 0
	return int(_cantidades.get(clave, 0))


func tiene_stock(item: ItemData) -> bool:
	return cantidad_de(item) > 0


func total() -> int:
	var suma: int = 0
	for valor in _cantidades.values():
		suma += int(valor)
	return suma


## Rellena cada ítem configurado hasta su cupo diario y emite un aviso por ítem.
func reset_dia() -> void:
	_cantidades.clear()
	for clave in _limites:
		_cantidades[clave] = int(_iniciales.get(clave, _limites[clave]))
		inventario_actualizado.emit(_items.get(clave), int(_cantidades[clave]))


## Restaura exactamente una cantidad guardada, incluso cuando es cero.
func establecer_cantidad(item: ItemData, cantidad: int) -> void:
	var clave := _clave_de(item)
	if clave == "":
		return
	_items[clave] = item
	var total := maxi(cantidad, 0)
	var cupo := cupo_de(item)
	if cupo > 0:
		total = mini(total, cupo)
	if total == 0:
		_cantidades.erase(clave)
	else:
		_cantidades[clave] = total
	inventario_actualizado.emit(item, total)


## Vacía todo el inventario (p. ej. los preparados al empezar un día).
func reset() -> void:
	_cantidades.clear()
	inventario_actualizado.emit(null, 0)


func _clave_de(item: ItemData) -> String:
	if item == null:
		return ""
	if item.item_id != "":
		return item.item_id
	return item.resource_path
