extends PanelContainer
## Tarjeta compartida por HUD y cliente. Orden visual: jugo, ingredientes con
## encebollado y toppings. El HUD agranda los pedidos y omite el precio.
## Se actualiza via `setup(customer, index)` después de add_child.

## Referencia al cliente que representa esta tarjeta.
var _customer: CustomerBase = null

## Nodos internos — se resuelven en setup() una vez el nodo ya está en el árbol.
var _prepared_row: HBoxContainer = null
var _juice_row: HBoxContainer = null
var _order_row: HBoxContainer = null
var _order_icon: TextureRect = null
var _order_placeholder: Label = null
var _extras_row: HBoxContainer = null
var _patience_bar: ProgressBar = null
var _price_label: Label = null
var _patience_style: StyleBoxFlat = null
var _world_card: bool = false
var _world_card_width := 0.0


## Vincula esta tarjeta a un cliente; `world_card` distingue la tarjeta del
## cliente de la tarjeta ampliada que se muestra en otras estaciones.
## Debe llamarse DESPUÉS de add_child para que los nodos estén disponibles.
func setup(customer: CustomerBase, _index: int, world_card: bool = false) -> void:
	_disconnect_previous()

	# Resolver nodos la primera vez (o si aún no se han resuelto).
	if _prepared_row == null:
		_juice_row         = $VBox/JuiceRow
		_prepared_row      = $VBox/IngredientsRow
		_order_row         = $VBox/OrderRow
		_order_icon        = $VBox/OrderRow/OrderIcon
		_order_placeholder = $VBox/OrderRow/OrderPlaceholder
		_extras_row        = $VBox/ExtrasRow
		_patience_bar      = $VBox/PatienceBar
		_price_label       = $VBox/PriceLabel
		# Duplicar estilo del fill para mutar color individualmente.
		_patience_style = _patience_bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
		_patience_bar.add_theme_stylebox_override("fill", _patience_style)
	if world_card and not _world_card:
		_world_card = true
	elif not _world_card:
		# Tarjetas fuera de despacho al 80%; el alto sigue las filas visibles.
		custom_minimum_size = Vector2(156.0, 0.0)
		_order_icon.custom_minimum_size = Vector2(58.0, 58.0)
		_order_placeholder.custom_minimum_size = Vector2(58.0, 58.0)
		_order_placeholder.add_theme_font_size_override("font_size", 34)
		$VBox.add_theme_constant_override("separation", 3)

	_customer = customer
	var base := customer.pending_order_base()
	_rebuild_prepared(customer.order.prepared_ingredients if customer.order != null and base != null else [])

	# ── Icono base ──────────────────────────────────────────────────────────
	# Un pedido de jugo solo también debe comenzar por el jugo.
	$VBox.move_child(_order_row, 0 if base != null and base.item_id == "jugo_naranja" else 2)
	_order_row.visible = base != null or customer.order == null

	if base != null and base.icon != null:
		_order_icon.texture = base.icon
		_order_icon.show()
		_order_placeholder.hide()
	else:
		_order_icon.texture = null
		_order_icon.hide()
		_order_placeholder.show()

	# ── Extras ──────────────────────────────────────────────────────────────
	_rebuild_extras(customer.pending_order_extras())

	# ── Precio ──────────────────────────────────────────────────────────────
	if customer.customer_data != null and _world_card:
		_price_label.text = "$%d" % customer.reward_for_order()
		_price_label.show()
	else:
		_price_label.hide()

	if _world_card:
		_fit_world_card.call_deferred()

	# ── Paciencia ────────────────────────────────────────────────────────────
	_patience_bar.max_value = maxf(customer.patience_max, 0.1)
	_patience_bar.value = customer.patience_remaining
	_update_patience_color(customer.patience_remaining / maxf(customer.patience_max, 0.1))

	# Conectar señal de paciencia para actualizar la barra en tiempo real.
	if not customer.patience_changed.is_connected(_on_patience_changed):
		customer.patience_changed.connect(_on_patience_changed)
	customer.order_progress_changed.connect(_on_order_progress_changed)


func _on_order_progress_changed() -> void:
	setup(_customer, 0, _world_card)


## Ajusta la tarjeta tras actualizar sus filas y la mantiene centrada sobre el cliente.
func _fit_world_card() -> void:
	# Conserva el ancho alcanzado inicialmente aunque se oculten filas por entregas parciales.
	custom_minimum_size = Vector2(maxf(_world_card_width, 220.0 if _extras_row.visible else 0.0), 265.0 if _extras_row.visible else 0.0)
	reset_size()
	_world_card_width = maxf(_world_card_width, size.x)
	position.x = -size.x * 0.5


## Desconecta las señales del cliente anterior para evitar callbacks huérfanos.
func _disconnect_previous() -> void:
	if _customer == null or not is_instance_valid(_customer):
		return
	if _customer.patience_changed.is_connected(_on_patience_changed):
		_customer.patience_changed.disconnect(_on_patience_changed)
	if _customer.order_progress_changed.is_connected(_on_order_progress_changed):
		_customer.order_progress_changed.disconnect(_on_order_progress_changed)


## Fila superior del encebollado: muestra las tres unidades, incluso repetidas.
func _rebuild_prepared(ingredients: Array) -> void:
	for child in _prepared_row.get_children():
		_prepared_row.remove_child(child)
		child.queue_free()
	var prepared: Array[ItemData] = []
	for ingredient: ItemData in ingredients:
		prepared.append(ingredient)
	for ingredient in OrderData.sorted_prepared_ingredients(prepared):
		if ingredient == null or ingredient.icon == null:
			continue
		var icon := TextureRect.new()
		icon.texture = ingredient.icon
		icon.custom_minimum_size = Vector2(60.0, 60.0) if _world_card else Vector2(36.0, 36.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_prepared_row.add_child(icon)
	_prepared_row.visible = _prepared_row.get_child_count() > 0


## Separa el jugo de los toppings para conservar el orden en ambas vistas.
func _rebuild_extras(extras: Array) -> void:
	for row in [_juice_row, _extras_row]:
		for child in row.get_children():
			row.remove_child(child)
			child.queue_free()
	for extra: ItemData in extras:
		if extra == null:
			continue
		var row: HBoxContainer = _juice_row if extra.item_id == "jugo_naranja" else _extras_row
		if extra.icon != null:
			var rect := TextureRect.new()
			rect.texture = extra.icon
			rect.custom_minimum_size = Vector2(40.0, 40.0) if _world_card else Vector2(36.0, 36.0)
			rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(rect)
		else:
			var label := Label.new()
			var fallback := tr(extra.name) if extra.name != "" else extra.item_id
			label.text = fallback.substr(0, 1).to_upper() if fallback != "" else "?"
			label.add_theme_font_size_override("font_size", 13 if _world_card else 16)
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(label)
	_juice_row.visible = _juice_row.get_child_count() > 0
	_extras_row.visible = _extras_row.get_child_count() > 0


## Actualiza la barra de paciencia en tiempo real con la señal del cliente.
func _on_patience_changed(_customer_ref: CustomerBase, remaining: float) -> void:
	if _patience_bar == null:
		return
	_patience_bar.max_value = maxf(_customer_ref.patience_max, 0.1)
	_patience_bar.value = remaining
	_update_patience_color(remaining / maxf(_patience_bar.max_value, 0.1))


func _update_patience_color(ratio: float) -> void:
	if _patience_style == null:
		return
	if ratio > 0.6:
		_patience_style.bg_color = Color("#57b66f")
	elif ratio > 0.3:
		_patience_style.bg_color = Color("#e5ae4b")
	else:
		_patience_style.bg_color = Color("#df5b52")


func _exit_tree() -> void:
	_disconnect_previous()
