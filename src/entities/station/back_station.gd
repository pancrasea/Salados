class_name BackStation extends Station

## Milo puede volver a atender cuando termina el cooldown compartido.
signal refill_finished
## Informa el total de vasos listos en mesa tras servir uno.
signal juice_served(count_on_table: int)

@onready var jugo_spawn: Node2D = $JugoSpawn
@onready var jugo_slots: Array[Marker2D] = [
	$JugoSpawn/Slot1, $JugoSpawn/Slot2, $JugoSpawn/Slot3, $JugoSpawn/Slot4,
]
@onready var jugo_progress: ProgressBar = $JugoProgress
@onready var refill_progress: MinigamePieTimer = $RefillProgress
@onready var exprimidor: ExprimidorItem = $ExprimidorItem
@onready var _milo_timer_position: Vector2 = refill_progress.position
const PASOS_POR_JUGO: int = 50
const MAX_JUGOS: int = 3
const MAX_JUGOS_EN_MESA: int = 4
const JUICE_TUTORIAL_COUNT: int = 3
const REFILL_COOLDOWN_SECONDS: float = 5.0
const JUGO_SCENE := preload("res://src/entities/item/base_item.tscn")
const PIE_TIMER := preload("res://src/ui/MinigamePieTimer.tscn")
@onready var jugo_data : ItemData = preload("res://resources/items/jugo_naranja.tres")

var fruits_progress: Dictionary[BaseItem, int]
## Jugos producidos desde la última recarga de esta jarra.
var jugos_producidos: int = 0
var _refill_seconds_left: float = 0.0
var _refill_item: ItemData
var _refill_quantity: int = 0
var _ingredient_timer: MinigamePieTimer
## Cada índice ocupado apunta al vaso terminado; se libera al salir de la escena.
var _jugos_en_mesa: Dictionary = {}
## En el primer nivel solo se permite reponer ingredientes de cocina.
var juice_enabled: bool = true
## Durante la guía, el primer despacho debe hacerse con tres vasos juntos.
var juice_tutorial_active: bool = false


func _enter_tree() -> void:
	var manager := get_node_or_null("/root/GameManager")
	var level := manager.get("selected_level") as LevelConfig if manager != null else null
	juice_enabled = level == null or level.level_id != "level_1"
	if not juice_enabled:
		# El vasito se instancia en el _ready del spawner como hermano del nodo.
		($VasoSpawner as SpawnerIngredients).item_data = null

func _ready() -> void:
	GameEvents.exprimiendo_jugo.connect(_on_jugo_exprimiendo)
	($ZonaDespacho/DispatchZone as DispatchZone).use_click_dispatch(_ready_juices)
	jugo_progress.max_value = PASOS_POR_JUGO
	jugo_progress.value = PASOS_POR_JUGO
	exprimidor.actualizar_nivel(MAX_JUGOS - jugos_producidos)
	if not juice_enabled:
		exprimidor.hide()
		jugo_progress.hide()
		$ZonaDespacho.hide()

func _process(delta: float) -> void:
	if _refill_seconds_left <= 0.0:
		return
	_refill_seconds_left = maxf(_refill_seconds_left - delta, 0.0)
	refill_progress.set_progress(_refill_seconds_left, REFILL_COOLDOWN_SECONDS)
	if is_instance_valid(_ingredient_timer):
		_ingredient_timer.set_progress(_refill_seconds_left, REFILL_COOLDOWN_SECONDS)
	if _refill_seconds_left <= 0.0:
		refill_progress.hide()
		_clear_ingredient_timer()
		var item := _refill_item
		var quantity := _refill_quantity
		_refill_item = null
		_refill_quantity = 0
		if item != null:
			GameManager.refill_ing(item, quantity)
		else:
			refill_jugos()
		refill_finished.emit()

## Deja pendiente un ingrediente o la jarra (item nulo) hasta el regreso de Milo.
func try_start_refill(item: ItemData = null, quantity: int = 0) -> bool:
	if not can_refill() or (item == null and not juice_enabled):
		return false
	_refill_item = item
	_refill_quantity = quantity
	_refill_seconds_left = REFILL_COOLDOWN_SECONDS
	if item != null:
		refill_progress.position = _milo_timer_position
		_show_ingredient_timer(item)
	else:
		refill_progress.position = exprimidor.position
	refill_progress.set_progress(_refill_seconds_left, REFILL_COOLDOWN_SECONDS)
	refill_progress.show()
	return true


## El reloj sigue el centro del collider de la caja, sin recibir clics.
func _show_ingredient_timer(item: ItemData) -> void:
	var cutting := GameManager.get_station(GameManager.Side.LEFT) as CorteDesmenuce
	if not is_instance_valid(cutting):
		return
	var region := cutting.materia_prima_fuente.stock_region_for(item)
	if region == null:
		return
	_ingredient_timer = PIE_TIMER.instantiate() as MinigamePieTimer
	_ingredient_timer.radius = 17.0
	_ingredient_timer.z_index = 2
	region.add_child(_ingredient_timer)


func _clear_ingredient_timer() -> void:
	if is_instance_valid(_ingredient_timer):
		_ingredient_timer.hide()
		_ingredient_timer.queue_free()
	_ingredient_timer = null


func _exit_tree() -> void:
	_clear_ingredient_timer()

## Indica si ya terminó el cooldown compartido del menú de recarga.
func can_refill() -> bool:
	return not juice_tutorial_active and _refill_seconds_left <= 0.0

## Repone las tres cargas y habilita de nuevo el exprimidor. También descarta
## cualquier progreso parcial de una fruta anterior a la recarga.
func refill_jugos() -> void:
	if not juice_enabled:
		return
	jugos_producidos = 0
	fruits_progress.clear()
	jugo_progress.value = PASOS_POR_JUGO
	exprimidor.actualizar_nivel(MAX_JUGOS)

func _on_jugo_exprimiendo(item: BaseItem) -> void:
	if not juice_enabled or exprimidor.disabled or not is_instance_valid(item) or item.is_queued_for_deletion():
		return
	if _primer_slot_libre() < 0:
		_parpadear_vaso_bloqueado(item)
		return
	if item not in fruits_progress.keys():
		fruits_progress[item] = PASOS_POR_JUGO
	# Suena al iniciar el llenado del vaso, no al aparecer el jugo terminado.
	if jugo_progress.value >= jugo_progress.max_value:
		AudioManager.play_sound(AudioManager.SFX.Exprimir_Limon)
	fruits_progress[item]-= 1
	jugo_progress.value-= 1.0
	
	if fruits_progress[item] == 0:
		fruits_progress.erase(item)
		item.queue_free()
		print("EXPRIMIDA POR COMPLETO")
	
	if jugo_progress.value == 0.0:
		var slot_index := _primer_slot_libre()
		var jugo := JUGO_SCENE.instantiate() as BaseItem
		jugo.data = jugo_data
		jugo.drag_enabled = false
		# Iguala la altura del vaso vacío con una escala uniforme para conservar la silueta.
		var empty_sprite := item.sprite_2d
		var empty_height := empty_sprite.texture.get_height() * absf(empty_sprite.scale.y * item.scale.y)
		jugo.scale = Vector2.ONE * (empty_height / jugo_data.icon.get_height())
		add_child(jugo)
		var collider := jugo.get_node("Area2D/CollisionShape2D") as CollisionShape2D
		var shape := RectangleShape2D.new()
		shape.size = jugo_data.icon.get_size() * 1.1
		collider.shape = shape
		jugo.global_position = jugo_slots[slot_index].global_position
		_jugos_en_mesa[slot_index] = jugo
		jugo.tree_exited.connect(_on_jugo_sale_de_mesa.bind(slot_index, jugo))
		jugos_producidos += 1
		# La jarra actualiza el sprite y se deshabilita al llegar a cero.
		exprimidor.actualizar_nivel(MAX_JUGOS - jugos_producidos)
		if jugos_producidos < MAX_JUGOS:
			jugo_progress.value = PASOS_POR_JUGO
		print("JUGO LISTO")
		var sprite_index: int = MAX_JUGOS - jugos_producidos
		print("Jugos restantes en la jarra: %d" % (sprite_index))
		juice_served.emit(_jugos_en_mesa.size())


## Despacha los vasos en el orden de los espacios, sin incluir el vaso vacío.
func _ready_juices() -> Array[BaseItem]:
	var items: Array[BaseItem] = []
	for index in jugo_slots.size():
		var juice := _jugos_en_mesa.get(index) as BaseItem
		if is_instance_valid(juice) and not juice.is_queued_for_deletion():
			items.append(juice)
	if juice_tutorial_active and items.size() < JUICE_TUTORIAL_COUNT:
		items.clear()
	return items


## Cada vaso terminado ocupa su espacio hasta que sale de la mesa.
func _primer_slot_libre() -> int:
	for index in mini(MAX_JUGOS_EN_MESA, jugo_slots.size()):
		if not _jugos_en_mesa.has(index):
			return index
	return -1


func _on_jugo_sale_de_mesa(slot_index: int, jugo: BaseItem) -> void:
	if _jugos_en_mesa.get(slot_index) == jugo:
		_jugos_en_mesa.erase(slot_index)


## Advierte sobre la mesa llena sin gastar la carga ni el progreso del vaso.
func _parpadear_vaso_bloqueado(item: BaseItem) -> void:
	if item.has_meta("jugo_mesa_flash"):
		return
	item.set_meta("jugo_mesa_flash", true)
	var original := item.modulate
	var tween := item.create_tween().set_loops(2)
	tween.tween_property(item, "modulate", Color(1.0, 0.3, 0.3, original.a), 0.12)
	tween.tween_property(item, "modulate", original, 0.12)
	tween.finished.connect(func() -> void:
		if is_instance_valid(item):
			item.remove_meta("jugo_mesa_flash")
	)
