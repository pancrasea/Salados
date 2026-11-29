extends PanelContainer
## Tarjeta compartida por HUD y cliente. En el mundo muestra extras arriba,
## preparados debajo y el plato base; el HUD conserva su tamaño original.
## Se actualiza via `setup(customer, index)` después de add_child.

## Referencia al cliente que representa esta tarjeta.
var _customer: CustomerBase = null

## Nodos internos — se resuelven en setup() una vez el nodo ya está en el árbol.
var _prepared_row: HBoxContainer = null
var _order_icon: TextureRect = null
var _order_placeholder: Label = null
var _extras_row: HBoxContainer = null
var _patience_bar: ProgressBar = null
var _price_label: Label = null
var _patience_style: StyleBoxFlat = null
var _world_card: bool = false


## Vincula esta tarjeta a un cliente; `world_card` agranda y reordena solo la
## cartilla sobre el cliente. Las actualizaciones posteriores conservan el modo.
## Debe llamarse DESPUÉS de add_child para que los nodos estén disponibles.
func setup(customer: CustomerBase, _index: int, world_card: bool = false) -> void:
	_disconnect_previous()

	# Resolver nodos la primera vez (o si aún no se han resuelto).
	if _prepared_row == null:
		_prepared_row      = $VBox/IngredientsRow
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
		custom_minimum_size = Vector2(220.0, 265.0)
		$VBox.move_child(_extras_row, 0)
		$VBox.move_child(_prepared_row, 1)

	_customer = customer
	_rebuild_prepared(customer.order.prepared_ingredients if customer.order != null else [])

	# ── Icono base ──────────────────────────────────────────────────────────
	var base: ItemData = null
	if customer.order != null:
		base = customer.order.base
	elif customer.customer_data != null:
		base = customer.customer_data.requested_item

	if base != null and base.icon != null:
		_order_icon.texture = base.icon
		_order_icon.show()
		_order_placeholder.hide()
	else:
		_order_icon.texture = null
		_order_icon.hide()
		_order_placeholder.show()

	# ── Extras ──────────────────────────────────────────────────────────────
	_rebuild_extras(customer.order.extras if customer.order != null else [])

	# ── Precio ──────────────────────────────────────────────────────────────
	if customer.customer_data != null:
		_price_label.text = "$%d" % customer.reward_for_order()
		_price_label.show()
	else:
		_price_label.hide()

	# ── Paciencia ────────────────────────────────────────────────────────────
	_patience_bar.max_value = maxf(customer.patience_max, 0.1)
	_patience_bar.value = customer.patience_remaining
	_update_patience_color(customer.patience_remaining / maxf(customer.patience_max, 0.1))

	# Conectar señal de paciencia para actualizar la barra en tiempo real.
	if not customer.patience_changed.is_connected(_on_patience_changed):
		customer.patience_changed.connect(_on_patience_changed)


## Desconecta las señales del cliente anterior para evitar callbacks huérfanos.
func _disconnect_previous() -> void:
	if _customer == null or not is_instance_valid(_customer):
		return
	if _customer.patience_changed.is_connected(_on_patience_changed):
		_customer.patience_changed.disconnect(_on_patience_changed)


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
		icon.custom_minimum_size = Vector2(60.0, 60.0) if _world_card else Vector2(30.0, 30.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_prepared_row.add_child(icon)
	_prepared_row.visible = _prepared_row.get_child_count() > 0


## Reconstruye los badges de extras.
func _rebuild_extras(extras: Array) -> void:
	for child in _extras_row.get_children():
		child.queue_free()
	for extra: ItemData in extras:
		if extra == null:
			continue
		if extra.icon != null:
			var rect := TextureRect.new()
			rect.texture = extra.icon
			rect.custom_minimum_size = Vector2(40.0, 40.0) if _world_card else Vector2(20.0, 20.0)
			rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_extras_row.add_child(rect)
		else:
			var label := Label.new()
			var fallback := tr(extra.name) if extra.name != "" else extra.item_id
			label.text = fallback.substr(0, 1).to_upper() if fallback != "" else "?"
			label.add_theme_font_size_override("font_size", 13)
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_extras_row.add_child(label)
	_extras_row.visible = _extras_row.get_child_count() > 0


## Actualiza la barra de paciencia en tiempo real con la señal del cliente.
func _on_patience_changed(_customer_ref: CustomerBase, remaining: float) -> void:
	if _patience_bar == null:
		return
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
