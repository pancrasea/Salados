extends Node2D
## Spawns customers in a compact horizontal row relative to this node.
class_name CustomerSpawner

## Emitted after a customer has been added to the row and connected to its lifecycle signals.
signal customer_spawned(customer: CustomerBase)

## Emitted when the active customer list changes (spawn or departure). The HUD
## uses this to rebuild the order cards panel.
signal customers_changed(customers: Array)

## Scene to instantiate; its root must inherit from CustomerBase.
@export var customer_scene: PackedScene
## Pool de arquetipos de cliente. Se selecciona uno al azar en cada spawn.
## Si el pool está vacío se usa el customer_data que traiga la escena base.
@export var customer_data_pool: Array[CustomerData] = []
## Arquetipo opcional para la primera llegada de esta estación.
@export var first_customer: CustomerData
## Optional generator; when assigned, each spawned customer receives a
## random OrderData before entering the tree (so its HUD shows the order).
@export var order_generator: OrderGenerator
## Cuantas opciones iniciales de favorite_orders puede pedir cada cliente.
@export_range(1, 3, 1) var customer_order_options: int = 3
## Peso de las preferencias con jugo, inyectado por el nivel.
@export_range(1.0, 10.0, 0.5) var juice_preference_weight: float = 1.0
## Maximum number of active customers; the hard limit is three.
@export_range(1, 3, 1) var max_customers: int = 3
## Time between automatic spawn attempts, in seconds.
@export_range(0.1, 60.0, 0.1) var spawn_interval: float = 5.0
## Horizontal distance between customer origins, in this node's local coordinates.
@export_range(0.0, 1024.0, 1.0) var customer_spacing: float = 250.0
## If enabled, starts spawning as soon as this node enters the scene tree.
## Dejar en false cuando el arranque lo controle un sistema externo (ej. main.gd).
@export var spawn_on_ready: bool = false

## Currently active customers in row order.
var active_customers: Array[CustomerBase] = []
var _has_spawned_customer: bool = false
var spawn_timer: Timer
const MAX_EMPTY_WAIT: float = 2.0
const LOW_PATIENCE_RATIO: float = 0.10
var _empty_timer: Timer
var _spawning_started: bool = false
var _low_patience_triggered: Dictionary = {}


## Creates the timer and optionally spawns the first customer immediately.
func _ready() -> void:
	# El ritmo de clientes se centraliza en RunBalance; los exports quedan como
	# respaldo si el recurso no está disponible (p. ej. arranques headless).
	var balance := _balance()
	if balance != null:
		max_customers = balance.max_customers
		spawn_interval = balance.spawn_interval

	spawn_timer = Timer.new()
	spawn_timer.wait_time = maxf(spawn_interval, 0.1)
	spawn_timer.timeout.connect(spawn_customer)
	add_child(spawn_timer)
	_empty_timer = Timer.new()
	_empty_timer.one_shot = true
	_empty_timer.wait_time = MAX_EMPTY_WAIT
	_empty_timer.timeout.connect(_spawn_early)
	add_child(_empty_timer)
	# El arranque se difiere: main.gd llama start_spawning() cuando el HUD
	# cierra el banner de objetivo para que el jugador tenga tiempo de leer.
	if spawn_on_ready:
		start_spawning()


## Arranca el spawner: genera el primer cliente y enciende el timer automático.
## Llamar desde fuera cuando el juego esté listo (ej. al cerrar el banner).
func start_spawning() -> void:
	_spawning_started = true
	spawn_customer()
	spawn_timer.start()


## Adelanta un cliente y reinicia el intervalo normal desde su llegada.
func _spawn_early() -> void:
	if _spawning_started and spawn_customer() != null:
		spawn_timer.start()


## Al vaciarse la fila, espera como máximo dos segundos por el siguiente.
func _schedule_empty_spawn() -> void:
	# Al desmontar la estación, el cliente puede salir después que el timer.
	if not is_instance_valid(_empty_timer) or not _empty_timer.is_inside_tree():
		return
	if _spawning_started and active_customers.is_empty() and _empty_timer.is_stopped():
		_empty_timer.start()


## Cada cliente bajo el 10 % adelanta una sola llegada si queda espacio.
func _on_customer_patience_changed(customer: CustomerBase, remaining: float) -> void:
	if not _spawning_started or not active_customers.has(customer) or remaining <= 0.0:
		return
	var customer_id := customer.get_instance_id()
	if _low_patience_triggered.has(customer_id) or customer.patience_max <= 0.0:
		return
	if remaining / customer.patience_max < LOW_PATIENCE_RATIO \
	and active_customers.size() < clampi(max_customers, 1, 3):
		_low_patience_triggered[customer_id] = true
		_spawn_early()


## Autoload GameManager. Se resuelve por ruta en vez del identificador global
## para que el script compile también en arranques headless con `--script`.
func _game_manager() -> Node:
	return get_node_or_null("/root/GameManager")


## RunBalance del autoload GameManager, o null si no está disponible.
func _balance() -> RunBalance:
	var game_manager := _game_manager()
	if game_manager == null:
		return null
	return game_manager.get("balance") as RunBalance


## Creates the next customer in the row, or returns null if spawning is unavailable.
## Call this directly to spawn on demand, regardless of the automatic timer setting.
func spawn_customer() -> CustomerBase:
	active_customers = active_customers.filter(
		func(customer: CustomerBase) -> bool: return is_instance_valid(customer)
	)
	if active_customers.size() >= clampi(max_customers, 1, 3):
		return null
	if customer_scene == null:
		push_warning("CustomerSpawner needs a customer_scene.")
		return null

	var customer := customer_scene.instantiate() as CustomerBase
	if customer == null:
		push_error("customer_scene must inherit from CustomerBase.")
		return null

	customer.position = Vector2(active_customers.size() * maxf(customer_spacing, 0.0), 0.0)
	# Asignar CustomerData desde el pool (aleatorio) antes de add_child.
	# Si el pool está vacío se respeta el customer_data que traiga la escena.
	if not _has_spawned_customer and first_customer != null:
		customer.customer_data = first_customer
	elif not customer_data_pool.is_empty():
		customer.customer_data = customer_data_pool[randi() % customer_data_pool.size()]
	_has_spawned_customer = true
	if order_generator != null:
		# Asignado antes de add_child para que _ready pinte el pedido.
		customer.order = order_generator.generate_for_customer(
			customer.customer_data, customer_order_options, juice_preference_weight
		)
	add_child(customer)
	active_customers.append(customer)
	_empty_timer.stop()
	customer.finished.connect(_on_customer_finished)
	customer.tree_exited.connect(_on_customer_tree_exited.bind(customer))
	customer.served.connect(_on_customer_served)
	customer.patience_expired.connect(_on_customer_patience_expired)
	customer.patience_changed.connect(_on_customer_patience_changed)
	customer_spawned.emit(customer)
	# Actualizar el índice real en la tarjeta del mundo (puede diferir del 0
	# que se asignó en _ready si ya había clientes en la fila).
	var real_index := active_customers.size() - 1
	if customer.world_card != null:
		customer.world_card.call("setup", customer, real_index)
	customers_changed.emit(active_customers.duplicate())
	return customer


## Aviso flotante cuando un cliente se queda sin paciencia y se marcha.
func _on_customer_patience_expired(customer: CustomerBase) -> void:
	FloatingText.spawn(self, customer.position + Vector2(0.0, -150.0) \
		, tr("CUSTOMER_LEFT"), Color(0.96, 0.45, 0.4), 20)
	var gm := _game_manager()
	if gm != null:
		gm.call("record_mistake", true)


## Removes a served or expired customer and closes the gap in the row.
func _on_customer_finished(customer: CustomerBase) -> void:
	var was_served := customer.state == CustomerBase.State.SERVED
	active_customers.erase(customer)
	_low_patience_triggered.erase(customer.get_instance_id())
	_arrange_customers()
	customer.queue_free()
	_schedule_empty_spawn()
	var gm := _game_manager()
	if gm != null and was_served:
		gm.call("roll_minigame_after_customer_departure")


## Paga el reward del arquetipo, con el tope configurable para pedidos sueltos.
## La paciencia no altera el pago.
func _on_customer_served(customer: CustomerBase) -> void:
	AudioManager.play_sound(AudioManager.SFX.CORRECT_ORDER)
	if customer.customer_data == null:
		return

	var gm := _game_manager()
	if gm != null:
		var pago: int = customer.reward_for_order()
		gm.call("add_money", pago)
		gm.call("record_customer_served")
		# Feedback flotante del pago sobre el cliente atendido.
		FloatingText.spawn(self, customer.position + Vector2(0.0, -150.0) \
			, "+$%d" % pago, Color(0.6, 0.95, 0.65), 22)


## Keeps the active list and row positions correct if a customer is freed externally.
func _on_customer_tree_exited(customer: CustomerBase) -> void:
	active_customers.erase(customer)
	_low_patience_triggered.erase(customer.get_instance_id())
	_arrange_customers()
	_schedule_empty_spawn()


## Closes any gaps left when a customer leaves the row.
func _arrange_customers() -> void:
	var spacing := maxf(customer_spacing, 0.0)
	for index in active_customers.size():
		var customer := active_customers[index]
		if is_instance_valid(customer):
			customer.position = Vector2(index * spacing, 0.0)
			# Actualizar el número de orden en la tarjeta del mundo.
			if customer.world_card != null:
				customer.world_card.call("setup", customer, index)
	customers_changed.emit(active_customers.duplicate())
