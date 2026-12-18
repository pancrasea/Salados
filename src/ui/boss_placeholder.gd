extends Node2D

## El encuentro termina por victoria, HP agotado o cancelación desde pausa.
enum Outcome { CANCELLED, DEFEAT, VICTORY }
signal finished(outcome: int)

const CUSTOMER_SCENE := preload("res://src/entities/customer/customer.tscn")
const BOSS_MINIGAME_SCENE := preload("res://src/ui/MinigameBoss.tscn")
const DISH: ItemData = preload("res://resources/items/encebollado.tres")
const FISH: ItemData = preload("res://resources/items/pescado_desmenuzado.tres")
const ONION: ItemData = preload("res://resources/items/cebolla_cortada.tres")
const YUCA: ItemData = preload("res://resources/items/yuca_desmenuzada.tres")
## El ají usa el identificador histórico maiz_tostado del juego.
const CHILI: ItemData = preload("res://resources/items/maiz_tostado.tres")
const DESIGN_SIZE := Vector2(1920, 1080)
const CUSTOMER_COUNT := 3
const BOSS_MAX_LIVES := 4
const BOSS_TIMEOUT_DAMAGE := 3

var level_config: LevelConfig
var _customers: Array[CustomerBase] = []
var _customer_pool: Array[CustomerData] = []
var _minigame: MinigameDemo
var _finishing := false
var _resume_level_music := false
var _boss_lives := BOSS_MAX_LIVES
var _player_hp := 10
@onready var _customer_line: CustomerSpawner = $MainStation/CustomerSpawner
@onready var _plate_slots: Node2D = $PlateSlots
@onready var _plate_zone: DraggableZone = $MainStation/DraggableZone


func _ready() -> void:
	# Permite ejecutar esta escena directamente desde el editor para ajustarla.
	if level_config == null:
		level_config = load("res://resources/config/levels/level_5.tres") as LevelConfig
	_player_hp = maxi(level_config.max_mistakes - GameManager.sanity_damage, 0)
	get_viewport().size_changed.connect(_fit_viewport)
	_fit_viewport()
	if level_config.front_background != null:
		($MainStation/Fondo as TextureRect).texture = level_config.front_background
	_customer_pool = level_config.customer_pool.duplicate()
	for index in CUSTOMER_COUNT:
		_spawn_customer(false)
	for marker in _plate_slots.get_children():
		_plate_zone.custom_slot_positions.append(_plate_zone.to_local((marker as Marker2D).global_position))
	_plate_zone.slot_released.connect(_restock_plate)
	for index in _plate_slots.get_child_count():
		_spawn_plate(index)


func _fit_viewport() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var fit := minf(viewport_size.x / DESIGN_SIZE.x, viewport_size.y / DESIGN_SIZE.y)
	scale = Vector2.ONE * fit
	position = (viewport_size - DESIGN_SIZE * fit) * 0.5


func _make_order() -> OrderData:
	var order := OrderData.new()
	order.base = DISH
	order.prepared_ingredients = [FISH, ONION, YUCA]
	order.extras = [CHILI]
	return order


func _spawn_customer(animate: bool = true) -> void:
	if _finishing or not is_inside_tree() or _customers.size() >= CUSTOMER_COUNT:
		return
	var customer := CUSTOMER_SCENE.instantiate() as CustomerBase
	customer.customer_data = _customer_pool.pick_random()
	customer.order = _make_order()
	customer.scale = Vector2.ONE * 0.8
	var destination := Vector2(_customers.size() * _customer_line.customer_spacing, 0)
	customer.position = destination + Vector2(750, 0) if animate else destination
	_customer_line.add_child(customer)
	# No se contabilizan paciencia, dinero ni errores de la jornada ya liquidada.
	customer.set_process(false)
	customer.world_card.get_node("VBox/PriceLabel").hide()
	customer.world_card.get_node("VBox/PatienceBar").hide()
	_customers.append(customer)
	customer.served.connect(_on_customer_served)
	if animate:
		var entry := customer.create_tween()
		entry.tween_property(customer, "position", destination, 0.35)


func _spawn_plate(index: int) -> void:
	if _finishing or not is_inside_tree():
		return
	var order := _make_order()
	var plate := DISH.duplicate() as ItemData
	plate.preparation_ingredients = order.prepared_ingredients.duplicate()
	_plate_zone.receive(plate, order.extras, index)


## La salida de un plato repone inmediatamente su propio espacio, sin timer.
func _restock_plate(index: int) -> void:
	if not _finishing:
		_spawn_plate.call_deferred(index)


## El tercer puesto, contado de izquierda a derecha, activa siempre el combate.
func _on_customer_served(customer: CustomerBase) -> void:
	var index := _customers.find(customer)
	if index < 0:
		return
	AudioManager.play_sound(AudioManager.SFX.CORRECT_ORDER)
	customer.queue_free()
	_customers.remove_at(index)
	for row_index in _customers.size():
		_customers[row_index].position = Vector2(row_index * _customer_line.customer_spacing, 0)
	_spawn_customer.call_deferred()
	if index == CUSTOMER_COUNT - 1 and not is_instance_valid(_minigame):
		_open_boss_minigame.call_deferred()


## La música del combate comienza cuando se abre el minijuego, sin solapar la jornada.
func _open_boss_minigame() -> void:
	if _finishing or is_instance_valid(_minigame):
		return
	_customer_line.process_mode = Node.PROCESS_MODE_DISABLED
	_plate_zone.process_mode = Node.PROCESS_MODE_DISABLED
	_minigame = BOSS_MINIGAME_SCENE.instantiate() as MinigameDemo
	_minigame.level_config = level_config
	_minigame.set("boss_lives", _boss_lives)
	_minigame.finished.connect(_on_minigame_finished)
	add_child(_minigame)
	if level_config.boss_music != null:
		_resume_level_music = AudioManager.play_boss_music(level_config.boss_music, level_config.boss_music_volume_db)


## Un impacto quita una vida del jefe; dejarlo llegar cuesta tres HP al jugador.
func _on_minigame_finished(hit: bool) -> void:
	AudioManager.pause_boss_music()
	_minigame.hide()
	_minigame.queue_free()
	_minigame = null
	if _resume_level_music:
		AudioManager.resume_music()
		_resume_level_music = false
	if hit:
		_boss_lives -= 1
	else:
		AudioManager.play_sound(AudioManager.SFX.HIT)
		_player_hp = maxi(_player_hp - BOSS_TIMEOUT_DAMAGE, 0)
		GameManager.record_boss_damage(BOSS_TIMEOUT_DAMAGE)
	if _boss_lives <= 0:
		_finishing = true
		AudioManager.play_sound(AudioManager.SFX.MINIGAME_WIN)
		finished.emit(Outcome.VICTORY)
		return
	if _player_hp <= 0:
		_finishing = true
		finished.emit(Outcome.DEFEAT)
		return
	# El siguiente intento conserva las vidas de ambos contendientes.
	_customer_line.process_mode = Node.PROCESS_MODE_INHERIT
	_plate_zone.process_mode = Node.PROCESS_MODE_INHERIT


## La pausa está disponible durante la estación, no durante el minijuego.
func is_minigame_active() -> bool:
	return is_instance_valid(_minigame)


## Interrumpe la fase al volver al menú o reiniciar desde la pausa.
func cancel() -> void:
	if _finishing:
		return
	_finishing = true
	finished.emit(Outcome.CANCELLED)
