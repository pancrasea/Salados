class_name FoodSpawner extends Node2D

## Repone alimentos interactivos en una zona fija; algunas fuentes usan clic.
## Cada ItemData de `foods` ocupa `slots_per_item` slots. Con `slots_per_item`
## en 1 y `horizontal_groups` desactivado se comporta como una columna clásica
## (un slot por alimento). Con `horizontal_groups` activo, los slots de un
## mismo alimento se alinean en horizontal (una fila por alimento) y los
## alimentos se apilan hacia abajo usando `row_spacing`.
## Cuando el alimento es consumido (queue_free al soltarlo), su slot se
## rellena de nuevo tras `respawn_delay` segundos.
##
## Usa un Timer hijo por slot: si el spawner se libera, sus timers también,
## y así no quedan señales pendientes sobre instancias liberadas.

## Emitida cada vez que un alimento aparece en su slot.
signal food_spawned(food: ItemData, item: BaseItem)

## Alimentos ofrecidos; cada uno ocupa `slots_per_item` slots.
@export var foods: Array[ItemData] = []
## Escena instanciada por cada alimento; su raíz debe heredar de BaseItem.
@export var item_scene: PackedScene
## Segundos de espera antes de reponer un alimento consumido.
@export_range(0.0, 60.0, 0.1) var respawn_delay: float = 0.5
## Separación entre slots: vertical en la columna clásica u horizontal entre
## los slots de un mismo alimento cuando `horizontal_groups` está activo.
@export_range(0.0, 512.0, 1.0) var slot_spacing: float = 150.0
## Desplazamiento del primer slot respecto al origen del spawner.
@export var first_slot_offset: Vector2 = Vector2(0.0, 100.0)
## Si está activo, rellena todos los slots al entrar en el árbol.
@export var spawn_on_ready: bool = true
## Si está activo, añade una etiqueta con el nombre bajo cada alimento.
@export var show_name_labels: bool = true
## Escala aplicada a cada alimento spawneado, incluida su colisión.
@export var item_scale: Vector2 = Vector2.ONE * 1
## Multiplica solo el sprite del alimento; el Area2D conserva su tamaño.
@export_range(0.1, 4.0, 0.1) var item_visual_scale: float = 1.0
## Si es mayor que 0, ajusta el collider a esta proporción del sprite visible.
## 1.25 deja un margen de clic del 25 % sin cambiar el tamaño del dibujo.
@export_range(0.0, 2.0, 0.05) var click_area_visual_factor: float = 0.0
## Multiplica solo el ancho del collider ajustado; 1.0 conserva el ancho actual.
@export_range(1.0, 3.0, 0.05) var click_area_width_factor: float = 1.0
## Amplía ambos ejes del collider sin alterar el sprite ni los demás spawners.
@export_range(1.0, 3.0, 0.05) var click_area_multiplier: float = 1.0
## Slots (unidades visibles) por cada ItemData de `foods`. Acota cuántas
## unidades del mismo ingrediente se muestran a la vez.
@export_range(1, 9, 1) var slots_per_item: int = 1
## Mantiene nueve posiciones fijas en las pilas aunque el cupo sea menor.
@export var fixed_stack_grid: bool = false
## Píxeles que cada fila se corre a la derecha respecto a la de abajo.
@export var stack_row_shift: float = 0.0
## Cupos particulares de la pila, por item_id. Los demás usan slots_per_item.
@export var stack_capacity_overrides: Dictionary[String, int] = {}
## Si está activo, los slots de cada alimento se alinean en horizontal (una
## fila por alimento) y los alimentos se apilan en `row_spacing`. Si no, se usa
## la columna vertical clásica.
@export var horizontal_groups: bool = false
## Separación vertical entre filas de alimentos (solo con `horizontal_groups`).
@export_range(0.0, 512.0, 1.0) var row_spacing: float = 120.0
## Origen del stock de la fuente:
## - INFINITE: repone sin límite (materia prima de prueba, platos).
## - PREPARADOS: se abastece de `GameManager.warehouse`; muestra hasta
##   `slots_per_item` unidades por ingrediente mientras la Sección 2 lo haya
##   preparado, y descuenta una unidad al consumirse (Sección 3).
## - MATERIA_PRIMA: se abastece de `GameManager.materia_prima`; respeta el
##   cupo diario de crudos (Sección 2) y descuenta una unidad al consumirse.
enum StockSource { INFINITE, PREPARADOS, MATERIA_PRIMA }

@export var stock_source: StockSource = StockSource.INFINITE
## Envía al hacer clic un ítem a la estación padre; no inicia arrastre.
## Se usa solo en las fuentes de corte y preparación.
@export var click_to_station: bool = false
## Un rectángulo por alimento, en orden de foods. Si se indica, define el
## origen y la hitbox de la fila en vez de la separación del layout clásico.
@export var slot_regions: Array[CollisionShape2D] = []
## Úsalo cuando la fuente ya muestra un sprite fijo para el crudo.
@export var hide_spawned_icon: bool = false

var _slot_timers: Array[Timer] = []
var _slot_instances: Array[BaseItem] = []
## Etiquetas del stock por slot, hijas de la fuente para no seguir al ítem.
var _stock_labels: Array[Label] = []
var _inventory: Inventario = null
## Evita que el refill inmediato dispare al consumir un ítem: al descontar el
## inventario se emite `inventario_actualizado`, pero el hueco debe reponerse
## tras `respawn_delay`, no al instante.
var _consuming: bool = false


func _ready() -> void:
	var uses_stack_input := fixed_stack_grid and click_to_station and stock_source == StockSource.PREPARADOS
	set_process(uses_stack_input)
	set_process_input(uses_stack_input)
	_slot_instances.resize(_slot_count())
	_stock_labels.resize(_slot_count())
	_create_slot_timers()
	if stock_source != StockSource.INFINITE:
		_inventory = _resolve_inventory()
		if _inventory != null:
			_inventory.inventario_actualizado.connect(_on_stock_changed)
	if stock_source == StockSource.MATERIA_PRIMA:
		for slot in _slot_instances.size():
			_add_stock_label(slot, foods[_item_index(slot)])
	if spawn_on_ready:
		refill()


## El rectángulo editable de la pila recibe el clic incluso en celdas vacías.
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	var group := _stack_at(event.position)
	if group < 0:
		return
	var station := get_parent() as PreparationStation
	var first_slot := group * _per_item()
	# Se llena desde el primer slot y se retira primero el último ocupado.
	for slot in range(first_slot + _per_item() - 1, first_slot - 1, -1):
		var item := _slot_instances[slot]
		if not is_instance_valid(item) or item.is_queued_for_deletion():
			continue
		if station.recibir_ingrediente(item.data):
			item.queue_free()
		get_viewport().set_input_as_handled()
		return


func _process(_delta: float) -> void:
	var group := _stack_at(get_viewport().get_mouse_position())
	for index in _slot_instances.size():
		if _is_slot_filled(index):
			_slot_instances[index].set_source_hover(_item_index(index) == group)


func _stack_at(point: Vector2) -> int:
	if not is_visible_in_tree() or BaseItem.current_item_dragging != null:
		return -1
	for group in foods.size():
		var region := _slot_region(group * _per_item())
		if region == null or region.disabled:
			continue
		var size := (region.shape as RectangleShape2D).size
		# Incluye a la derecha el espacio que ocupan las filas corridas.
		var shifted := Vector2(stack_row_shift * (_region_grid().y - 1), 0.0)
		if Rect2(-size * 0.5, size + shifted).has_point(region.make_canvas_position_local(point)):
			return group
	return -1


## Resuelve el inventario desde el autoload GameManager. Se resuelve por ruta
## en vez del identificador global para que el script también compile en
## arranques headless con `--script`, donde los autoloads no se registran como
## globales.
func _resolve_inventory() -> Inventario:
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager == null:
		push_warning("FoodSpawner con stock sin GameManager; la fuente quedará vacía.")
		return null
	match stock_source:
		StockSource.PREPARADOS:
			return game_manager.get("warehouse") as Inventario
		StockSource.MATERIA_PRIMA:
			return game_manager.get("materia_prima") as Inventario
	return null


## Rellena todos los slots vacíos de inmediato (sin esperar el timer).
func refill() -> void:
	for flat_index in _slot_instances.size():
		if _is_slot_filled(flat_index):
			continue
		var item_index := _item_index(flat_index)
		if item_index < foods.size():
			_spawn(foods[item_index], flat_index)


## Número total de slots (alimentos × slots por alimento).
func _slot_count() -> int:
	return foods.size() * _per_item()


## Slots por alimento (mínimo 1).
func _per_item() -> int:
	return 9 if fixed_stack_grid else clampi(slots_per_item, 1, 9)


## Cupo real de un ingrediente, independientemente de las posiciones dibujadas.
func capacity_for(food: ItemData) -> int:
	return clampi(stack_capacity_overrides.get(food.item_id, slots_per_item), 1, _per_item())


## Índice del ItemData (en `foods`) al que pertenece un slot.
func _item_index(flat_index: int) -> int:
	return int(flat_index / float(_per_item()))


## Parpadea en rojo la fila de un preparado al llegar al cupo del almacén.
## Usa los slots ya instanciados sobre los platos, sin afectar otras fuentes.
func parpadear_fila(food: ItemData) -> void:
	if food == null or not horizontal_groups:
		return
	for item_index in foods.size():
		var candidate := foods[item_index]
		if candidate == null or candidate.item_id != food.item_id:
			continue
		for offset in _per_item():
			var flat_index := item_index * _per_item() + offset
			if not _is_slot_filled(flat_index):
				continue
			var item := _slot_instances[flat_index]
			var previous := item.get_meta("fila_flash_tween", null) as Tween
			if previous != null:
				previous.kill()
			item.modulate = Color.WHITE
			var tween := item.create_tween()
			for _pulse in 3:
				tween.tween_property(item, "modulate", Color(1.0, 0.2, 0.2), 0.14)
				tween.tween_property(item, "modulate", Color.WHITE, 0.14)
			item.set_meta("fila_flash_tween", tween)
		return


## Posición local del slot según el layout configurado.
func _slot_position(flat_index: int) -> Vector2:
	var region := _slot_region(flat_index)
	if region != null:
		return to_local(region.to_global(_cell_offset(flat_index, region)))
	if horizontal_groups:
		var slot_j := flat_index % _per_item()
		return first_slot_offset + Vector2(slot_j * slot_spacing, _item_index(flat_index) * row_spacing)
	return first_slot_offset + Vector2(0.0, flat_index * slot_spacing)


func _slot_region(flat_index: int) -> CollisionShape2D:
	var index := _item_index(flat_index)
	var region := slot_regions[index] if index < slot_regions.size() else null
	return region if region != null and region.shape is RectangleShape2D else null


## Distribuye las unidades en hasta tres columnas. El arte puede solaparse,
## pero cada ingrediente conserva su propia celda clickeable.
func _region_grid() -> Vector2i:
	var count := _per_item()
	var columns := ceili(sqrt(count))
	return Vector2i(columns, ceili(float(count) / columns))


func _cell_offset(flat_index: int, region: CollisionShape2D) -> Vector2:
	var grid := _region_grid()
	var index := flat_index % _per_item()
	var cell := Vector2(index % grid.x, floori(float(index) / grid.x))
	# Las pilas de preparados se construyen desde la base del plato hacia arriba.
	var row_shift := 0.0
	if fixed_stack_grid:
		row_shift = cell.y * stack_row_shift
		cell.y = grid.y - 1 - cell.y
	var dimensions := (region.shape as RectangleShape2D).size / Vector2(grid)
	return dimensions * (cell - Vector2(grid - Vector2i.ONE) * 0.5) + Vector2(row_shift, 0.0)


## Cuántos slots ocupados tiene un alimento actualmente.
func _filled_for_item(item_index: int) -> int:
	var total := 0
	var base := item_index * _per_item()
	for offset in _per_item():
		if _is_slot_filled(base + offset):
			total += 1
	return total


func _create_slot_timers() -> void:
	for flat_index in _slot_count():
		var timer := Timer.new()
		timer.one_shot = true
		timer.wait_time = maxf(respawn_delay, 0.05)
		# bind captura el valor de flat_index en este instante: seguro en bucles.
		timer.timeout.connect(_on_slot_timeout.bind(flat_index))
		add_child(timer)
		_slot_timers.append(timer)


func _is_slot_filled(flat_index: int) -> bool:
	return flat_index >= 0 and flat_index < _slot_instances.size() \
		and is_instance_valid(_slot_instances[flat_index])


func _spawn(food: ItemData, flat_index: int) -> void:
	if item_scene == null or food == null:
		push_warning("FoodSpawner necesita item_scene y foods sin nulos.")
		return
	if stock_source != StockSource.INFINITE:
		if _inventory == null:
			return
		var capacidad := mini(_inventory.cantidad_de(food), capacity_for(food))
		if _filled_for_item(_item_index(flat_index)) >= capacidad:
			return
	var item := item_scene.instantiate() as BaseItem
	if item == null:
		push_error("FoodSpawner.item_scene debe heredar de BaseItem.")
		return
	item.data = food
	if click_to_station:
		item.click_receiver = get_parent()
	item.scale = item_scale
	item.position = _slot_position(flat_index)
	if fixed_stack_grid:
		# Las filas inferiores quedan delante de las superiores cuando se solapan.
		item.z_index = _region_grid().y - 1 - floori(float(flat_index % _per_item()) / _region_grid().x)
	add_child(item)
	var region := _slot_region(flat_index)
	if region != null:
		item.use_reference_hitbox(region, _cell_offset(flat_index, region), _region_grid())
		if is_processing_input():
			# La pila recibe el clic una sola vez, sin input por ícono.
			(item.get_node("Area2D") as Area2D).input_pickable = false
	if item.sprite_2d != null:
		item.sprite_2d.scale *= item_visual_scale
		if hide_spawned_icon:
			item.sprite_2d.hide()
	#_fit_click_area_to_sprite(item)
	if show_name_labels:
		_add_name_label(item, food)
	item.tree_exited.connect(_on_food_exited.bind(flat_index))
	_slot_instances[flat_index] = item
	food_spawned.emit(food, item)


func _fit_click_area_to_sprite(item: BaseItem) -> void:
	if click_area_visual_factor <= 0.0 and click_area_multiplier == 1.0:
		return
	var collider := item.get_node_or_null("Area2D/CollisionShape2D") as CollisionShape2D
	var rectangle: RectangleShape2D = null
	if collider != null:
		rectangle = collider.shape as RectangleShape2D
	if rectangle == null or rectangle.size.x <= 0.0 or rectangle.size.y <= 0.0:
		return
	var adjusted_size := rectangle.size
	if click_area_visual_factor > 0.0 and item.sprite_2d != null and item.sprite_2d.texture != null:
		adjusted_size = item.sprite_2d.texture.get_size() * item.sprite_2d.scale.abs() * click_area_visual_factor
		adjusted_size.x *= click_area_width_factor
	# La forma se duplica para no cambiar el collider compartido de otros ítems.
	var adjusted_rectangle := rectangle.duplicate() as RectangleShape2D
	adjusted_rectangle.size = adjusted_size * click_area_multiplier
	collider.shape = adjusted_rectangle


## Etiqueta de apoyo para identificar alimentos durante la jam.
func _add_name_label(item: BaseItem, food: ItemData) -> void:
	var label := Label.new()
	label.name = "NameLabel"
	label.text = tr(food.name) if food.name != "" else food.item_id
	label.position = Vector2(-48.0, 40.0)
	label.custom_minimum_size = Vector2(96.0, 0.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 24)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_child(label)


## Usa la misma región que el clic. Las materias primas sin item_id se distinguen por ruta.
func stock_region_for(item: ItemData) -> CollisionShape2D:
	for index in foods.size():
		var food := foods[index]
		var matches := food == item
		if not matches and item.item_id != "":
			matches = food.item_id == item.item_id
		elif not matches and item.resource_path != "":
			matches = food.resource_path == item.resource_path
		if matches:
			return _slot_region(index * _per_item())
	return null


## Fija el contador sobre la fuente, centrado respecto al collider si existe.
func _add_stock_label(flat_index: int, food: ItemData) -> void:
	var label := _stock_labels[flat_index]
	if label == null:
		label = Label.new()
		label.name = "StockLabel_%d" % flat_index
		label.scale = item_scale
		label.z_index = 1
		label.custom_minimum_size = Vector2(64.0, 32.0)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 24)
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 6)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var top_center := _slot_position(flat_index) - Vector2(0.0, 48.0) * item_scale
		var region := _slot_region(flat_index)
		if region != null:
			var half_height := (region.shape as RectangleShape2D).size.y * 0.5
			top_center = to_local(region.to_global(_cell_offset(flat_index, region) - Vector2(0.0, half_height)))
		label.position = top_center - Vector2(32.0, 36.0) * item_scale
		add_child(label)
		_stock_labels[flat_index] = label
	_update_stock_label(label, food)


func _update_stock_label(label: Label, food: ItemData) -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	var balance: RunBalance = null
	if game_manager != null:
		balance = game_manager.get("balance") as RunBalance
	var limite := balance.limite_de(food) if balance != null else 0
	var restante := _inventory.cantidad_de(food) if _inventory != null else 0
	label.text = "%d/%d" % [restante, limite]
	label.visible = true
	if restante == 0:
		label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.36))
	else:
		label.remove_theme_color_override("font_color")


func _refresh_stock_labels() -> void:
	for slot in _stock_labels.size():
		var label := _stock_labels[slot]
		if label != null:
			_update_stock_label(label, foods[_item_index(slot)])


## Un alimento salió del árbol (consumido). Descuenta el stock y programa la
## reposición; los crudos de corte reaparecen en el siguiente ciclo para
## admitir clics seguidos sobre el mismo ingrediente.
func _on_food_exited(flat_index: int) -> void:
	if not is_inside_tree() or flat_index < 0 or flat_index >= _slot_timers.size():
		return
	# Retirar la estación completa no consume sus ingredientes de muestra.
	if is_queued_for_deletion() or get_parent().is_queued_for_deletion():
		return
	_slot_instances[flat_index] = null
	var item_index := _item_index(flat_index)
	if stock_source != StockSource.INFINITE and _inventory != null and item_index < foods.size():
		_consuming = true
		_inventory.consumir(foods[item_index])
		_consuming = false
	# La fuente de corte repone en el siguiente ciclo: permite dos clics rápidos
	# sobre el mismo crudo sin esperar el respawn normal de otros alimentos.
	if click_to_station and stock_source == StockSource.MATERIA_PRIMA:
		call_deferred("refill")
	else:
		_slot_timers[flat_index].start()


## El inventario cambió (algo se preparó, o se consumió desde otra fuente):
## rellena los huecos, salvo cuando el cambio viene de consumir en esta fuente
## (entonces la reposición la controla el timer del slot).
func _on_stock_changed(_item: ItemData, _cantidad: int) -> void:
	if stock_source == StockSource.MATERIA_PRIMA:
		_refresh_stock_labels()
	if _consuming:
		return
	refill()


func _on_slot_timeout(flat_index: int) -> void:
	if is_inside_tree() and not _is_slot_filled(flat_index):
		refill()
