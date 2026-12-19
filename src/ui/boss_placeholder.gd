extends Node2D

## El encuentro termina por victoria, HP agotado o cancelación desde pausa.
enum Outcome { CANCELLED, DEFEAT, VICTORY }
signal finished(outcome: int)
## Avisa al controlador de la partida cuando el mono sustituye a una pasajera.
signal monkey_revealed()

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
const TRAIN_TRAVEL_SECONDS := 1.0
## La salida acelera suavemente y dura más al bajar la velocidad al 75 %.
const TRAIN_DEPARTURE_SPEED := 0.75
const TRAIN_WAIT_SECONDS := 1.0
const TRAIN_RETURN_SECONDS := 2.0
const MONKEY_MACUMBA := preload("res://assets/sprites/environment/mono_macumba.png")
const MONKEY_CRYING := preload("res://assets/sprites/environment/mono_incobrado.png")

var level_config: LevelConfig
var _customers: Array[CustomerBase] = []
var _customer_pool: Array[CustomerData] = []
var _minigame: MinigameDemo
## Milo da el aviso del gusanito una vez por pelea, no en cada intento.
var _intro_shown := false
var _finishing := false
var _resume_level_music := false
var _boss_lives := BOSS_MAX_LIVES
var _player_hp := 10
var _train_tween: Tween
var _monkey: CustomerBase
var _monkey_trigger_seat := -1
@onready var _train: Node2D = $Train
@onready var _passengers: Node2D = $Train/Passengers
@onready var _train_stop_x: float = _train.position.x
@onready var _seats: Array[Marker2D] = [$Train/Seat1, $Train/Seat2, $Train/Seat3]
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
	_customers.resize(CUSTOMER_COUNT)
	_start_train_pass()
	for marker in _plate_slots.get_children():
		_plate_zone.custom_slot_positions.append(_plate_zone.to_local((marker as Marker2D).global_position))
	_plate_zone.slot_released.connect(_restock_plate)
	# La mesa permanece delante del tren ampliado, como en la estación normal.
	$MainStation/CarretaAsset.z_index = 2
	for pile in [$MainStation/Aji, $MainStation/Aji2, $MainStation/Aji3, $MainStation/Limon, $MainStation/Chifle]:
		pile.z_index = 3
	_plate_zone.z_index = 3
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


## Cada viaje conserva los tres puestos del vagón aunque se entregue un pedido.
func _start_train_pass() -> void:
	if _finishing or not is_inside_tree():
		return
	if is_instance_valid(_monkey) and _monkey.state == CustomerBase.State.SERVED:
		# El pasajero se elimina junto con los demás atendidos al renovar la fila.
		_monkey = null
	if not is_instance_valid(_monkey):
		_monkey_trigger_seat = randi_range(0, CUSTOMER_COUNT - 1)
	for index in CUSTOMER_COUNT:
		# Las niñas atendidas conservan su sonrisa hasta terminar la vuelta.
		if is_instance_valid(_customers[index]) and _customers[index].state == CustomerBase.State.SERVED:
			_customers[index].queue_free()
			_customers[index] = null
		if not is_instance_valid(_customers[index]):
			_spawn_customer(index)
	_train.position.x = DESIGN_SIZE.x + 30.0
	_train_tween = create_tween()
	_train_tween.tween_property(_train, "position:x", _train_stop_x, TRAIN_TRAVEL_SECONDS)
	_train_tween.tween_interval(TRAIN_WAIT_SECONDS)
	var train_body := $Train/Body as Sprite2D
	var train_width := train_body.texture.get_width() * train_body.scale.x * _train.scale.x
	_train_tween.tween_property(_train, "position:x", -train_width - 30.0, TRAIN_TRAVEL_SECONDS / TRAIN_DEPARTURE_SPEED).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_train_tween.tween_interval(TRAIN_RETURN_SECONDS)
	_train_tween.tween_callback(_start_train_pass)


func _spawn_customer(index: int) -> void:
	var customer := CUSTOMER_SCENE.instantiate() as CustomerBase
	var archetype := _customer_pool.pick_random() as CustomerData
	var passenger := archetype.duplicate() as CustomerData
	if passenger.texture_alt != null:
		passenger.texture = passenger.texture_alt
	# Guardar la apariencia normal para mostrarla al completar el pedido.
	passenger.texture_alt = archetype.texture
	passenger.skin_variants = []
	passenger.scale = Vector2.ONE * 0.29
	passenger.visual_offset = Vector2(0, 30)
	customer.customer_data = passenger
	customer.order = _make_order()
	customer.scale = Vector2.ONE * 0.7
	customer.position = _seats[index].position
	_passengers.add_child(customer)
	# No se contabilizan paciencia, dinero ni errores de la jornada ya liquidada.
	customer.set_process(false)
	customer.world_card.get_node("VBox/PriceLabel").hide()
	customer.world_card.get_node("VBox/PatienceBar").hide()
	# El tamaño del pedido se conserva mientras el pasajero y el vagón crecen juntos.
	customer.world_card.scale = Vector2.ONE / _train.scale.x
	customer.world_card.position.y = -170.0
	_center_passenger_card.call_deferred(customer)
	_customers[index] = customer
	customer.served.connect(_on_customer_served)


func _center_passenger_card(customer: CustomerBase) -> void:
	if is_instance_valid(customer) and is_instance_valid(customer.world_card):
		customer.world_card.position.x = -customer.world_card.size.x * customer.world_card.scale.x * 0.5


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


## Un puesto aleatorio revela al mono; las niñas atendidas siguen en el vagón.
func _on_customer_served(customer: CustomerBase) -> void:
	var index := _customers.find(customer)
	if index < 0:
		return
	AudioManager.play_sound(AudioManager.SFX.CORRECT_ORDER)
	(customer.get_node("Visual") as Sprite2D).texture = customer.customer_data.texture_alt
	customer.world_card.hide()
	customer.selection_area.set_deferred("monitorable", false)
	if index == _monkey_trigger_seat and not is_instance_valid(_monkey):
		_spawn_monkey.call_deferred(index, customer)


## El mono sustituye a la niña en su vagón y viaja con los demás pasajeros.
func _spawn_monkey(index: int, customer: CustomerBase) -> void:
	if _finishing or is_instance_valid(_monkey) or not is_instance_valid(customer) or _customers[index] != customer:
		return
	_monkey = CUSTOMER_SCENE.instantiate() as CustomerBase
	var character := CustomerData.new()
	character.texture = MONKEY_MACUMBA
	character.scale = customer.customer_data.scale
	character.visual_offset = customer.customer_data.visual_offset
	_monkey.customer_data = character
	_monkey.order = _make_order()
	_monkey.position = customer.position
	_monkey.scale = customer.scale
	customer.hide()
	customer.queue_free()
	_customers[index] = _monkey
	_passengers.add_child(_monkey)
	_monkey.set_process(false)
	_monkey.world_card.get_node("VBox/PriceLabel").hide()
	_monkey.world_card.get_node("VBox/PatienceBar").hide()
	_monkey.world_card.scale = Vector2.ONE / _train.scale.x
	_monkey.world_card.position.y = -170.0
	_center_passenger_card.call_deferred(_monkey)
	_monkey.served.connect(_on_monkey_served)
	monkey_revealed.emit()


## El encebollado con ají hace llorar al mono y abre el combate del jefe.
func _on_monkey_served(customer: CustomerBase) -> void:
	AudioManager.play_sound(AudioManager.SFX.CORRECT_ORDER)
	(customer.get_node("Visual") as Sprite2D).texture = MONKEY_CRYING
	customer.world_card.hide()
	customer.selection_area.set_deferred("monitorable", false)
	_open_boss_minigame.call_deferred()


## La música del combate comienza cuando se abre el minijuego, sin solapar la jornada.
func _open_boss_minigame() -> void:
	if _finishing or is_instance_valid(_minigame):
		return
	_train_tween.pause()
	_passengers.process_mode = Node.PROCESS_MODE_DISABLED
	_plate_zone.process_mode = Node.PROCESS_MODE_DISABLED
	# Deja visible la reacción del mono antes de cubrir la estación con el combate.
	await get_tree().create_timer(0.4, false).timeout
	if _finishing or not is_inside_tree() or is_instance_valid(_minigame):
		return
	_minigame = BOSS_MINIGAME_SCENE.instantiate() as MinigameDemo
	_minigame.level_config = level_config
	_minigame.set("boss_lives", _boss_lives)
	_minigame.set("show_intro", not _intro_shown)
	_intro_shown = true
	_minigame.finished.connect(_on_minigame_finished)
	add_child(_minigame)
	if level_config.boss_music != null:
		_resume_level_music = AudioManager.play_boss_music(level_config.boss_music, level_config.boss_music_volume_db, 15.0)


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
	_passengers.process_mode = Node.PROCESS_MODE_INHERIT
	_train_tween.play()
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
