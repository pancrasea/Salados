extends Node

# --- Estado del juego ---
var current_station: Station = null

## Referencia al nodo Main (asignada por main.gd en _ready).
var main: Control = null

## Ruta del recurso de equilibrio de partida. Se carga por ruta (no preload)
## para evitar ciclos de importación y permitir editar el .tres sin recompilar.
const BALANCE_PATH: String = "res://resources/config/balance_default.tres"
const LEVEL_CATALOG_PATH: String = "res://resources/config/levels/catalog.tres"
const PROGRESS_PATH: String = "user://level_progress.cfg"

## Catálogo editable, nivel activo y progreso persistente entre sesiones.
var level_catalog: LevelCatalog
var selected_level: LevelConfig
var bank_money: int = 0
var completed_levels: Dictionary = {}
var best_earnings: Dictionary = {}
var best_stars: Dictionary = {} ## level_id -> int (0-3)
## Único intento pendiente; incluye level_id para retomarlo desde Play.
var _active_checkpoint: Dictionary = {}
var _attempt_active: bool = false
var _autosave_elapsed: float = 0.0
## True mientras el modal de minijuego mantiene la jornada en pausa.
var minigame_active: bool = false
## Pide a Main mostrar el modal; se emite solo durante una jornada activa.
signal minigame_requested()
## Resultado del modal de prueba, disponible para futuros minijuegos.
signal minigame_finished(won: bool)
## Entregas rechazadas y clientes perdidos durante el intento activo.
var mistakes: int = 0
## Emitida al cambiar el contador de errores de la jornada.
signal mistakes_changed(count: int)
## Clientes atendidos con éxito durante el intento activo
var customers_served: int = 0
## Clientes que se marcharon sin ser atendidos durante el intento activo.
var customers_lost: int = 0

## Barra de salinidad del intento activo (0–100) y efecto que ya se disparó.
var salinity: float = 0.0
## Tras pagar, el mono queda inactivo hasta superar otra vez el 50 %.
var monkey_cooldown: bool = false
const MONKEY_SALINITY_THRESHOLD: float = 50.0
var active_salinity_effect: LevelEffect = null
## Emitida al cambiar la barra, en puntos porcentuales.
signal salinity_changed(value: float)
## Emitida al activar un efecto o con null al iniciar otro intento.
signal salinity_effect_changed(effect: LevelEffect)

## Balance del nivel seleccionado; usa balance_default.tres como respaldo.
var balance: RunBalance = null

## Almacén persistente de ingredientes preparados (Sección 2 -> Sección 3).
var warehouse: AlmacenPreparados = null

## Materia prima de la Sección 2, con cupo diario configurado desde `balance`.
var materia_prima: Inventario = null


func _ready() -> void:
	level_catalog = load(LEVEL_CATALOG_PATH) as LevelCatalog
	_load_progress()
	balance = load(BALANCE_PATH) as RunBalance
	warehouse = AlmacenPreparados.new()
	warehouse.name = "AlmacenPreparados"
	add_child(warehouse)
	materia_prima = Inventario.new()
	materia_prima.name = "MateriaPrima"
	add_child(materia_prima)
	_apply_stock_limits()


## Cambia la configuración antes de crear estaciones y clientes. Desde el
## selector, `fresh_start` descarta el intento y limpia stock antes del spawn.
func select_level(level: LevelConfig, fresh_start: bool = false) -> void:
	if level == null or level.level_id == "" or not is_level_unlocked(level):
		return
	if fresh_start or (not _active_checkpoint.is_empty() \
	and _active_checkpoint.get("level_id", "") != level.level_id):
		_active_checkpoint.clear()
		_save_progress()
	selected_level = level
	if level.balance != null:
		balance = level.balance
	else:
		balance = load(BALANCE_PATH) as RunBalance
	_apply_stock_limits()
	if fresh_start:
		stop_day()
		_attempt_active = false
		warehouse.reset()
		materia_prima.reset_dia()


## Aplica el cupo y stock inicial del balance elegido.
func _apply_stock_limits() -> void:
	if materia_prima == null:
		return
	materia_prima.limpiar_limites()
	if balance == null:
		return
	for limite in balance.stock_limits:
		if limite != null:
			materia_prima.configurar_limite(limite.item, limite.daily_limit, limite.initial_quantity)


## Datos para el selector; el catálogo decide cuántos niveles existen.
func get_levels() -> Array[LevelConfig]:
	if level_catalog == null:
		var empty: Array[LevelConfig] = []
		return empty
	return level_catalog.levels


## El catálogo fija el orden: el primero está disponible; los demás requieren
## que el nivel inmediatamente anterior se haya superado.
func is_level_unlocked(level: LevelConfig) -> bool:
	if level == null:
		return false
	var previous: LevelConfig = null
	for entry in get_levels():
		if entry == null:
			continue
		if entry.level_id == level.level_id:
			return previous == null or bool(completed_levels.get(previous.level_id, false))
		previous = entry
	return false


## Devuelve el único intento guardado si corresponde al nivel solicitado.
func get_checkpoint(level_id: String) -> Dictionary:
	return _active_checkpoint if _active_checkpoint.get("level_id", "") == level_id else {}


## Nivel al que vuelve Play cuando hay un intento pendiente.
func get_resume_level() -> LevelConfig:
	var level_id := str(_active_checkpoint.get("level_id", ""))
	if level_id == "":
		return null
	for level in get_levels():
		if level != null and level.level_id == level_id:
			return level
	return null


## Guarda banco, niveles completados, récords y el intento activo en user://.
func _save_progress() -> void:
	var file := ConfigFile.new()
	file.set_value("progress", "bank_money", bank_money)
	file.set_value("progress", "completed_levels", completed_levels)
	file.set_value("progress", "best_earnings", best_earnings)
	file.set_value("progress", "best_stars", best_stars)
	file.set_value("progress", "active_checkpoint", _active_checkpoint)
	if file.save(PROGRESS_PATH) != OK:
		push_warning("No se pudo guardar el progreso de niveles.")


func _load_progress() -> void:
	var file := ConfigFile.new()
	if file.load(PROGRESS_PATH) != OK:
		return
	bank_money = int(file.get_value("progress", "bank_money", 0))
	completed_levels = file.get_value("progress", "completed_levels", {})
	best_earnings = file.get_value("progress", "best_earnings", {})
	best_stars = file.get_value("progress", "best_stars", {})
	_active_checkpoint = file.get_value("progress", "active_checkpoint", {})
	# Migración de partidas creadas con el guardado anterior por nivel.
	if _active_checkpoint.is_empty():
		var old_checkpoints: Dictionary = file.get_value("progress", "checkpoints", {})
		for level_id in old_checkpoints:
			_active_checkpoint = old_checkpoints[level_id].duplicate()
			_active_checkpoint["level_id"] = str(level_id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_checkpoint()


## Conserva tiempo, dinero, stock y jarra del intento activo.
func save_checkpoint() -> void:
	if not _attempt_active or selected_level == null:
		return
	var raw_stock := {}
	var prepared_stock := {}
	if balance != null:
		for entry in balance.stock_limits:
			if entry != null and entry.item != null:
				raw_stock[entry.item.item_id] = materia_prima.cantidad_de(entry.item)
		for item in balance.preparados_catalogo:
			if item != null:
				prepared_stock[item.item_id] = warehouse.cantidad_de(item)
	var jars_used := 0
	var back := get_station(Side.BACK) as BackStation
	if back != null:
		jars_used = back.jugos_producidos
	_active_checkpoint = {
		"level_id": selected_level.level_id,
		"elapsed": _day_elapsed,
		"money": money,
		"earnings": day_earnings,
		"mistakes": mistakes,
		"customers_served": customers_served,
		"customers_lost": customers_lost,
		"raw": raw_stock,
		"prepared": prepared_stock,
		"jars_used": jars_used,
		"salinity": salinity,
		"monkey_cooldown": monkey_cooldown,
		"salinity_effect_id": active_salinity_effect.effect_id if active_salinity_effect != null else "",
	}
	_save_progress()


func _restore_checkpoint(checkpoint: Dictionary) -> void:
	_day_elapsed = clampf(float(checkpoint.get("elapsed", 0.0)), 0.0, _day_duration() - 0.1)
	money = int(checkpoint.get("money", _starting_money()))
	day_earnings = int(checkpoint.get("earnings", 0))
	mistakes = maxi(int(checkpoint.get("mistakes", 0)), 0)
	customers_served = maxi(int(checkpoint.get("customers_served", 0)), 0)
	customers_lost = maxi(int(checkpoint.get("customers_lost", 0)), 0)
	mistakes_changed.emit(mistakes)
	money_changed.emit(money)
	salinity = clampf(float(checkpoint.get("salinity", _initial_salinity())), 0.0, 100.0)
	monkey_cooldown = bool(checkpoint.get("monkey_cooldown", false))
	active_salinity_effect = _find_salinity_effect(str(checkpoint.get("salinity_effect_id", "")))
	salinity_changed.emit(salinity)
	if active_salinity_effect != null:
		salinity_effect_changed.emit(active_salinity_effect)
	var raw: Dictionary = checkpoint.get("raw", {})
	var prepared: Dictionary = checkpoint.get("prepared", {})
	if balance != null:
		for entry in balance.stock_limits:
			if entry != null and entry.item != null:
				materia_prima.establecer_cantidad(entry.item, int(raw.get(entry.item.item_id, 0)))
		for item in balance.preparados_catalogo:
			if item != null:
				warehouse.establecer_cantidad(item, int(prepared.get(item.item_id, 0)))
	var back := get_station(Side.BACK) as BackStation
	if back != null:
		back.jugos_producidos = clampi(int(checkpoint.get("jars_used", 0)), 0, BackStation.MAX_JUGOS)
		back.exprimidor.actualizar_nivel(BackStation.MAX_JUGOS - back.jugos_producidos)


# =========================================================
# DINERO
# =========================================================

## Respaldo si `balance` no carga. El valor real sale de RunBalance.
const STARTING_MONEY: int = 20
## Respaldo de la renta de fin de día (ver RunBalance.rent_cost).
const RENT_COST: int = 15

## Saldo actual. Escucha money_changed para actualizar UI.
var money: int = STARTING_MONEY

## Ganancias acumuladas del día en curso (pagos de clientes).
var day_earnings: int = 0

## Resumen de la última liquidación de día (ver end_day()).
var last_settlement: Dictionary = {}

## Emitida cada vez que el saldo cambia. La UI debe conectarse a esta señal.
signal money_changed(new_amount: int)

## Emitida al liquidar el día con (ganancias del día, renta cobrada, saldo).
## La UI de fin de día la usa para mostrar el resumen.
signal day_settled(earnings: int, rent: int, balance: int)


## Suma dinero al saldo (pagos de clientes) y lo cuenta como ganancia del día.
func add_money(amount: int) -> void:
	money += amount
	day_earnings += amount
	money_changed.emit(money)

## Resta dinero del saldo. Devuelve true si había fondos suficientes.
func spend_money(amount: int) -> bool:
	if money < amount:
		return false
	money -= amount
	money_changed.emit(money)
	return true

## Reinicia el saldo al valor inicial y limpia las ganancias del día.
func reset_money() -> void:
	money = _starting_money()
	day_earnings = 0
	money_changed.emit(money)

func _starting_money() -> int:
	return balance.starting_money if balance != null else STARTING_MONEY

func _rent_cost() -> int:
	return balance.rent_cost if balance != null else RENT_COST

func _day_duration() -> float:
	return balance.day_duration if balance != null else DAY_DURATION


func _initial_salinity() -> float:
	return selected_level.initial_salinity if selected_level != null else 0.0


## Registra un intento de entrega fallido o un cliente que se marchó.
## Los errores agotan la cordura, pero no terminan la jornada.
func record_mistake(lost: bool = false) -> void:
	if not _attempt_active:
		return
	mistakes += 1
	mistakes_changed.emit(mistakes)
	if lost:
		customers_lost += 1
	save_checkpoint()


func _find_salinity_effect(effect_id: String) -> LevelEffect:
	if selected_level == null or effect_id == "":
		return null
	for effect in selected_level.salinity_effects:
		if effect != null and effect.effect_id == effect_id:
			return effect
	return null


## Paciencia de clientes nuevos bajo el efecto activo (1.0 sin efecto).
func get_patience_time_multiplier() -> float:
	return active_salinity_effect.patience_time_multiplier if active_salinity_effect != null else 1.0


## Sube la barra tras una entrega aceptada y elige un efecto al cruzar el umbral.
func record_customer_served() -> void:
	if not _attempt_active or selected_level == null:
		return
	customers_served += 1
	salinity = minf(salinity + selected_level.salinity_per_customer, 100.0)
	if salinity > MONKEY_SALINITY_THRESHOLD:
		monkey_cooldown = false
	salinity_changed.emit(salinity)
	if active_salinity_effect == null and salinity >= selected_level.salinity_threshold \
	and not selected_level.salinity_effects.is_empty():
		active_salinity_effect = selected_level.salinity_effects.pick_random()
		if active_salinity_effect != null:
			salinity_effect_changed.emit(active_salinity_effect)


## Cobra al mono solo si está pidiendo y hay saldo; el gasto no reduce
## day_earnings. Devuelve true cuando se aplicó la reducción de saladez.
func pay_monkey() -> bool:
	if not _attempt_active or selected_level == null or monkey_cooldown \
	or salinity <= MONKEY_SALINITY_THRESHOLD:
		return false
	if not spend_money(selected_level.monkey_cost):
		return false
	AudioManager.play_sound(AudioManager.SFX.MONKEY)
	monkey_cooldown = true
	salinity = maxf(salinity - selected_level.monkey_salinity_reduction, 0.0)
	salinity_changed.emit(salinity)
	save_checkpoint()
	return true


# =========================================================
# DÍA / JORNADA
# =========================================================

## Emitida cuando el temporizador del día llega a cero.
signal day_ended()
## Emitida cada segundo con los segundos restantes del día.
signal day_tick(seconds_remaining: float)

## Respaldo de la duración del día (ver RunBalance.day_duration).
const DAY_DURATION: float = 2.0 * 60.0

var _day_timer: Timer = null
var _day_elapsed: float = 0.0
var day_running: bool = false

## Arranca el temporizador del día y repone los cupos diarios.
## Con `deferred = true` inicializa el estado pero NO arranca el timer ni el
## conteo; usa `resume_day()` después (ej. al cerrar el banner de objetivo).
func start_day(deferred: bool = false) -> void:
	reset_money()
	if warehouse != null:
		warehouse.reset()
	if materia_prima != null:
		materia_prima.reset_dia()
	_day_elapsed = 0.0
	_attempt_active = true
	minigame_active = false
	mistakes = 0
	mistakes_changed.emit(mistakes)
	_autosave_elapsed = 0.0
	customers_served = 0
	customers_lost = 0
	salinity = clampf(_initial_salinity(), 0.0, 100.0)
	monkey_cooldown = false
	active_salinity_effect = null
	salinity_changed.emit(salinity)
	salinity_effect_changed.emit(null)
	if selected_level != null:
		var checkpoint := get_checkpoint(selected_level.level_id)
		if not checkpoint.is_empty():
			_restore_checkpoint(checkpoint)
	# Actualiza el HUD antes del banner, tanto en partida nueva como retomada.
	day_tick.emit(maxf(_day_duration() - _day_elapsed, 0.0))
	day_running = false   # se activa en resume_day()

	if _day_timer == null:
		_day_timer = Timer.new()
		_day_timer.one_shot = true
		_day_timer.timeout.connect(_on_day_timer_timeout)
		add_child(_day_timer)

	if not deferred:
		resume_day()

## Para el temporizador (sin resetear el tiempo transcurrido).
func stop_day() -> void:
	day_running = false
	if is_instance_valid(_day_timer):
		_day_timer.stop()


## Cierra el minijuego; solo la victoria recupera el 20 % de paciencia máxima
## para cada cliente que aún espera, y luego publica el resultado.
func finish_minigame(won: bool) -> void:
	if not minigame_active:
		return
	minigame_active = false
	if won:
		var front := get_station(Side.FRONT)
		var spawner: CustomerSpawner = null
		if front != null:
			spawner = front.get_node_or_null("CustomerSpawner") as CustomerSpawner
		if spawner != null:
			for customer in spawner.active_customers:
				if is_instance_valid(customer):
					customer.restore_patience_fraction(0.20)
	minigame_finished.emit(won)

## Sortea un minijuego una vez al salir cada cliente, atendido o impaciente.
## Conserva la probabilidad base y los aumentos por saladez y cordura agotada.
func roll_minigame_after_customer_departure() -> void:
	if not _attempt_active or not day_running or minigame_active:
		return
	var base_chance := selected_level.minigame_chance if selected_level != null else 0.10
	var step_chance := selected_level.minigame_chance_per_salinity_step if selected_level != null else 0.05
	var sanity_limit := selected_level.max_mistakes if selected_level != null else 10
	var sanity_bonus := selected_level.minigame_chance_when_sanity_empty if selected_level != null else 0.10
	var chance := base_chance + floori(salinity / 25.0) * step_chance
	if mistakes >= sanity_limit:
		chance += sanity_bonus
	if randf() < clampf(chance, 0.0, 1.0):
		minigame_active = true
		minigame_requested.emit()


## Calcula estrellas (0–3) con un sistema de puntos relativo a los datos
## del nivel. Factores: victoria/derrota, errores frente a max_mistakes,
## eficiencia de servicio (servidos/total) y dinero extra sobre la meta.
## - Derrota: siempre 0 estrellas.
## - Victoria base: 100 puntos; se penaliza y bonifica por cada factor.
func _calculate_stars(won: bool, error_count: int, max_errors: int) -> int:
	if not won:
		return 0

	var total_customers := customers_served + customers_lost
	var goal := maxi(selected_level.money_goal, 1) if selected_level != null else 1
	var excess := maxi(day_earnings - goal, 0)

	var score := 100.0

	# Factor errores: cada error quita (100 / max_errors / 2) puntos
	# (con max_errors = 10, cada error cuesta 5 pts), tope en 30 pts.
	var penalty_per_mistake := 100.0 / maxf(float(max_errors), 1.0) / 2.0
	score -= minf(error_count * penalty_per_mistake, 30.0)

	# Factor eficiencia: neutro en 50%; ±20 pts entre 0% y 100%.
	if total_customers > 0:
		var efficiency := float(customers_served) / float(total_customers)
		score += (efficiency - 0.5) * 40.0

	# Factor bonus secreto: cada 10% de la meta superado aporta ~1.5 pts,
	# con tope en 30 pts (equivale a superar la meta en un 200%).
	var bonus := minf((float(excess) / float(goal)) * 15.0, 30.0)
	score += bonus

	if score >= 95.0:
		return 3
	elif score >= 75.0:
		return 2
	return 1

## Liquida el día: cobra la renta (puede dejar saldo negativo = deuda) y
## publica el resumen en `last_settlement`. Devuelve ese mismo resumen.
## Lo llama `main.gd` al recibir `day_ended`.
func end_day() -> Dictionary:
	stop_day()
	_attempt_active = false
	var rent := _rent_cost()
	var debt := maxi(rent - money, 0)
	money -= rent
	money_changed.emit(money)
	var net_earnings := day_earnings - rent
	last_settlement = {
		"earnings": day_earnings,
		"rent": rent,
		"net_earnings": net_earnings,
		"balance": money,
		"debt": debt,
		"customers_served": customers_served,
		"customers_lost": customers_lost,
		"mistakes": mistakes,
	}
	if selected_level != null:
		var level_id := selected_level.level_id
		var max_err := selected_level.max_mistakes
		var won := day_earnings >= selected_level.money_goal
		var stars := _calculate_stars(won, mistakes, max_err)
		best_earnings[level_id] = maxi(int(best_earnings.get(level_id, 0)), day_earnings)
		best_stars[level_id] = maxi(int(best_stars.get(level_id, 0)), stars)
		if won:
			completed_levels[level_id] = true
			# El banco recibe solo ganancias netas de niveles superados.
			bank_money += maxi(net_earnings, 0)
		_active_checkpoint.clear()
		last_settlement["won"] = won
		last_settlement["stars"] = stars
		last_settlement["goal"] = selected_level.money_goal
		last_settlement["bank"] = bank_money
		_save_progress()

	day_settled.emit(day_earnings, rent, money)
	return last_settlement

## Reanuda el temporizador desde donde quedó (usado al salir de pausa).
## No resetea dinero ni _day_elapsed.
func resume_day() -> void:
	if _day_timer == null:
		return
	var remaining := maxf(_day_duration() - _day_elapsed, 0.0)
	if remaining <= 0.0:
		return
	day_running = true
	_day_timer.start(remaining)

func _process(delta: float) -> void:
	if not day_running:
		return
	_day_elapsed += delta
	_autosave_elapsed += delta
	if _autosave_elapsed >= 5.0:
		_autosave_elapsed = 0.0
		save_checkpoint()
	var remaining := maxf(_day_duration() - _day_elapsed, 0.0)
	day_tick.emit(remaining)

func _on_day_timer_timeout() -> void:
	day_running = false
	day_ended.emit()


# =========================================================
# CAMBIO DE PANTALLAS
# =========================================================

func go_to_game() -> void:
	if is_instance_valid(main):
		if selected_level == null and not get_levels().is_empty():
			select_level(get_levels()[0])
		if selected_level == null or not is_level_unlocked(selected_level):
			main.show_level_select()
			return
		main.start_game()


## Jugar siempre abre el selector; elegir allí inicia un intento nuevo.
func go_to_level_select() -> void:
	if is_instance_valid(main):
		main.show_level_select()


## Continúa el único intento guardado, si su nivel sigue desbloqueado.
func continue_level() -> void:
	if not is_instance_valid(main):
		return
	var resume_level := get_resume_level()
	if resume_level == null or not is_level_unlocked(resume_level):
		return
	select_level(resume_level)
	main.start_game()

func go_to_menu() -> void:
	if is_instance_valid(main):
		save_checkpoint()
		_attempt_active = false
		main.return_to_menu()
		AudioManager.play_music(AudioManager.MUSIC.MAIN_THEME)


## Inyecta en el spawner el reparto de clientes y pedidos del nivel elegido.
## Se llama antes de generar el primer cliente, después de instanciar la escena.
func configure_customers(spawner: CustomerSpawner) -> void:
	if selected_level == null or spawner == null:
		return
	if not selected_level.customer_pool.is_empty():
		spawner.customer_data_pool = selected_level.customer_pool.duplicate()
	spawner.customer_order_options = selected_level.customer_order_options
	spawner.spawn_interval = maxf(spawner.spawn_interval, selected_level.min_customer_spawn_interval)
	if spawner.spawn_timer != null:
		spawner.spawn_timer.wait_time = spawner.spawn_interval
	var generator := spawner.order_generator
	if generator == null:
		return
	generator.base_item = selected_level.order_base
	if not selected_level.prepared_ingredient_pool.is_empty():
		generator.prepared_ingredient_pool = selected_level.prepared_ingredient_pool.duplicate()
	generator.prepared_ingredient_count = selected_level.prepared_ingredient_count
	generator.standalone_pool = selected_level.standalone_pool.duplicate()
	generator.standalone_chance = selected_level.standalone_chance
	generator.extras_pool = selected_level.extras_pool.duplicate()
	generator.extras_chance = selected_level.extras_chance
	generator.min_extras = selected_level.min_extras
	generator.max_extras = selected_level.max_extras
	generator.max_toppings = selected_level.max_toppings


# =========================================================
# LÓGICA DE LAS 4 ESTACIONES
# =========================================================

enum Side { FRONT, LEFT, RIGHT, BACK }
enum Turn { LEFT, RIGHT, BACK }

## Emitida cuando cambia la estación visible. El HUD la usa para mostrar la
## información de la sección correspondiente (precios, crudos, preparados).
signal station_changed(side: int)

const SideOrder: Array = [Side.FRONT, Side.LEFT, Side.BACK, Side.RIGHT]

var _stations: Dictionary = {}   # Side → Station
var _current_side: int = Side.FRONT

@export var slide_duration: float = 0.35
var _is_animating: bool = false
var _station_generation: int = 0

func setup_stations(stations: Dictionary) -> void:
	_station_generation += 1
	_is_animating = false
	_stations = stations
	show_side(Side.FRONT)


## Olvida las estaciones al salir de la partida. Una transición pendiente
## comprobará que su destino siga registrado antes de tocarlo.
func teardown_stations() -> void:
	_station_generation += 1
	_stations.clear()
	current_station = null
	_current_side = Side.FRONT
	_is_animating = false

## Estación visible actual (un valor de `Side`).
func current_side() -> int:
	return _current_side

## Devuelve la estación registrada para un `Side` (o null si no existe).
## Usado por nodos que operan entre secciones, p. ej. DispatchZone.
func get_station(side: int) -> Station:
	return _stations.get(side, null)

func show_side(side: int) -> void:
	for s in _stations.values():
		if is_instance_valid(s):
			s.hide()
			s.position = Vector2.ZERO
			_set_interaction_enabled(s, false)

	var target: Station = _stations.get(side, null)
	if is_instance_valid(target):
		target.show()
		target.position = Vector2.ZERO
		_set_interaction_enabled(target, true)

	_current_side = side
	current_station = target
	station_changed.emit(side)

## Habilita o deshabilita la detección física de las áreas de una estación.
## `hide()` sólo oculta el dibujo: sin esto, los Area2D de las estaciones
## ocultas seguirían detectando drops del jugador en las mismas coordenadas
## (todas las estaciones comparten el espacio de la escena).
func _set_interaction_enabled(node: Node, enabled: bool) -> void:
	if node is Area2D:
		node.set_deferred("monitoring", enabled)
		node.set_deferred("monitorable", enabled)
	for child in node.get_children():
		_set_interaction_enabled(child, enabled)

func turn_left() -> void:
	_turn(Turn.LEFT)

func turn_right() -> void:
	_turn(Turn.RIGHT)

func turn_back() -> void:
	_turn(Turn.BACK)

## Navega directamente a un lado, usando la transición direccional.
## Si ese lado ya está visible o hay una transición en curso, no hace nada.
func turn_to_side(side: int) -> void:
	_transition_to(side)

func _turn(direction: int) -> void:
	var index: int = SideOrder.find(_current_side)
	if index == -1:
		return

	var next_index: int = index
	match direction:
		Turn.LEFT:  next_index = (index + 1) % SideOrder.size()
		Turn.RIGHT: next_index = (index - 1 + SideOrder.size()) % SideOrder.size()
		Turn.BACK:  next_index = (index + 2) % SideOrder.size()

	var next_side: int = SideOrder[next_index]
	_transition_to(next_side)


## La estación destino entra desde su dirección cardinal y desplaza la actual
## hacia el lado opuesto. Los botones y las teclas comparten esta animación.
func _transition_to(next_side: int) -> void:
	if _is_animating or next_side == _current_side:
		return
	var current_st: Station = _stations.get(_current_side, null)
	var next_st: Station = _stations.get(next_side, null)

	if not is_instance_valid(next_st) or current_st == next_st:
		return

	_is_animating = true
	var generation := _station_generation

	if is_instance_valid(current_st):
		_set_interaction_enabled(current_st, false)
	_set_interaction_enabled(next_st, false)

	var viewport_size := get_viewport().get_visible_rect().size
	var travel := Vector2.ZERO
	match next_side:
		Side.FRONT:
			travel = Vector2(0.0, -viewport_size.y)
		Side.LEFT:
			travel = Vector2(-viewport_size.x, 0.0)
		Side.RIGHT:
			travel = Vector2(viewport_size.x, 0.0)
		Side.BACK:
			travel = Vector2(0.0, viewport_size.y)

	var start_pos_next := travel
	var end_pos_current := -travel

	next_st.position = start_pos_next
	next_st.show()

	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.set_ease(Tween.EASE_OUT)

	if is_instance_valid(current_st):
		tween.tween_property(current_st, "position", end_pos_current, slide_duration)
	tween.tween_property(next_st, "position", Vector2.ZERO, slide_duration)

	await tween.finished
	# Al volver al menú, Main libera las estaciones mientras este await espera.
	# También puede haberse iniciado otra partida con un diccionario nuevo.
	if generation != _station_generation:
		return
	if not is_instance_valid(next_st) or next_st.is_queued_for_deletion() \
	or _stations.get(next_side, null) != next_st:
		_is_animating = false
		return

	if is_instance_valid(current_st):
		current_st.hide()
		current_st.position = Vector2.ZERO

	_set_interaction_enabled(next_st, true)
	_current_side = next_side
	current_station = next_st
	station_changed.emit(next_side)
	_is_animating = false


func refill_ing(item: ItemData, cantidad: int) -> void:
	if materia_prima == null or item == null or cantidad < 0:
		return

	var diferencia := cantidad - materia_prima.cantidad_de(item)
	if diferencia > 0:
		materia_prima.agregar(item, diferencia)
