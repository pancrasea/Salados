extends CanvasLayer

## HUD de juego: muestra el dinero actual, el tiempo restante del día y un
## panel de información de la sección visible. El panel cambia según la
## estación: precios de platos en la principal, stock de materia prima en la
## Sección 2 (corte/desmenuce) y stock de preparados en la Sección 3
## (preparación). Se instancia en main.tscn como hijo permanente y se
## muestra/oculta junto con la sesión de juego.
##
## También muestra el panel de pedidos activos: hasta 3 tarjetas (OrderCard)
## que el spawner de clientes alimenta vía `register_spawner(spawner)`.

## Valores de GameManager.Side (FRONT, LEFT, RIGHT, BACK) repetidos como
## constantes locales para no depender del identificador global GameManager en
## arranques headless con `--script`.
const SIDE_FRONT: int = 0
const SIDE_LEFT: int = 1
const SIDE_RIGHT: int = 2

## Escena de tarjeta de pedido; se instancia en runtime según los clientes activos.
const ORDER_CARD_SCENE := preload("res://src/ui/order_card.tscn")
const HP_WARNING_TEXTURES: Array[Texture2D] = [
	preload("res://assets/sprites/ui/luxxo_bravo_1.png"),
	preload("res://assets/sprites/ui/luxxo_bravo_2.png"),
	preload("res://assets/sprites/ui/luxxo_bravo_3.png"),
]
const HP_WARNING_ENTRY_DURATION := 0.35

@onready var money_label: Label = %MoneyLabel
@onready var timer_label: Label = %TimerLabel
@onready var goal_label: Label = %GoalLabel
@onready var day_label: Label = %DayLabel
@onready var day_money_progress: ProgressBar = %DayMoneyProgress
@onready var salinity_bar: TextureProgressBar = %SalinityBar
@onready var salinity_value: Label = %SalinityValue
@onready var salinity_effect: Label = %SalinityEffect
const HEALTH_BAR_SCRIPT := preload("res://src/ui/hud_health_bar.gd")
@onready var patience_bar: HEALTH_BAR_SCRIPT = %PatienceBar
@onready var _hp_warning_layer: CanvasLayer = $HpWarningLayer
@onready var _hp_warning: TextureRect = $HpWarningLayer/HpWarningAnchor/HpWarning
@onready var _hp_warning_echoes: Node2D = $HpWarningLayer/HpWarningAnchor/Echoes
@onready var info_panel: PanelContainer = $InfoPanel
@onready var info_list: VBoxContainer = $InfoPanel/InfoList
@onready var hint_label: Label = $HintLabel
@onready var objective_banner: PanelContainer = $ObjectiveBanner
@onready var _debug_goal: Button = $DebugGoal

## Contenedor de tarjetas de pedido (añadido en hud.tscn).
@onready var orders_panel: HBoxContainer = $OrdersPanel

## Emitida cuando el banner de objetivo termina de ocultarse (por timer o clic).
## CustomerSpawner la escucha para empezar a generar clientes.
signal objective_banner_closed
var _banner_timer: SceneTreeTimer = null
var _hp_warning_trigger_hp: int = 0
var _hp_warning_tween: Tween
var _pause_only := false

## Autoload GameManager. Se resuelve por ruta en vez del identificador global
## para poder cargar el HUD en arranques headless con `--script`.
var _game_manager: Node = null


func _ready() -> void:
	# La capa del aviso es independiente y debe ocultarse junto con el HUD.
	visibility_changed.connect(_sync_hp_warning_layer)
	_sync_hp_warning_layer()
	_game_manager = get_node_or_null("/root/GameManager")
	if _game_manager == null:
		return
	_debug_goal.pressed.connect(_on_debug_goal_pressed)
	var money_signal: Signal = _game_manager.get("money_changed")
	money_signal.connect(_on_money_changed)
	var day_signal: Signal = _game_manager.get("day_tick")
	day_signal.connect(_on_day_tick)
	var station_signal: Signal = _game_manager.get("station_changed")
	station_signal.connect(_on_station_changed)
	var salinity_signal: Signal = _game_manager.get("salinity_changed")
	salinity_signal.connect(_on_salinity_changed)
	var sanity_signal: Signal = _game_manager.get("sanity_changed")
	sanity_signal.connect(_on_sanity_changed)
	var mistake_hp_signal: Signal = _game_manager.get("hp_lost_from_mistake")
	mistake_hp_signal.connect(_show_hp_warning_for_mistake)
	var effect_signal: Signal = _game_manager.get("salinity_effect_changed")
	effect_signal.connect(_on_salinity_effect_changed)
	_on_salinity_changed(float(_game_manager.get("salinity")))
	_on_sanity_changed(int(_game_manager.get("sanity_damage")))
	_on_salinity_effect_changed(_game_manager.get("active_salinity_effect") as LevelEffect)
	_on_money_changed(int(_game_manager.get("money")))
	_connect_inventarios()
	_refresh_info()
	_update_hint(int(_game_manager.call("current_side")))
	_update_orders_panel_visibility(int(_game_manager.call("current_side")))


## Conecta los inventarios globales para refrescar el stock cuando cambia.
func _connect_inventarios() -> void:
	for clave in ["materia_prima", "warehouse"]:
		var inventario := _game_manager.get(clave) as Inventario
		if inventario != null:
			inventario.inventario_actualizado.connect(_on_inventory_changed)


func _on_money_changed(new_amount: int) -> void:
	money_label.text = "$%d" % new_amount
	_update_goal()


## La segunda fase conserva la pausa y la vida, sin los datos de la jornada liquidada.
func set_pause_only(enabled: bool) -> void:
	_pause_only = enabled
	$PatiencePanel.show()
	$PatiencePanel/DayProgress.visible = not enabled
	if enabled:
		info_panel.hide()
		objective_banner.hide()
		hint_label.hide()
	_on_salinity_changed(float(_game_manager.get("salinity")))
	_update_goal()
	_update_orders_panel_visibility(int(_game_manager.call("current_side")))
	_sync_hp_warning_layer()


## La meta usa el saldo disponible; los gastos, como el mono, bajan el progreso.
func _update_goal() -> void:
	var level: LevelConfig = _game_manager.get("selected_level") if _game_manager != null else null
	goal_label.visible = level != null
	day_label.visible = level != null
	_debug_goal.visible = not _pause_only and OS.is_debug_build() and level != null and level.goal_ends_day
	if level != null:
		var earned := int(_game_manager.get("money"))
		day_label.text = tr("HUD_DAY").format({"number": level.level_id.trim_prefix("level_").to_int()})
		goal_label.text = tr("LEVEL_DETAIL_GOAL").format({"amount": level.money_goal})
		day_money_progress.max_value = maxi(level.money_goal, 1)
		day_money_progress.value = clampi(earned, 0, maxi(level.money_goal, 1))
		var amount_color := Color("#8e1005")
		if _game_manager.call("meets_surplus_star_threshold", earned):
			amount_color = Color("#18713b")
		elif earned >= level.money_goal:
			amount_color = Color("#986000")
		money_label.add_theme_color_override("font_color", amount_color)


func _on_debug_goal_pressed() -> void:
	_game_manager.call("debug_set_money_below_goal")


## Refleja el porcentaje del intento activo en la barra vertical.
func _on_salinity_changed(value: float) -> void:
	var level: LevelConfig = _game_manager.get("selected_level") if _game_manager != null else null
	$SalinityPanel.visible = not _pause_only and (level == null or level.salinity_enabled)
	$SalinityPanel/Title.text = tr("HUD_SALINITY")
	salinity_bar.value = value
	salinity_value.text = "%d%%" % roundi(value)


## La barra muestra HP restante; atender clientes recupera una unidad.
func _on_sanity_changed(damage: int) -> void:
	var level: LevelConfig = _game_manager.get("selected_level") if _game_manager != null else null
	var limit := level.max_mistakes if level != null else 10
	var hp := maxi(limit - damage, 0)
	$PatiencePanel.show()
	patience_bar.set_health(hp, limit)
	if _hp_warning_trigger_hp > 0 and (hp == 0 or hp > _hp_warning_trigger_hp):
		_clear_hp_warning()


func _sync_hp_warning_layer() -> void:
	_hp_warning_layer.visible = visible and not _pause_only
	if not visible or _pause_only:
		_clear_hp_warning()


## Un aviso nuevo, una curación o un cambio de pantalla cancela el efecto anterior.
func _clear_hp_warning() -> void:
	_hp_warning_trigger_hp = 0
	if _hp_warning_tween != null and _hp_warning_tween.is_valid():
		_hp_warning_tween.kill()
	_hp_warning.hide()
	for echo in _hp_warning_echoes.get_children():
		echo.hide()
		echo.queue_free()


## Los tres avisos solo reaccionan a errores que dejan el HP en un umbral.
func _show_hp_warning_for_mistake(hp: int) -> void:
	var stage := 0
	match hp:
		9: stage = 1
		6: stage = 2
		3: stage = 3
	if stage == 0:
		return
	_clear_hp_warning()
	_hp_warning_trigger_hp = hp
	_hp_warning.texture = HP_WARNING_TEXTURES[stage - 1]
	_hp_warning.scale = Vector2.ONE * 2.0
	_hp_warning.modulate.a = 0.0
	_hp_warning.show()
	# Las variantes largas ya incluyen su pitch para ajustar la duración por separado.
	match stage:
		1: AudioManager.play_sound(AudioManager.SFX.ANGRY_WOMAN, -1.0, 0.75)
		2: AudioManager.play_sound(AudioManager.SFX.LUXXO_GROWL_2)
		3: AudioManager.play_sound(AudioManager.SFX.HORN)
	_hp_warning_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# El zoom usa el pivote sobre Lucho para simular profundidad en el mismo sitio.
	_hp_warning_tween.tween_property(_hp_warning, "scale", Vector2.ONE, HP_WARNING_ENTRY_DURATION)
	_hp_warning_tween.parallel().tween_property(_hp_warning, "modulate:a", 1.0, HP_WARNING_ENTRY_DURATION)
	_hp_warning_tween.tween_callback(_burst_hp_warning)
	_hp_warning_tween.tween_interval(3.0)
	_hp_warning_tween.tween_property(_hp_warning, "modulate:a", 0.0, 0.3)
	_hp_warning_tween.tween_callback(_hp_warning.hide)


## Reutiliza el arte completo del aviso activo en tres ecos sin texto añadido.
func _burst_hp_warning() -> void:
	for index in range(3):
		var echo := Sprite2D.new()
		echo.texture = _hp_warning.texture
		echo.centered = false
		var base_scale := _hp_warning.size.x / echo.texture.get_width()
		# El mismo pivote mantiene toda la expansión dentro del límite de 1.30.
		echo.position = _hp_warning.position + _hp_warning.pivot_offset
		echo.offset = -_hp_warning.pivot_offset / base_scale
		echo.scale = Vector2.ONE * base_scale
		echo.modulate.a = 0.4
		_hp_warning_echoes.add_child(echo)
		var duration := 0.18 + index * 0.04
		var expansion := 1.18 + index * 0.06
		var tween := echo.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(echo, "scale", Vector2.ONE * base_scale * expansion, duration)
		tween.tween_property(echo, "modulate:a", 0.0, duration)
		tween.chain().tween_callback(echo.queue_free)


## Muestra el nombre del efecto elegido al llegar al umbral.
func _on_salinity_effect_changed(effect: LevelEffect) -> void:
	salinity_effect.visible = effect != null
	if effect != null:
		salinity_effect.text = tr("HUD_SALINITY_EFFECT").format({
			"effect": tr(effect.title_key)
		})


func _on_day_tick(seconds_remaining: float) -> void:
	var mins: int = int(seconds_remaining) / 60
	var secs: int = int(seconds_remaining) % 60
	timer_label.text = "%02d:%02d" % [mins, secs]
	# Aviso de presión de tiempo: ámbar cerca del final y rojo (parpadeante) en
	# los últimos 10 s, para que el jugador sienta la urgencia.
	if seconds_remaining <= 10.0:
		timer_label.add_theme_color_override("font_color", Color("#8e1005"))
		timer_label.modulate.a = 0.45 + 0.55 * absf(sin(Time.get_ticks_msec() / 180.0))
	elif seconds_remaining <= 30.0:
		timer_label.add_theme_color_override("font_color", Color("#986000"))
		timer_label.modulate.a = 1.0
	else:
		timer_label.add_theme_color_override("font_color", Color("#472700"))
		timer_label.modulate.a = 1.0


func _on_inventory_changed(_item: ItemData, _cantidad: int) -> void:
	_refresh_info()


func _on_station_changed(side: int) -> void:
	_refresh_info()
	_update_hint(side)
	# En la estación principal los pedidos se ven encima de cada cliente.
	# En las demás estaciones se muestran en el panel del HUD.
	_update_orders_panel_visibility(side)


## Muestra el OrdersPanel solo cuando no estamos en la estación principal.
func _update_orders_panel_visibility(side: int) -> void:
	if orders_panel == null:
		return
	var on_front := (side == SIDE_FRONT)
	# En FRONT: tarjetas del mundo visibles, panel del HUD oculto.
	# En otras: tarjetas del mundo ocultas (la estación no se ve), panel del HUD visible.
	orders_panel.visible = not _pause_only and (not on_front) and orders_panel.get_child_count() > 0


## Solo la vista de preparación separada muestra una indicación fija.
func _update_hint(side: int) -> void:
	if hint_label == null:
		return
	hint_label.text = tr("HUD_HINT_RIGHT") if side == SIDE_RIGHT else ""
	hint_label.visible = not _pause_only and hint_label.text != ""


## Muestra el banner de objetivo al empezar la partida y lo cierra solo.
func show_objective_banner() -> void:
	if objective_banner == null:
		return
	objective_banner.modulate = Color(1.0, 1.0, 1.0, 0.0)
	objective_banner.show()
	var tween := create_tween()
	tween.tween_property(objective_banner, "modulate:a", 1.0, 0.35)
	if is_instance_valid(_banner_timer) and _banner_timer.timeout.is_connected(_hide_objective_banner):
		_banner_timer.timeout.disconnect(_hide_objective_banner)
	_banner_timer = get_tree().create_timer(8.0)
	_banner_timer.timeout.connect(_hide_objective_banner)


func _hide_objective_banner() -> void:
	if objective_banner == null or not objective_banner.visible:
		return
	var tween := create_tween()
	tween.tween_property(objective_banner, "modulate:a", 0.0, 0.3)
	tween.tween_callback(objective_banner.hide)
	tween.tween_callback(func () -> void: objective_banner_closed.emit())


func _on_objective_banner_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_hide_objective_banner()


## Reconstruye el panel con la información de la sección visible. Se llama al
## entrar, al girar de estación y cada vez que cambia un inventario.
func _refresh_info() -> void:
	info_list.visible = false
	#for child in info_list.get_children():
		#info_list.remove_child(child)
		#child.queue_free()
	#if _game_manager == null:
		#info_panel.visible = false
		#return
	#var balance: RunBalance = _game_manager.get("balance")
	#if balance == null:
		#info_panel.visible = false
		#return
	#match int(_game_manager.call("current_side")):
		#SIDE_FRONT:
			#_build_precios(balance)
		#SIDE_LEFT:
			#_build_materia_prima(balance)
		#SIDE_RIGHT:
			#_build_preparados(balance)
	#info_panel.visible = info_list.get_child_count() > 0


## Estación principal: precio de cada plato/producto final.
func _build_precios(balance: RunBalance) -> void:
	if balance.platos_catalogo.is_empty():
		return
	var level := _game_manager.get("selected_level") as LevelConfig
	_add_section(tr("HUD_PRICE_SECTION"))
	for item in balance.platos_catalogo:
		if item == null:
			continue
		var price := level.get_item_price(item) if level != null else item.price
		_add_row(tr("HUD_PRICE_ROW").format({"item": _nombre(item), "price": price}))


## Sección 2 (corte/desmenuce): unidades restantes de crudos y su cupo diario.
func _build_materia_prima(balance: RunBalance) -> void:
	var materia: Inventario = _game_manager.get("materia_prima")
	_add_section(tr("HUD_RAW_SECTION"))
	for limite in balance.stock_limits:
		if limite == null or limite.item == null:
			continue
		var actual: int = materia.cantidad_de(limite.item) if materia != null else 0
		_add_row(tr("HUD_STOCK_ROW").format({"item": _nombre(limite.item), "current": actual, "limit": limite.daily_limit}))


## Sección 3 (preparación): unidades disponibles de ingredientes preparados.
func _build_preparados(balance: RunBalance) -> void:
	var almacen: Inventario = _game_manager.get("warehouse")
	_add_section(tr("HUD_PREPARED_SECTION"))
	for item in balance.preparados_catalogo:
		if item == null:
			continue
		var actual: int = almacen.cantidad_de(item) if almacen != null else 0
		_add_row(tr("HUD_COUNT_ROW").format({"item": _nombre(item), "count": actual}))


func _add_section(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 36)
	label.add_theme_color_override("font_color", Color(0.89, 0.78, 0.53))
	info_list.add_child(label)


func _add_row(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", Color(0.9, 0.92, 0.9))
	info_list.add_child(label)


## Nombre visible del ítem (cae al item_id si no tiene nombre).
func _nombre(item: ItemData) -> String:
	return tr(item.name) if item.name != "" else item.item_id


## Registra el CustomerSpawner cuyas órdenes se mostrarán en el panel.
## Conecta `customers_changed` para reconstruir las tarjetas cuando la fila cambia.
## Llamar desde main.gd tras instanciar la estación principal.
func register_spawner(spawner: CustomerSpawner) -> void:
	if spawner == null:
		return
	spawner.customers_changed.connect(_on_customers_changed)
	# Construir las tarjetas con los clientes que ya estén en la fila (si hay).
	_on_customers_changed(spawner.active_customers.duplicate())


## Reconstruye el panel de tarjetas cada vez que la fila de clientes cambia.
## `customers` es una copia del array de activos del spawner (puede estar vacío).
func _on_customers_changed(customers: Array) -> void:
	if orders_panel == null:
		return
	# Limpiar tarjetas anteriores desconectando sus señales primero.
	for child in orders_panel.get_children():
		orders_panel.remove_child(child)
		child.queue_free()
	# Crear una tarjeta por cliente activo, en orden de llegada (izquierda → derecha).
	for i in customers.size():
		var customer := customers[i] as CustomerBase
		if customer == null or not is_instance_valid(customer):
			continue
		var card := ORDER_CARD_SCENE.instantiate()
		orders_panel.add_child(card)
		# setup() necesita que el nodo esté en el árbol (para _ready del card).
		card.setup(customer, i)
	# Respetar visibilidad: solo mostrar si no estamos en la estación principal.
	var side := SIDE_FRONT
	if _game_manager != null:
		side = int(_game_manager.call("current_side"))
	_update_orders_panel_visibility(side)


func _on_pause_button_pressed() -> void:
	## Delega la pausa al MenuPause que vive en main.tscn bajo PauseLayer.
	## Se resuelve por ruta para no depender del identificador global GameManager
	## ni de una referencia directa entre nodos de distintas escenas.
	var menu_pause := get_node_or_null("/root/Main/PauseLayer/MenuPause")
	if menu_pause != null:
		menu_pause.call("_pause_game")
