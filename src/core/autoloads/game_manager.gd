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
## Preferencia global del jugador, cargada desde el menú principal.
var easy_mode: bool = true
var bank_money: int = 0
var completed_levels: Dictionary = {}
var best_earnings: Dictionary = {}
var best_stars: Dictionary = {} ## level_id -> int (0-3)
## Minijuegos cuyo diálogo explicativo ya se leyó en este perfil.
var _seen_minigame_intros: Dictionary = {}
## Único intento pendiente; incluye level_id para retomarlo desde Play.
var _active_checkpoint: Dictionary = {}
var _attempt_active: bool = false
var _day_result_pending: bool = false
## Victoria de la jornada del nivel 5 pendiente de resolver el combate final.
var _boss_settlement_pending := false
var _autosave_elapsed: float = 0.0
## True mientras el modal de minijuego mantiene la jornada en pausa.
var minigame_active: bool = false
## Pide a Main mostrar el modal; se emite solo durante una jornada activa.
signal minigame_requested()
## Resultado del modal de prueba, disponible para futuros minijuegos.
signal minigame_finished(won: bool)
var _minigame_cursor := 0
## Segundos de jornada protegidos contra minijuegos después de pagar al mono.
var _minigame_protection_remaining := 0.0
## Aciertos acumulados hacia la próxima curación en dificultad difícil.
var _healing_hits := 0
## Entregas rechazadas y clientes perdidos durante el intento activo.
var mistakes: int = 0
## Emitida al cambiar el contador de errores de la jornada.
signal mistakes_changed(count: int)
## Daño actual de cordura: sube con errores y baja al servir clientes.
var sanity_damage: int = 0
## Emitida al cambiar el daño de cordura; la UI lo convierte en HP restante.
signal sanity_changed(damage: int)
## Se emite solo al perder HP por una entrega incorrecta o un cliente que se fue.
signal hp_lost_from_mistake(hp_remaining: int)
## Clientes atendidos con éxito durante el intento activo
var customers_served: int = 0
## Clientes que se marcharon sin ser atendidos durante el intento activo.
var customers_lost: int = 0

## Barra de salinidad del intento activo (0–100) y efecto que ya se disparó.
var salinity: float = 0.0
## Tras pagar, el mono queda inactivo hasta superar otra vez el 50 %.
var monkey_cooldown: bool = false
## Registra cualquier pago del intento, incluso si el mono vuelve a pedir.
var _monkey_paid_this_day: bool = false
## La introducción del mono se reproduce una vez por intento del nivel 2.
var _monkey_intro_seen: bool = false
signal monkey_intro_requested()
const MONKEY_SALINITY_THRESHOLD: float = 50.0
var active_salinity_effect: LevelEffect = null
var _power_restore_remaining := 0.0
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
		last_settlement.erase("boss_retry_damage")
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


## Siguiente entrada del catálogo, o null si el nivel actual es el último.
func get_next_level() -> LevelConfig:
	var levels := get_levels()
	for index in levels.size() - 1:
		if levels[index] == selected_level:
			return levels[index + 1]
	return null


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
	file.set_value("progress", "seen_minigame_intros", _seen_minigame_intros)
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
	_seen_minigame_intros = file.get_value("progress", "seen_minigame_intros", {})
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
		"sanity_damage": sanity_damage,
		"customers_served": customers_served,
		"customers_lost": customers_lost,
		"raw": raw_stock,
		"prepared": prepared_stock,
		"jars_used": jars_used,
		"salinity": salinity,
		"monkey_cooldown": monkey_cooldown,
		"monkey_paid": _monkey_paid_this_day,
		"monkey_intro_seen": _monkey_intro_seen,
		"salinity_effect_id": active_salinity_effect.effect_id if active_salinity_effect != null else "",
		"power_restore_remaining": _power_restore_remaining,
		"minigame_cursor": _minigame_cursor,
		"minigame_protection_remaining": _minigame_protection_remaining,
		"healing_hits": _healing_hits,
	}
	_save_progress()


func _restore_checkpoint(checkpoint: Dictionary) -> void:
	_day_elapsed = clampf(float(checkpoint.get("elapsed", 0.0)), 0.0, _day_duration() - 0.1)
	money = int(checkpoint.get("money", _starting_money()))
	day_earnings = int(checkpoint.get("earnings", 0))
	mistakes = maxi(int(checkpoint.get("mistakes", 0)), 0)
	var sanity_limit := selected_level.max_mistakes if selected_level != null else 10
	sanity_damage = clampi(int(checkpoint.get("sanity_damage", mini(mistakes, sanity_limit))), 0, maxi(sanity_limit, 0))
	_sanity_defeat = sanity_limit > 0 and sanity_damage >= sanity_limit
	customers_served = maxi(int(checkpoint.get("customers_served", 0)), 0)
	customers_lost = maxi(int(checkpoint.get("customers_lost", 0)), 0)
	mistakes_changed.emit(mistakes)
	sanity_changed.emit(sanity_damage)
	money_changed.emit(money)
	salinity = clampf(float(checkpoint.get("salinity", _initial_salinity())), 0.0, 100.0)
	if selected_level != null and not selected_level.salinity_enabled:
		salinity = 0.0
	monkey_cooldown = bool(checkpoint.get("monkey_cooldown", false))
	_monkey_paid_this_day = bool(checkpoint.get("monkey_paid", monkey_cooldown))
	_monkey_intro_seen = bool(checkpoint.get("monkey_intro_seen", false))
	var saved_effect_id := str(checkpoint.get("salinity_effect_id", ""))
	_power_restore_remaining = maxf(float(checkpoint.get("power_restore_remaining", 0.0)), 0.0)
	_minigame_cursor = maxi(int(checkpoint.get("minigame_cursor", 0)), 0)
	_minigame_protection_remaining = maxf(float(checkpoint.get("minigame_protection_remaining", 0.0)), 0.0)
	_healing_hits = clampi(int(checkpoint.get("healing_hits", 0)), 0, 1)
	active_salinity_effect = _find_salinity_effect(saved_effect_id)
	# Si cambió el efecto del nivel, retoma con el nuevo sin reactivar uno ya pagado.
	if active_salinity_effect == null and saved_effect_id != "" and selected_level != null:
		for replacement in selected_level.salinity_effects:
			if replacement != null:
				active_salinity_effect = replacement
				break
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
const STARTING_MONEY: int = 0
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
	if _early_goal_reached():
		# Espera a que la entrega termine de registrar el cliente y su recompensa.
		_finish_at_goal.call_deferred()


func _early_goal_reached() -> bool:
	return _attempt_active and day_running and not _day_result_pending and not _sanity_defeat \
		and selected_level != null and selected_level.goal_ends_day and money >= selected_level.money_goal


func _finish_at_goal() -> void:
	if _early_goal_reached():
		_on_day_timer_timeout()


## Completa la meta para probar la segunda fase desde el editor.
func debug_advance_boss_phase() -> void:
	if not OS.is_debug_build() or not _attempt_active or not day_running or selected_level == null \
		or selected_level.level_id != "level_5" or minigame_active:
		return
	add_money(maxi(selected_level.money_goal - money, 0))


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
	return selected_level.initial_salinity if selected_level != null and selected_level.salinity_enabled else 0.0


## Registra un intento de entrega fallido o un cliente que se marchó.
## Al agotar la cordura termina el intento como derrota inmediata.
func record_mistake(lost: bool = false) -> void:
	if not _attempt_active or _day_result_pending:
		return
	mistakes += 1
	var sanity_limit := selected_level.max_mistakes if selected_level != null else 10
	var previous_damage := sanity_damage
	sanity_damage = mini(sanity_damage + 1, maxi(sanity_limit, 0))
	mistakes_changed.emit(mistakes)
	sanity_changed.emit(sanity_damage)
	if sanity_damage > previous_damage:
		hp_lost_from_mistake.emit(sanity_limit - sanity_damage)
	if lost:
		customers_lost += 1
	if sanity_limit > 0 and sanity_damage >= sanity_limit:
		_sanity_defeat = true
		_on_day_timer_timeout()
		return
	save_checkpoint()


func _find_salinity_effect(effect_id: String) -> LevelEffect:
	if selected_level == null or effect_id == "":
		return null
	for effect in selected_level.salinity_effects:
		if effect != null and effect.effect_id == effect_id:
			return effect
	return null


## Combina la dificultad con el efecto de salinidad para clientes nuevos.
func get_patience_time_multiplier() -> float:
	var salinity_multiplier := active_salinity_effect.patience_time_multiplier if active_salinity_effect != null else 1.0
	return salinity_multiplier * (1.2 if easy_mode else 1.0)


## Las entregas recuperan cordura según la dificultad y, si está habilitada,
## sube la saladez y puede activar un efecto al cruzar el umbral.
func record_customer_served() -> void:
	if not _attempt_active or selected_level == null:
		return
	customers_served += 1
	if sanity_damage > 0:
		_healing_hits += 1
		if _healing_hits >= (1 if easy_mode else 2):
			_healing_hits = 0
			sanity_damage -= 1
			sanity_changed.emit(sanity_damage)
	else:
		_healing_hits = 0
	if selected_level.salinity_enabled:
		_raise_salinity(selected_level.salinity_per_customer)
	save_checkpoint()


## Se llama al finalizar la entrada visual del mono en la estación de entrega.
func report_monkey_appeared() -> void:
	if not _attempt_active or not day_running or _monkey_intro_seen or selected_level == null \
	or selected_level.level_id != "level_2" or monkey_cooldown or salinity <= MONKEY_SALINITY_THRESHOLD:
		return
	_monkey_intro_seen = true
	save_checkpoint()
	monkey_intro_requested.emit()


## Sube la barra al completar una entrega y activa el efecto al cruzar el umbral.
func _raise_salinity(points: float) -> void:
	if selected_level == null or not selected_level.salinity_enabled:
		return
	salinity = clampf(salinity + points, 0.0, 100.0)
	if salinity > MONKEY_SALINITY_THRESHOLD:
		monkey_cooldown = false
	salinity_changed.emit(salinity)
	_activate_salinity_effect_if_ready()


## Una reparación temporal solo inhibe el apagón; el umbral se vuelve a
## evaluar al terminar la luz recuperada.
func _activate_salinity_effect_if_ready() -> void:
	if active_salinity_effect != null or selected_level == null or not selected_level.salinity_enabled \
	or salinity < selected_level.salinity_threshold:
		return
	var candidates := selected_level.salinity_effects.filter(
		func(effect: LevelEffect) -> bool:
			return effect != null and (effect.effect_id != "blackout" or _power_restore_remaining <= 0.0)
	)
	if not candidates.is_empty():
		active_salinity_effect = candidates.pick_random()
		salinity_effect_changed.emit(active_salinity_effect)


## Cobra al mono solo si está pidiendo y hay saldo. Cada 10 puntos de saladez
## realmente retirados recuperan 1 HP; day_earnings conserva ingresos brutos.
func pay_monkey() -> bool:
	if not _attempt_active or selected_level == null or not selected_level.salinity_enabled or monkey_cooldown \
	or salinity <= MONKEY_SALINITY_THRESHOLD:
		return false
	if not spend_money(selected_level.monkey_cost):
		return false
	AudioManager.play_sound(AudioManager.SFX.MONKEY)
	monkey_cooldown = true
	_monkey_paid_this_day = true
	var previous_salinity := salinity
	salinity = maxf(salinity - selected_level.monkey_salinity_reduction, 0.0)
	_minigame_protection_remaining = selected_level.monkey_minigame_protection_seconds
	salinity_changed.emit(salinity)
	var hp_restored := floori((previous_salinity - salinity + 0.0001) / 10.0)
	if hp_restored > 0 and sanity_damage > 0:
		sanity_damage = maxi(sanity_damage - hp_restored, 0)
		if sanity_damage == 0:
			_healing_hits = 0
		# HUD y viñeta recalculan el HP y la intensidad del shader.
		sanity_changed.emit(sanity_damage)
	# El pago apaga el efecto actual; shader, audio y HUD escuchan esta señal.
	if active_salinity_effect != null:
		active_salinity_effect = null
		salinity_effect_changed.emit(null)
	save_checkpoint()
	return true


# =========================================================
# DÍA / JORNADA
# =========================================================

## Emitida cuando acaba el tiempo o se agota el HP.
signal day_ended()
## Emitida cada segundo con los segundos restantes del día.
signal day_tick(seconds_remaining: float)

## Respaldo de la duración del día (ver RunBalance.day_duration).
const DAY_DURATION: float = 2.0 * 60.0

var _day_timer: Timer = null
var _day_elapsed: float = 0.0
var day_running: bool = false
## Distingue una derrota por HP del cierre normal por tiempo.
var _sanity_defeat: bool = false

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
	_day_result_pending = false
	_sanity_defeat = false
	minigame_active = false
	_minigame_cursor = 0
	_minigame_protection_remaining = 0.0
	_healing_hits = 0
	mistakes = 0
	sanity_damage = 0
	mistakes_changed.emit(mistakes)
	sanity_changed.emit(sanity_damage)
	_autosave_elapsed = 0.0
	customers_served = 0
	customers_lost = 0
	salinity = clampf(_initial_salinity(), 0.0, 100.0)
	monkey_cooldown = false
	_monkey_paid_this_day = false
	_monkey_intro_seen = false
	active_salinity_effect = null
	_power_restore_remaining = 0.0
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


## Cierra el minijuego; solo la victoria llena la paciencia de cada cliente
## que aún espera, y luego publica el resultado.
func finish_minigame(won: bool, repaired_power: bool = false) -> void:
	if not minigame_active:
		return
	minigame_active = false
	if won:
		if repaired_power and selected_level != null and selected_level.minigame_power_restore_seconds > 0.0 \
		and active_salinity_effect != null and active_salinity_effect.effect_id == "blackout":
			_power_restore_remaining = selected_level.minigame_power_restore_seconds
			active_salinity_effect = null
			salinity_effect_changed.emit(null)
		var front := get_station(Side.FRONT)
		var spawner: CustomerSpawner = null
		if front != null:
			spawner = front.get_node_or_null("CustomerSpawner") as CustomerSpawner
		if spawner != null:
			for customer in spawner.active_customers:
				if is_instance_valid(customer):
					customer.restore_patience_fraction(1.0)
	minigame_finished.emit(won)


## Avanza solo cuando se va a abrir un minijuego. El sorteo decide cuándo.
func next_minigame_scene() -> PackedScene:
	if selected_level == null:
		return null
	var scenes := selected_level.minigame_scenes.filter(func(scene: PackedScene) -> bool: return scene != null)
	if scenes.is_empty():
		return null
	var index := _minigame_cursor % scenes.size()
	_minigame_cursor = (index + 1) % scenes.size()
	return scenes[index]


## El aviso explicativo pertenece al perfil y se conserva al repetir niveles.
func has_seen_minigame_intro(intro_key: String) -> bool:
	return bool(_seen_minigame_intros.get(intro_key, false))


## El diálogo corresponde exclusivamente al primer nivel que incluye esta escena.
## Se consulta el catálogo en orden para respetar los cambios futuros de pools.
func should_show_minigame_intro(scene: PackedScene, intro_key: String) -> bool:
	if scene == null or selected_level == null or has_seen_minigame_intro(intro_key):
		return false
	for level in get_levels():
		if level == null:
			continue
		for candidate in level.minigame_scenes:
			if candidate != null and candidate.resource_path == scene.resource_path:
				return level.level_id == selected_level.level_id
	return false


## Se registra después de cerrar la explicación, no al comenzar a mostrarla.
func mark_minigame_intro_seen(intro_key: String) -> void:
	_seen_minigame_intros[intro_key] = true
	_save_progress()

## Sortea una vez por pedido completado, con la probabilidad fija del nivel.
func roll_minigame_after_customer_departure() -> void:
	if not _attempt_active or not day_running or minigame_active or selected_level == null \
	or selected_level.minigame_scenes.is_empty() or _minigame_protection_remaining > 0.0 or _early_goal_reached():
		return
	if randf() < selected_level.minigame_chance:
		minigame_active = true
		minigame_requested.emit()


## Indica si el saldo supera la meta por más de $6, antes de cobrar la renta.
func meets_surplus_star_threshold(amount: int) -> bool:
	var goal := selected_level.money_goal if selected_level != null else 0
	return amount > goal + 6


## Victoria da tres estrellas: pierde una por cordura incompleta y otra si el
## saldo no supera la meta por más de $6. Una derrota siempre obtiene cero.
func _calculate_stars(won: bool, current_sanity_damage: int, goal_money: int) -> int:
	if not won:
		return 0
	var stars := 3
	if current_sanity_damage > 0:
		stars -= 1
	if not meets_surplus_star_threshold(goal_money):
		stars -= 1
	return stars

## Liquida el día: cobra la renta (puede dejar saldo negativo = deuda) y
## publica el resumen en `last_settlement`. Devuelve ese mismo resumen.
## Lo llama `main.gd` al recibir `day_ended`.
func end_day() -> Dictionary:
	stop_day()
	_attempt_active = false
	_boss_settlement_pending = false
	var rent := _rent_cost()
	# La meta se evalúa con el mismo saldo que mostró el HUD durante el día.
	var goal_money := money
	var debt := maxi(rent - money, 0)
	money -= rent
	money_changed.emit(money)
	# El banco recibe ingresos reales: ventas menos compras y renta, sin capital inicial.
	var net_earnings := goal_money - _starting_money() - rent
	last_settlement = {
		"earnings": day_earnings,
		"rent": rent,
		"net_earnings": net_earnings,
		"balance": money,
		"debt": debt,
		"customers_served": customers_served,
		"customers_lost": customers_lost,
		"mistakes": mistakes,
		"sanity_damage": sanity_damage,
		"sanity_defeat": _sanity_defeat,
		# Sin pagos, la saladez no baja: superar el umbral indica que pidió dinero.
		"monkey_unpaid": salinity > MONKEY_SALINITY_THRESHOLD and not _monkey_paid_this_day,
	}
	if selected_level != null:
		var level_id := selected_level.level_id
		var won := not _sanity_defeat and goal_money >= selected_level.money_goal
		var stars := _calculate_stars(won, sanity_damage, goal_money)
		_boss_settlement_pending = won and level_id == "level_5"
		if _boss_settlement_pending:
			# Conserva el HP con el que se entró al jefe para reiniciar únicamente esa fase.
			last_settlement["boss_retry_damage"] = sanity_damage
		best_earnings[level_id] = maxi(int(best_earnings.get(level_id, 0)), day_earnings)
		if not _boss_settlement_pending:
			best_stars[level_id] = maxi(int(best_stars.get(level_id, 0)), stars)
		if won and not _boss_settlement_pending:
			completed_levels[level_id] = true
			# El banco recibe solo ganancias netas de niveles superados.
			bank_money += maxi(net_earnings, 0)
		_active_checkpoint.clear()
		last_settlement["won"] = won
		last_settlement["stars"] = stars
		last_settlement["goal"] = selected_level.money_goal
		last_settlement["goal_progress"] = goal_money
		last_settlement["bank"] = bank_money
		_save_progress()

	day_settled.emit(day_earnings, rent, money)
	return last_settlement


## El jefe usa el mismo HP de la jornada, aunque su temporizador ya haya terminado.
func record_boss_damage(amount: int) -> void:
	if not _boss_settlement_pending or selected_level == null:
		return
	sanity_damage = mini(sanity_damage + maxi(amount, 0), selected_level.max_mistakes)
	_sanity_defeat = sanity_damage >= selected_level.max_mistakes
	sanity_changed.emit(sanity_damage)


## Registra la victoria y acredita el banco solo cuando se supera la fase final.
func complete_boss_phase(won: bool) -> void:
	if not _boss_settlement_pending or selected_level == null:
		return
	_boss_settlement_pending = false
	var level_id := selected_level.level_id
	var goal_progress := int(last_settlement.get("goal_progress", 0))
	var stars := _calculate_stars(won, sanity_damage, goal_progress)
	best_stars[level_id] = maxi(int(best_stars.get(level_id, 0)), stars)
	if won:
		completed_levels[level_id] = true
		bank_money += maxi(int(last_settlement.get("net_earnings", 0)), 0)
		last_settlement.erase("boss_retry_damage")
	last_settlement["won"] = won
	last_settlement["sanity_damage"] = sanity_damage
	last_settlement["sanity_defeat"] = _sanity_defeat
	last_settlement["stars"] = stars
	last_settlement["bank"] = bank_money
	_save_progress()

## Reanuda el temporizador desde donde quedó (usado al salir de pausa).
## No resetea dinero ni _day_elapsed.
func resume_day() -> void:
	if _sanity_defeat:
		_on_day_timer_timeout()
		return
	if _day_timer == null:
		return
	var remaining := maxf(_day_duration() - _day_elapsed, 0.0)
	if remaining <= 0.0:
		return
	day_running = true
	_day_timer.start(remaining)
	if _early_goal_reached():
		_finish_at_goal.call_deferred()

func _process(delta: float) -> void:
	if not day_running:
		return
	_day_elapsed += delta
	_minigame_protection_remaining = maxf(_minigame_protection_remaining - delta, 0.0)
	if _power_restore_remaining > 0.0:
		_power_restore_remaining = maxf(_power_restore_remaining - delta, 0.0)
		if _power_restore_remaining == 0.0:
			_activate_salinity_effect_if_ready()
	_autosave_elapsed += delta
	if _autosave_elapsed >= 5.0:
		_autosave_elapsed = 0.0
		save_checkpoint()
	var remaining := maxf(_day_duration() - _day_elapsed, 0.0)
	day_tick.emit(remaining)

func _on_day_timer_timeout() -> void:
	if not _attempt_active or _day_result_pending:
		return
	_day_result_pending = true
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


## Inicia un intento nuevo del siguiente nivel tras una victoria.
func go_to_next_level() -> void:
	var next_level := get_next_level()
	if next_level == null or not is_level_unlocked(next_level) or not is_instance_valid(main):
		return
	select_level(next_level, true)
	main.start_game()


## Descarta el intento del nivel seleccionado y conserva el banco y los desbloqueos.
func restart_level() -> void:
	if not is_instance_valid(main) or selected_level == null or not is_level_unlocked(selected_level):
		return
	if selected_level.level_id == "level_5" and not _attempt_active and not _boss_settlement_pending \
	and not bool(last_settlement.get("won", false)) and last_settlement.has("boss_retry_damage"):
		sanity_damage = int(last_settlement["boss_retry_damage"])
		_sanity_defeat = false
		_boss_settlement_pending = true
		sanity_changed.emit(sanity_damage)
		main.restart_boss_phase()
		return
	select_level(selected_level, true)
	main.start_game()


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
	spawner.first_customer = selected_level.first_customer
	spawner.customer_order_options = selected_level.customer_order_options
	spawner.juice_preference_weight = selected_level.juice_preference_weight
	spawner.spawn_interval = maxf(spawner.spawn_interval, selected_level.min_customer_spawn_interval)
	if spawner.spawn_timer != null:
		spawner.spawn_timer.wait_time = spawner.spawn_interval
	var generator := spawner.order_generator
	if generator == null:
		return
	generator.easy_mode = easy_mode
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

## Orden horizontal jugable: corte/emplatado, clientes y jugos.
const SideOrder: Array = [Side.LEFT, Side.FRONT, Side.BACK]

## Corte y emplatado comparten una vista: cada raíz conserva sus nodos y lógica.
const COMBINED_SCALE := 0.55
const CUT_ORIGIN := Vector2(420.0, 500.0)
const PREP_ORIGIN := Vector2(420.0, 0.0)

var _stations: Dictionary = {}   # Side → Station
var _current_side: int = Side.FRONT

@export var slide_duration: float = 0.25
var _is_animating: bool = false
var _station_generation: int = 0

func setup_stations(stations: Dictionary) -> void:
	_station_generation += 1
	_is_animating = false
	_stations = stations
	# El inventario y los slots de la pila comparten el cupo configurado.
	var combined := _stations.get(Side.LEFT) as CuttingPlatingStation
	warehouse.max_por_item = clampi(combined.prepared_source.slots_per_item, 1, 9) if combined != null else AlmacenPreparados.MAX_POR_ITEM
	warehouse.cupos_preparados.clear()
	if combined != null:
		for food in combined.prepared_source.foods:
			warehouse.cupos_preparados[food.item_id] = combined.prepared_source.capacity_for(food)
	var cut := get_station(Side.LEFT)
	var prep := get_station(Side.RIGHT)
	if not _stations.get(Side.LEFT) is CuttingPlatingStation and is_instance_valid(cut) and is_instance_valid(prep):
		cut.scale = Vector2.ONE * COMBINED_SCALE
		prep.scale = Vector2.ONE * COMBINED_SCALE
		# La imagen de fondo acompaña a las dos estaciones durante el deslizamiento.
		var backdrop := cut.get_node_or_null("Fondo") as Control
		if backdrop != null:
			backdrop.scale = Vector2.ONE / COMBINED_SCALE
			backdrop.position = -CUT_ORIGIN / COMBINED_SCALE
		var prep_backdrop := prep.get_node_or_null("Fondo") as CanvasItem
		if prep_backdrop != null:
			prep_backdrop.hide()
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
	var combined := _stations.get(Side.LEFT) as CuttingPlatingStation
	if is_instance_valid(combined):
		if side == Side.LEFT:
			return combined.cutting
		if side == Side.RIGHT:
			return combined.plating
	return _stations.get(side, null)

func show_side(side: int) -> void:
	side = _combined_side(side)
	for key in _stations:
		var s: Station = _stations[key]
		if is_instance_valid(s):
			s.hide()
			s.position = _station_origin(key)
			_set_interaction_enabled(s, false)

	var target: Station = _stations.get(side, null)
	for station in _visible_stations(side):
		station.show()
		station.position = _station_origin(_side_of_station(station))
		_set_interaction_enabled(station, true)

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
	turn_to_side(Side.BACK)

## Navega directamente a un lado, usando la transición direccional.
## Si ese lado ya está visible o hay una transición en curso, no hace nada.
func turn_to_side(side: int) -> void:
	_transition_to(_combined_side(side))

func _turn(direction: int) -> void:
	var index: int = SideOrder.find(_current_side)
	if index == -1:
		return

	match direction:
		Turn.LEFT:
			_transition_to(SideOrder[posmod(index - 1, SideOrder.size())], -1)
		Turn.RIGHT:
			_transition_to(SideOrder[posmod(index + 1, SideOrder.size())], 1)
		Turn.BACK:
			_transition_to(Side.BACK)


## Derecha y izquierda abren la misma vista; LEFT es su lado canónico.
func _combined_side(side: int) -> int:
	return Side.LEFT if side == Side.RIGHT else side


func _station_origin(side: int) -> Vector2:
	if _stations.get(Side.LEFT) is CuttingPlatingStation:
		return Vector2.ZERO
	match side:
		Side.LEFT: return CUT_ORIGIN
		Side.RIGHT: return PREP_ORIGIN
	return Vector2.ZERO


func _side_of_station(station: Station) -> int:
	for side in _stations:
		if _stations[side] == station:
			return side
	return Side.FRONT


## Mantiene las dos raíces activas juntas sin cambiar get_station() ni sus scripts.
func _visible_stations(side: int) -> Array[Station]:
	var result: Array[Station] = []
	var sides: Array = [Side.LEFT, Side.RIGHT] if side == Side.LEFT else [side]
	for key in sides:
		var station: Station = _stations.get(key, null)
		if is_instance_valid(station):
			result.append(station)
	return result


## La estación destino entra desde su dirección cardinal y desplaza la actual
## hacia el lado opuesto. Los botones y las teclas comparten esta animación.
func _transition_to(next_side: int, horizontal_direction: int = 0) -> void:
	next_side = _combined_side(next_side)
	if _is_animating or next_side == _current_side:
		return
	var current_st: Station = _stations.get(_current_side, null)
	var next_st: Station = _stations.get(next_side, null)

	if not is_instance_valid(next_st) or current_st == next_st:
		return

	_is_animating = true
	var generation := _station_generation

	for station in _visible_stations(_current_side):
		_set_interaction_enabled(station, false)
	for station in _visible_stations(next_side):
		_set_interaction_enabled(station, false)

	# El sentido de la flecha se conserva incluso al cruzar el extremo del carrusel.
	var viewport_width := get_viewport().get_visible_rect().size.x
	if horizontal_direction == 0:
		horizontal_direction = 1 if SideOrder.find(next_side) > SideOrder.find(_current_side) else -1
	var travel := Vector2(viewport_width * horizontal_direction, 0.0)

	var start_pos_next := travel
	var end_pos_current := -travel

	for station in _visible_stations(next_side):
		station.position = _station_origin(_side_of_station(station)) + start_pos_next
		station.show()

	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.set_ease(Tween.EASE_OUT)

	for station in _visible_stations(_current_side):
		tween.tween_property(station, "position", _station_origin(_side_of_station(station)) + end_pos_current, slide_duration)
	for station in _visible_stations(next_side):
		tween.tween_property(station, "position", _station_origin(_side_of_station(station)), slide_duration)

	await tween.finished
	# Al volver al menú, Main libera las estaciones mientras este await espera.
	# También puede haberse iniciado otra partida con un diccionario nuevo.
	if generation != _station_generation:
		return
	if not is_instance_valid(next_st) or next_st.is_queued_for_deletion() \
	or _stations.get(next_side, null) != next_st:
		_is_animating = false
		return

	for station in _visible_stations(_current_side):
		station.hide()
		station.position = _station_origin(_side_of_station(station))

	for station in _visible_stations(next_side):
		_set_interaction_enabled(station, true)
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
