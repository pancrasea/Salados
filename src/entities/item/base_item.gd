class_name BaseItem extends Node2D

@export var data: ItemData

## Receta que este contenedor puede completar: cuando reúne exactamente sus
## `require_ingredients` (como conjunto, sin importar el orden), el ítem se
## transforma en `recipe.final_product`. Opcional; solo lo usan los platos de
## preparación (ver `plato_item.tscn`). La bandeja va sin receta.
@export var recipe: RecipeData

var is_dragging: bool = false
## Los productos recién hechos que esperan la campana se quedan en su mesa.
var drag_enabled: bool = true
var collected_ingredients: Array[ItemData] = []
## Productos de un combo que viajan juntos y definen su clave de entrega.
var bundled_ingredients: Array[ItemData] = []
var initial_position: Vector2 = Vector2.ZERO
## Capa visual previa al arrastre; los toppings creados sobre el pilito usan 2.
var _resting_z_index: int = 0
var _capture_global_release: bool = false
## Estación que recibe este ítem con un clic. Solo las fuentes configuradas
## lo asignan; los demás BaseItem conservan el arrastre habitual.
var click_receiver: Node = null
## Permite que una fuente con arte fijo dibuje el hover sobre su propio sprite.
var source_hover_sprite: Sprite2D
static var current_item_dragging: BaseItem = null
## La fuente de corte conserva su hover al consumir el ítem con un clic.
var _accepted_cutting_click: bool = false
var _source_hover_outline: Sprite2D = null

@onready var sprite_2d: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D
## Escala propia de la escena, para restaurarla al cambiar de producto.
@onready var _default_sprite_scale: Vector2 = sprite_2d.scale if sprite_2d != null else Vector2.ONE

## Solo estos iconos grandes se reducen; el Area2D mantiene su tamaño.
const SMALL_ICON_SCALE: float = 0.2
const SOURCE_HOVER_SHADER := preload("res://src/entities/item/cutting_hover_outline.gdshader")
const FIXED_SOURCE_OUTLINE_SHADER := preload("res://src/entities/item/fixed_source_outline.gdshader")
const SMALL_ICON_KEYS = [
	"item_cebolla_colorada", "item_albacora", "item_yuca",
	"cebolla_cortada", "albacora_desmenuzada", "yuca_desmenuzada",
	"encebollado",
]

# Contenedor visual de los badges de ingredientes (opción "icono base +
# badges"): se crea en runtime porque la escena no lo define.
var _badges_root: Node2D


func _ready() -> void:
	if data and data.is_container:
		# Duplicamos el recurso para mutar recipe_key/ingredientes sin tocar
		# el .tres compartido que usan pedidos y otros ítems. Contenido
		# vacío => clave vacía (no coincide con ningún pedido).
		data = data.duplicate()
		data.recipe_key = OrderData.key_of_contents(collected_ingredients)
	if data:
		_update_visual()
	$Area2D.mouse_entered.connect(_on_area_mouse_entered)
	$Area2D.mouse_exited.connect(_on_area_mouse_exited)


## Copia la forma del editor al ítem interactivo, conservando posición y escala.
## Las pilas de preparados subdividen un rectángulo en celdas independientes.
func use_reference_hitbox(reference: CollisionShape2D, offset: Vector2 = Vector2.ZERO, grid: Vector2i = Vector2i.ONE) -> void:
	if reference == null or reference.shape == null:
		return
	var collider := $Area2D/CollisionShape2D as CollisionShape2D
	collider.shape = reference.shape
	if grid != Vector2i.ONE and reference.shape is RectangleShape2D:
		var cell := reference.shape.duplicate() as RectangleShape2D
		cell.size /= Vector2(grid)
		collider.shape = cell
	collider.global_transform = reference.global_transform.translated_local(offset)
	collider.disabled = reference.disabled


func _update_visual():
	if sprite_2d:
		if data and data.icon:
			sprite_2d.texture = data.icon
			# Los crudos sin item_id usan el nombre de su .tres como clave.
			var visual_key := data.item_id if data.item_id != "" else data.resource_path.get_file().get_basename()
			sprite_2d.scale = _default_sprite_scale * (SMALL_ICON_SCALE if visual_key in SMALL_ICON_KEYS else 1.0)
		else:
			sprite_2d.texture = null
			sprite_2d.scale = _default_sprite_scale
	_update_badges()
	_update_preparation_badges()

func _process(delta: float) -> void:
	if is_dragging:
		global_position = get_global_mouse_position()
		_update_drop_highlights()

## Áreas válidas bajo el ítem mientras se arrastra; se resaltan en `_draw`.
var _valid_areas: Array[Area2D] = []

## Recalcula los destinos válidos bajo el ítem y pide repintar el resaltado.
func _update_drop_highlights() -> void:
	_valid_areas.clear()
	var areas: Array[Area2D] = $Area2D.get_overlapping_areas()
	var preparation_rejects := false
	for area in areas:
		var target := area.get_parent()
		if target is PreparationStation:
			preparation_rejects = not (target as PreparationStation).can_receive_ingredient(data)
			break
	for area in areas:
		var target := area.get_parent()
		if preparation_rejects and target is WorkSurface:
			continue
		if _is_valid_drop_target(target):
			_valid_areas.append(area)
	queue_redraw()

## ¿El nodo es un destino válido para este ítem? Replica las reglas de
## `_verify_target_and_drop` sin mutar estado, para anticipar al jugador.
func _is_valid_drop_target(target: Node) -> bool:
	if target == null or target == self:
		return false
	if target is WorkSurface:
		return true
	if target is PreparationStation:
		return (target as PreparationStation).can_receive_ingredient(data)
	if target is BaseItem:
		var contenedor := target as BaseItem
		var waiting_area := contenedor.get_parent() as DraggableZone
		if waiting_area != null and waiting_area.can_combine(self, contenedor):
			return true
		return contenedor.data != null and contenedor.data.is_container \
			and contenedor.data.item_id != "exprimidor"
	if target is TrashBin:
		return true
	if target is CustomerBase:
		return data != null and (target as CustomerBase).can_receive(data)
	if target is DispatchZone:
		return (target as DispatchZone).accepts_drop(data)
	if target is CorteDesmenuce:
		return data != null and data.next_data_state != null
	return false

## Dibuja un aro sobre cada destino válido bajo el ítem arrastrado.
func _draw() -> void:
	if not is_dragging:
		return
	var color := Color(0.55, 0.92, 0.62, 0.9)
	for area in _valid_areas:
		if not is_instance_valid(area):
			continue
		var centro: Vector2 = area.global_position - global_position
		draw_arc(centro, 46.0, 0.0, TAU, 40, color, 5.0, true)

func _on_area_mouse_entered() -> void:
	if BaseItem.current_item_dragging == null:
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
		_set_cutting_hover(true)
		set_source_hover(true)

func _on_area_mouse_exited() -> void:
	set_source_hover(false)
	if not _accepted_cutting_click:
		_set_cutting_hover(false)
	if BaseItem.current_item_dragging == null:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)

func _exit_tree() -> void:
	if BaseItem.current_item_dragging == self:
		BaseItem.current_item_dragging = null
	set_source_hover(false)
	if not _accepted_cutting_click:
		_set_cutting_hover(false)
	if BaseItem.current_item_dragging == null:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


## El collider del crudo instanciado avisa a la estación; el contorno se dibuja
## sobre el sprite fijo que representa ese ingrediente en la mesa.
func _set_cutting_hover(enabled: bool) -> void:
	if is_instance_valid(click_receiver) and click_receiver is CorteDesmenuce:
		(click_receiver as CorteDesmenuce).set_ingredient_hover(data, enabled)


## El vaso vacío o lleno y los ítems clicables de preparación resaltan su sprite
## visible. También lo usa la fuente para resaltar toda una pila de preparados.
func set_source_hover(enabled: bool) -> void:
	var visual := source_hover_sprite if is_instance_valid(source_hover_sprite) else sprite_2d
	if visual == null or visual.texture == null:
		return
	var is_juice_cup := data != null and data.item_id in ["naranja", "jugo_naranja"] \
		and get_parent() is BackStation
	var is_preparation_source := is_instance_valid(click_receiver) \
		and click_receiver is PreparationStation
	if not (is_juice_cup or is_preparation_source):
		return
	if enabled and not is_instance_valid(_source_hover_outline):
		_source_hover_outline = Sprite2D.new()
		_source_hover_outline.name = "SourceHoverOutline"
		_source_hover_outline.texture = visual.texture
		var has_fixed_art := visual == source_hover_sprite
		_source_hover_outline.centered = visual.centered
		_source_hover_outline.offset = visual.offset
		_source_hover_outline.flip_h = visual.flip_h
		_source_hover_outline.flip_v = visual.flip_v
		_source_hover_outline.scale = Vector2.ONE if has_fixed_art else Vector2.ONE * 1.15
		_source_hover_outline.show_behind_parent = true
		var material := ShaderMaterial.new()
		material.shader = FIXED_SOURCE_OUTLINE_SHADER if has_fixed_art else SOURCE_HOVER_SHADER
		_source_hover_outline.material = material
		visual.add_child(_source_hover_outline)
	elif not enabled and is_instance_valid(_source_hover_outline):
		_source_hover_outline.get_parent().remove_child(_source_hover_outline)
		_source_hover_outline.queue_free()
		_source_hover_outline = null

func _on_area_2d_input_event(viewport: Node, event: InputEvent, shape_idx: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if click_receiver != null:
			if event.is_pressed() and not is_queued_for_deletion() and BaseItem.current_item_dragging == null:
				var accepted := false
				if click_receiver is CorteDesmenuce:
					accepted = (click_receiver as CorteDesmenuce).recibir_item(data)
				elif click_receiver is PreparationStation:
					accepted = (click_receiver as PreparationStation).recibir_ingrediente(data)
				if accepted:
					if click_receiver is CorteDesmenuce:
						_accepted_cutting_click = true
						(click_receiver as CorteDesmenuce).activate_ingredient_hover(data)
					queue_free()
			return
		if event.is_pressed():
			begin_drag()
		else:
			_finish_drag()


## Inicia el arrastre. La fuente de toppings usa captura global para que el
## mismo clic que crea la unidad también permita soltarla fuera del pilito.
func begin_drag(capture_global_release: bool = false) -> void:
	if not drag_enabled or is_dragging or (BaseItem.current_item_dragging != null \
	and BaseItem.current_item_dragging != self):
		return
	BaseItem.current_item_dragging = self
	is_dragging = true
	_capture_global_release = capture_global_release
	initial_position = global_position
	_resting_z_index = z_index
	z_index = 100
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	global_position = get_global_mouse_position()


func _input(event: InputEvent) -> void:
	if _capture_global_release and is_dragging and event is InputEventMouseButton \
	and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_finish_drag()


func _finish_drag() -> void:
	if not is_dragging:
		return
	is_dragging = false
	_capture_global_release = false
	BaseItem.current_item_dragging = null
	z_index = _resting_z_index
	_valid_areas.clear()
	queue_redraw()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_verify_target_and_drop()

func _verify_target_and_drop():
	var overlapping_areas = $Area2D.get_overlapping_areas()
	var successful_drop = false
	# Evita repetir el aviso si varios clientes rechazan el mismo ítem.
	var rejected_feedback := false
	# La mesa (WorkSurface) es un destino de reserva: sólo mantiene el ítem
	# si ningún otro destino lo atendió, para no competir con ellos.
	var on_work_surface := false
	var on_preparation_area := false
	
	for area in overlapping_areas:
		var target = area.get_parent()
		
		if target == self:
			continue
		# La guía reserva el único encebollado para el destino indicado.
		if data != null and data.item_id == "encebollado":
			var gm := get_node_or_null("/root/GameManager")
			var main: Node = gm.get("main") if gm != null else null
			if is_instance_valid(main) and main.has_method("tutorial_allows_plate_drop") \
			and not main.call("tutorial_allows_plate_drop", target):
				continue

		if target is WorkSurface:
			on_work_surface = true
			continue

		# La mesa de preparación reúne la receta sin un plato contenedor.
		if target is PreparationStation:
			on_preparation_area = true
			if target.recibir_ingrediente(data):
				successful_drop = true
				queue_free()
				break
		
		# Caso contenedor (plato o vaso): el ingrediente se consume.
		if target is BaseItem and target.get_parent() is DraggableZone:
			if (target.get_parent() as DraggableZone).combine(self, target):
				successful_drop = true
				queue_free()
				break

		if target is BaseItem and target.data and target.data.is_container:
			if target.data.item_id == "exprimidor":
				break
			if bundled_ingredients.is_empty():
				target.collect_ingredients(self.data)
			else:
				for ingredient in bundled_ingredients:
					target.collect_ingredients(ingredient)
			successful_drop = true
			queue_free()
			break

		# Caso tacho de basura: descarta el pedido preparado (bandeja vacía
		# o alimento consumido).
		if target is TrashBin:
			if target.discard(self):
				successful_drop = true
				break

		# El cliente compara la clave del plato o combo, no su nodo de escena.
		if target is CustomerBase and data != null:
			if target.receive_item(data):
				successful_drop = true
				if data.is_container:
					# La bandeja es reutilizable: al servir se vacía y
					# vuelve a su posición inicial en lugar de consumirse.
					reset_container()
				else:
					queue_free()
				break
			elif not rejected_feedback:
				# El cliente no aceptó: avisar para que no parezca un fallo mudo.
				FloatingText.spawn(target, Vector2(0.0, -150.0), tr("ORDER_WRONG"), Color(0.96, 0.5, 0.45))
				rejected_feedback = true

		# Zona de despacho de preparación: envía el plato listo a la
		# estación principal (bandeja) para agregarle los extras.
		if target is DispatchZone:
			if target.accepts_drop(data) and target.dispatch(self):
				successful_drop = true
				break

		# Zona de corte/desmenuce (Sección 2): el ingrediente crudo entra a la
		# estación que lo procesa. El nodo se consume; el ItemData queda en la
		# estación hasta completar los clics.
		if target is CorteDesmenuce:
			if target.recibir_item(data):
				successful_drop = true
				queue_free()
				break

	# Sobre una mesa de trabajo el ítem se queda donde el jugador lo dejó.
	# Varios clientes pueden solaparse: un drop rechazado suma un solo error.
	if rejected_feedback and not successful_drop:
		AudioManager.play_sound(AudioManager.SFX.HIT)
	if rejected_feedback and not successful_drop and data != null and data.is_final_product:
		var gm := get_node_or_null("/root/GameManager")
		if gm != null:
			gm.call("record_mistake")
	if not successful_drop and on_work_surface and not on_preparation_area:
		successful_drop = true

	if not successful_drop:
		global_position = initial_position
	
	

## Añade un ingrediente a la bandeja, recalcula su clave canónica y refresca
## los badges visuales. La clave se deduplica: agregar pan dos veces no
## cambia la identidad del plato (ver OrderData.key_of_contents).
func collect_ingredients(new_ingredient: ItemData):
	if data and data.is_container and not data.is_final_product and new_ingredient != null:
		collected_ingredients.append(new_ingredient)
		data.recipe_key = OrderData.key_of_contents(collected_ingredients)
		_update_visual()
		_try_complete_recipe()


## Si este contenedor tiene una `recipe` y su contenido coincide con el
## conjunto de `require_ingredients`, se transforma en el producto final.
## La comparación es por clave canónica (OrderData.key_of_contents), así que
## el orden en que se agregaron los ingredientes es irrelevante y agregar un
## ingrediente ajeno impide la transformación.
func _try_complete_recipe() -> void:
	if recipe == null or recipe.final_product == null:
		return
	if OrderData.key_of_contents(collected_ingredients) != OrderData.key_of_contents(recipe.require_ingredients):
		return
	_transform_into(recipe.final_product)


## Convierte el ítem en `product` (plato terminado): deja de ser contenedor y
## pierde sus ingredientes. No muta `product` (es un .tres compartido).
func _transform_into(product: ItemData) -> void:
	collected_ingredients.clear()
	data = product
	_update_visual()


## Vacía la bandeja y la devuelve a su última posición inicial. Se llama
## tras servir al cliente para poder preparar el siguiente pedido.
func reset_container() -> void:
	if not collected_ingredients.is_empty():
		collected_ingredients.clear()
	if data:
		data.recipe_key = ""
	_update_visual()
	global_position = initial_position


## Dibuja un badge por ingrediente bajo el plato o la bandeja. En el plato
## se reduce a la mitad; la identidad vive en recipe_key, no en el badge.
func _update_badges() -> void:
	if _badges_root == null:
		_badges_root = Node2D.new()
		_badges_root.name = "Badges"
		add_child(_badges_root)
	for child in _badges_root.get_children():
		child.queue_free()
	if data == null or not data.is_container:
		return
	var count := collected_ingredients.size()
	for index in count:
		var icon: Texture2D = collected_ingredients[index].icon
		if icon == null:
			continue
		var badge := Sprite2D.new()
		badge.texture = icon
		badge.scale = Vector2(0.2, 0.2)
		if recipe != null:
			badge.scale *= 0.5
		badge.position = Vector2((index - (count - 1) * 0.5) * 20.0, 56.0)
		_badges_root.add_child(badge)


## Muestra las tres unidades preparadas sobre el encebollado, también cuando
## está combinado con jugo o toppings. Conserva los tipos repetidos.
func _update_preparation_badges() -> void:
	var row := get_node_or_null("PreparationBadges") as Node2D
	if data == null or data.preparation_ingredients.is_empty():
		if row != null:
			remove_child(row)
			row.queue_free()
		return
	if row == null:
		row = Node2D.new()
		row.name = "PreparationBadges"
		row.z_index = 2
		add_child(row)
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	var prepared := OrderData.sorted_prepared_ingredients(data.preparation_ingredients)
	var count := prepared.size()
	for index in count:
		var ingredient := prepared[index]
		if ingredient == null or ingredient.icon == null:
			continue
		var icon := Sprite2D.new()
		icon.texture = ingredient.icon
		icon.scale = Vector2.ONE * (26.0 / maxf(icon.texture.get_size().x, icon.texture.get_size().y))
		icon.position = Vector2((index - (count - 1) * 0.5) * 30.0, -82.0)
		row.add_child(icon)
