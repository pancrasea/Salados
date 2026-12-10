extends Node2D
class_name CustomerBase

## Base customer behavior; extend this class or attach additional child nodes to specialize it.

## Emitted when the customer's selectable state changes.
signal selected_changed(customer: CustomerBase, selected: bool)
## Emitted whenever patience changes; remaining time is expressed in seconds.
signal patience_changed(customer: CustomerBase, remaining: float)
## Emitted once when patience reaches zero.
signal patience_expired(customer: CustomerBase)
## Emitted when a waiting customer receives an item other than the requested definition.
signal item_rejected(customer: CustomerBase, item: ItemData)
## Emitted after the requested item definition is accepted.
signal item_received(customer: CustomerBase, item: ItemData)
## Emitted when the customer is served successfully.
signal served(customer: CustomerBase)
## Emitted when the customer leaves or is served and can be removed from the scene.
signal finished(customer: CustomerBase)

## Lifecycle states that control whether the customer can be selected or served.
enum State { WAITING, SERVED, LEFT }

## Configuration resource containing this customer's order and patience settings.
@export var customer_data: CustomerData

## Pedido estructurado (plato base + agregados). Tiene prioridad sobre
## CustomerData.requested_item; si es null se usa el modo clásico por ítem.
## Lo asigna CustomerSpawner con un OrderGenerator antes de add_child.
@export var order: OrderData

## Current lifecycle state; only WAITING customers accept interaction.
var state: State = State.WAITING
## Remaining patience in seconds.
var patience_remaining: float = 0.0
## Paciencia máxima en segundos; se asigna en _ready y es de solo lectura.
## El HUD la usa para calcular el ratio de la barra de paciencia.
var patience_max: float = 0.0
## Whether the player currently has this customer selected.
var is_selected: bool = false
## Ratio de paciencia (0.0–1.0) en el momento en que fue atendido.
## Solo válido después de que served se emita; usado para calcular el pago.
var patience_ratio_at_serve: float = 1.0
var _anger_voice_played: bool = false

## Tarjeta de pedido instanciada encima del sprite del cliente (mundo).
## El HUD la usa como referencia para no duplicar datos.
var world_card: Control = null

@onready var selection_area: Area2D = $SelectionArea
@onready var patience_bar: ProgressBar = $PatienceBar
@onready var order_icon_frame: Panel = $OrderIconFrame
@onready var order_icon: TextureRect = $OrderIconFrame/OrderIcon
@onready var order_placeholder: Label = $OrderIconFrame/OrderPlaceholder

## Fila de badges con los agregados del pedido (opción "icono base + badges");
## se crea en runtime porque la escena no la define.
@onready var order_extras_row: HBoxContainer = _create_order_extras_row()

## Etiqueta con la recompensa del cliente, sobre el marco del icono. Se crea en
## runtime porque la escena no la define.
@onready var order_price_label: Label = _create_order_price_label()

var patience_fill_style: StyleBoxFlat

## Escena de la tarjeta de pedido; se carga una sola vez para toda la clase.
const ORDER_CARD_SCENE := preload("res://src/ui/order_card.tscn")


## Initializes patience and connects the scene's selection area.
func _ready() -> void:
	# Each instance needs its own fill style because its patience color changes over time.
	patience_fill_style = patience_bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
	patience_bar.add_theme_stylebox_override("fill", patience_fill_style)

	if customer_data != null:
		var patience := _patience_for(customer_data)
		patience_remaining = maxf(patience, 0.0)
		patience_max = patience_remaining
		patience_bar.max_value = maxf(patience, 0.1)
		# Aplicar textura del arquetipo si está definida en el CustomerData.
		if customer_data.texture != null:
			var visual := get_node_or_null("Visual") as Sprite2D
			if visual != null:
				visual.texture = customer_data.texture
				if customer_data.scale != null:
					visual.scale = customer_data.scale
	else:
		patience_bar.hide()

	# Ocultar los nodos legacy de pedido sobre el personaje; la tarjeta los reemplaza.
	order_icon_frame.hide()
	patience_bar.hide()

	_update_order_display()
	if customer_data != null:
		_update_patience_display()
	selection_area.input_event.connect(_on_selection_area_input_event)
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager != null:
		var effect_signal: Signal = game_manager.get("salinity_effect_changed")
		effect_signal.connect(_on_salinity_effect_changed)

	# Instanciar la tarjeta de pedido en el mundo, encima del sprite del cliente.
	world_card = ORDER_CARD_SCENE.instantiate()
	add_child(world_card)
	# Dibujar el pedido por encima de la carpa y los demás sprites de la estación.
	world_card.z_index = 100
	# Centrar la tarjeta horizontalmente y colocarla sobre la cabeza del cliente.
	# La tarjeta más alta queda centrada y por encima de la cabeza.
	world_card.position = Vector2(-110.0, -375.0)
	world_card.call("setup", self, 0, true)


## Paciencia efectiva: la del arquetipo si la define (> 0); si no, la central
## de `RunBalance.default_patience`. 30 s como último respaldo.
func _patience_for(data: CustomerData) -> float:
	var patience := data.patience_seconds
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager != null:
		if patience <= 0.0:
			var balance: RunBalance = game_manager.get("balance")
			if balance != null:
				patience = balance.default_patience
		var level := game_manager.get("selected_level") as LevelConfig
		if level != null:
			patience = (patience if patience > 0.0 else 30.0) * level.customer_patience_multiplier
		patience = (patience if patience > 0.0 else 30.0) \
			* float(game_manager.call("get_patience_time_multiplier"))
	return patience if patience > 0.0 else 30.0


## Acorta la paciencia restante de clientes ya presentes al comenzar un efecto.
func _on_salinity_effect_changed(effect: LevelEffect) -> void:
	if state != State.WAITING or customer_data == null or effect == null:
		return
	var multiplier := effect.patience_time_multiplier
	patience_remaining *= multiplier
	patience_max *= multiplier
	patience_bar.max_value = maxf(patience_max, 0.1)
	_update_patience_display()
	patience_changed.emit(self, patience_remaining)


## Recupera una fracción de la paciencia máxima solo mientras espera;
## actualiza el aspecto y avisa a las cartillas mediante patience_changed.
func restore_patience_fraction(fraction: float) -> void:
	if state != State.WAITING or customer_data == null or patience_max <= 0.0 or fraction <= 0.0:
		return
	var restored := minf(patience_remaining + patience_max * fraction, patience_max)
	if restored == patience_remaining:
		return
	patience_remaining = restored
	_update_patience_display()
	patience_changed.emit(self, patience_remaining)


## Counts down patience while waiting and emits the leave signals at zero.
func _process(delta: float) -> void:
	if state != State.WAITING or customer_data == null:
		return

	var previous_patience := patience_remaining
	patience_remaining = maxf(patience_remaining - delta, 0.0)
	if patience_remaining != previous_patience:
		_update_patience_display()
		patience_changed.emit(self, patience_remaining)
	if patience_remaining == 0.0:
		state = State.LEFT
		set_selected(false)
		patience_expired.emit(self)
		finished.emit(self)


## Shows the request texture plus the extras badges, or a question-mark
## placeholder until a request is configured.
## Nota: el display visual se hace ahora en el HUD (OrdersPanel); este método
## mantiene la lógica interna de datos pero mantiene los nodos ocultos.
func _update_order_display() -> void:
	var has_order := order != null
	var has_request := customer_data != null and customer_data.requested_item != null

	# Los nodos sobre el personaje siempre permanecen ocultos; la UI vive en el HUD.
	order_icon_frame.hide()
	order_price_label.hide()

	if not (has_order or has_request):
		_rebuild_extras_row([])
		return

	var base: ItemData = order.base if has_order else customer_data.requested_item
	order_icon.texture = base.icon if base != null else null
	order_icon.visible = order_icon.texture != null
	order_placeholder.visible = order_icon.texture == null
	_rebuild_extras_row(order.extras if has_order else [])


## Creates the horizontal container that holds the extras badges, placed
## right above the order frame.
## Nota: se mantiene para que _rebuild_extras_row funcione internamente,
## pero se oculta porque la UI de extras vive en el HUD.
func _create_order_extras_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "OrderExtrasRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.hide()
	add_child(row)
	row.position = Vector2(-40.0, -146.0)
	return row


## Creates the small price label shown above the extras row (over the order
## frame). Adds an outline so it stays readable over any background.
func _create_order_price_label() -> Label:
	var label := Label.new()
	label.name = "OrderPriceLabel"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(0.95, 0.86, 0.62))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	label.position = Vector2(-40.0, -172.0)
	label.custom_minimum_size = Vector2(80.0, 22.0)
	return label


## Rebuilds the extras badges row. Each extra shows its icon, or its first
## letter as fallback when no texture is assigned (useful during prototyping).
## Se acepta Array sin parametrizar para poder pasar el literal [] vacío.
func _rebuild_extras_row(extras: Array) -> void:
	for child in order_extras_row.get_children():
		child.queue_free()
	for extra: ItemData in extras:
		if extra == null:
			continue
		if extra.icon != null:
			var rect := TextureRect.new()
			rect.texture = extra.icon
			rect.custom_minimum_size = Vector2(14.0, 14.0)
			rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			order_extras_row.add_child(rect)
		else:
			var label := Label.new()
			var fallback := tr(extra.name) if extra.name != "" else extra.item_id
			label.text = fallback.substr(0, 1).to_upper() if fallback != "" else "?"
			label.add_theme_font_size_override("font_size", 12)
			order_extras_row.add_child(label)


## Keeps the patience bar value and warning color synchronized with remaining time.
func _update_patience_display() -> void:
	patience_bar.value = patience_remaining
	var patience_ratio := patience_remaining / patience_bar.max_value
	_update_anger_voice(patience_ratio)
	_update_skin_by_patience(patience_ratio)
	if patience_ratio > 0.6:
		patience_fill_style.bg_color = Color("#57b66f")
	elif patience_ratio > 0.3:
		patience_fill_style.bg_color = Color("#e5ae4b")
	else:
		patience_fill_style.bg_color = Color("#df5b52")


## Suena una sola vez al cruzar el umbral de la apariencia enojada; si el
## cliente recupera paciencia, una nueva caída podrá reproducirlo otra vez.
func _update_anger_voice(ratio: float) -> void:
	if ratio > 0.3:
		_anger_voice_played = false
	elif not _anger_voice_played and state == State.WAITING and customer_data != null:
		_anger_voice_played = true
		if customer_data.angry_voice_gender == 1:
			AudioManager.play_sound(AudioManager.SFX.ANGRY_WOMAN)
		else:
			AudioManager.play_sound(AudioManager.SFX.ANGRY_MAN)


## Elige la variante con el umbral más bajo que ya alcanzó el cliente.
func _update_skin_by_patience(ratio: float) -> void:
	if customer_data == null:
		return
	var visual := get_node_or_null("Visual") as Sprite2D
	if visual == null:
		return
	var selected: Texture2D = customer_data.texture
	var threshold := 2.0
	for variant in customer_data.skin_variants:
		if variant != null and variant.texture != null and ratio <= variant.at_or_below_ratio \
		and variant.at_or_below_ratio < threshold:
			selected = variant.texture
			threshold = variant.at_or_below_ratio
	if customer_data.skin_variants.is_empty() and customer_data.texture_alt != null and ratio <= 0.3:
		selected = customer_data.texture_alt
	if selected != null:
		visual.texture = selected


## Selects only customers who are still waiting.
func set_selected(selected: bool) -> void:
	var next_selected := selected and state == State.WAITING
	if is_selected == next_selected:
		return
	is_selected = next_selected
	selected_changed.emit(self, is_selected)


## Chequeo no mutante: ¿aceptaría este ítem? Usa el mismo criterio que
## `receive_item` (pedido estructurado por clave canónica; modo clásico por
## igualdad de referencia con CustomerData.requested_item). Lo usa el resaltado
## de destinos al arrastrar (ver BaseItem).
func can_receive(item: ItemData) -> bool:
	if state != State.WAITING or customer_data == null:
		return false
	if order != null:
		return order.matches(item)
	return customer_data.requested_item != null and item == customer_data.requested_item


## Pago efectivo:
## - Suma el price de los prepared_ingredients + extras del pedido.
## - Si use_minimum_reward está activo y el resultado es menor que
##   customer_data.reward, se devuelve customer_data.reward como piso.
## - Pedidos individuales (standalone) respetan standalone_reward_cap.
func reward_for_order() -> int:
	if customer_data == null:
		return 0
	if order == null:
		return customer_data.reward

	var game_manager := get_node_or_null("/root/GameManager")
	var level: LevelConfig = null
	if game_manager != null:
		level = game_manager.get("selected_level") as LevelConfig

	var multiplier := level.ingredient_price_multiplier if level != null else 1.0

	# Pedido individual: sin ingredientes preparados
	if level != null and level.standalone_pool.has(order.base):
		var base_price := int(round(order.base.price * multiplier)) if order.base != null else 0
		var cap := level.standalone_reward_cap
		return mini(maxi(base_price, 0), cap)

	# Pedido compuesto: suma preparados + extras
	var total := 0
	for ingredient in order.prepared_ingredients:
		if ingredient != null:
			total += int(round(ingredient.price * multiplier))
	for extra in order.extras:
		if extra != null:
			total += int(round(extra.price * multiplier))

	# Piso por reward del arquetipo
	if level != null and level.use_minimum_reward:
		total = maxi(total, customer_data.reward)

	return maxi(total, 0)


## Accepts an item while this customer is still waiting; selection is NOT
## required, any customer in the row can receive its order. With a
## structured order it compares canonical keys (ItemData.recipe_key vs
## OrderData.key); otherwise it falls back to the legacy exact-reference
## check against CustomerData.requested_item.
## Returns true when the customer is served, otherwise false.
func receive_item(item: ItemData) -> bool:
	if state != State.WAITING or customer_data == null:
		return false
	if order != null:
		if not order.matches(item):
			item_rejected.emit(self, item)
			return false
	else:
		if customer_data.requested_item == null:
			return false
		if item != customer_data.requested_item:
			item_rejected.emit(self, item)
			return false

	state = State.SERVED
	set_selected(false)
	# Guardar el ratio de paciencia para el cálculo del pago escalonado.
	patience_ratio_at_serve = patience_remaining / maxf(patience_bar.max_value, 0.1)
	item_received.emit(self, item)
	served.emit(self)
	finished.emit(self)
	return true


## Toggles selection on a left-click inside the customer collision shape.
func _on_selection_area_input_event(
	_viewport: Viewport,
	event: InputEvent,
	_shape_idx: int
) -> void:
	if event is InputEventMouseButton \
	and event.button_index == MOUSE_BUTTON_LEFT \
	and event.pressed:
		set_selected(not is_selected)
