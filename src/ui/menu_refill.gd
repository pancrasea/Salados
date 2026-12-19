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
@onready var _juice_label: Label = %JuiceStock


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Ambos controles de navegación emiten esta señal al cambiar de estación.
	GameManager.station_changed.connect(_on_station_changed)
	GameEvents.close_refill_menu.connect(hide)
	if GameManager.materia_prima != null:
		GameManager.materia_prima.inventario_actualizado.connect(_refresh_stock)
	_refresh_stock()
	# El jugo no vive en el inventario: sus cargas las lleva la estación trasera.
	var station := GameManager.get_station(GameManager.Side.BACK) as BackStation
	if station != null:
		station.juice_served.connect(_refresh_juice.unbind(1))
		station.refill_finished.connect(_refresh_juice)
	visibility_changed.connect(_refresh_juice)
	_refresh_juice()
	hide()


func _on_station_changed(_side: int) -> void:
	hide()
	
func _on_onion_button_pressed() -> void:
	_begin_refill(CEBOLLA)
func _on_yuca_button_pressed() -> void:
	_begin_refill(YUCA)
	
func _on_fish_button_pressed() -> void:
	_begin_refill(ALBACORA)
func _on_orange_button_pressed() -> void:
	_begin_refill()
	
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
		_show_stock(label, quantity, _ingredient_limit(item))


## Muestra las cargas que le quedan a la jarra de jugo.
func _refresh_juice() -> void:
	var station := GameManager.get_station(GameManager.Side.BACK) as BackStation
	if station != null:
		_show_stock(_juice_label, BackStation.MAX_JUGOS - station.jugos_producidos, BackStation.MAX_JUGOS)


## Formato común del contador; en rojo cuando se agota.
func _show_stock(label: Label, quantity: int, limit: int) -> void:
	label.text = "%d/%d" % [quantity, limit]
	label.modulate = Color("#ff5c5c") if quantity == 0 else Color.WHITE


## Cierra el menú al iniciar la reposición. Los relojes viven en las estaciones.
func _begin_refill(item: ItemData = null) -> void:
	var station := GameManager.get_station(GameManager.Side.BACK) as BackStation
	var quantity := _ingredient_limit(item) if item != null else 0
	if station == null or not station.try_start_refill(item, quantity):
		return
	GameEvents.call_refill_item.emit()
	hide()
