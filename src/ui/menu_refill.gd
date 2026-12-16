extends Control
class_name RefillMenu

const CEBOLLA: ItemData = preload("res://resources/items/item_cebolla_colorada.tres")
const YUCA: ItemData = preload("res://resources/items/item_yuca.tres")
const ALBACORA: ItemData = preload("res://resources/items/item_albacora.tres")

@onready var _stock_labels: Dictionary[ItemData, Label] = {
	CEBOLLA: %OnionStock,
	YUCA: %YucaStock,
	ALBACORA: %FishStock,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Ambos controles de navegación emiten esta señal al cambiar de estación.
	GameManager.station_changed.connect(_on_station_changed)
	GameEvents.close_refill_menu.connect(hide)
	if GameManager.materia_prima != null:
		GameManager.materia_prima.inventario_actualizado.connect(_refresh_stock)
	_refresh_stock()
	hide()


func _on_station_changed(_side: int) -> void:
	hide()
	
func _on_onion_button_pressed() -> void:
	if _begin_refill() == null:
		return
	GameEvents.call_refill_item.emit()
	_refill_ingredient(CEBOLLA)
	hide()
func _on_yuca_button_pressed() -> void:
	if _begin_refill() == null:
		return
	GameEvents.call_refill_item.emit()
	_refill_ingredient(YUCA)
	hide()
	
func _on_fish_button_pressed() -> void:
	if _begin_refill() == null:
		return
	GameEvents.call_refill_item.emit()
	_refill_ingredient(ALBACORA)
	hide()
func _on_orange_button_pressed() -> void:
	var estacion := _begin_refill()
	if estacion == null:
		return
	GameEvents.call_refill_item.emit()
	estacion.refill_jugos()
	hide()
	
func _on_close_button_pressed() -> void:
	hide()


## Mantiene el máximo mostrado en el contador igual al máximo de reposición.
func _ingredient_limit(item: ItemData) -> int:
	var limit := GameManager.balance.limite_de(item) if GameManager.balance != null else 0
	return limit if limit > 0 else 8


## Lee el inventario también al cambiar de nivel o restablecer un intento.
func _refresh_stock(_item: ItemData = null, _quantity: int = 0) -> void:
	var inventory := GameManager.materia_prima
	for item in _stock_labels:
		var label := _stock_labels[item]
		var quantity := inventory.cantidad_de(item) if inventory != null else 0
		label.text = "%d/%d" % [quantity, _ingredient_limit(item)]
		label.modulate = Color("#ff5c5c") if quantity == 0 else Color.WHITE


func _refill_ingredient(item: ItemData) -> void:
	GameManager.refill_ing(item, _ingredient_limit(item))

## Comparte el mismo cooldown entre ingredientes y jarra; null si aún espera.
func _begin_refill() -> BackStation:
	var estacion := GameManager.get_station(GameManager.Side.BACK) as BackStation
	if estacion == null or not estacion.try_start_refill():
		return null
	return estacion
