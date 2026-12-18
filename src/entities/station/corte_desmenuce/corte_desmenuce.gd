extends Station
class_name CorteDesmenuce

## SECCIÓN 2. Corte y desmenuce de la materia prima del encebollado.
## Recibe hasta tres ingredientes en la zona central mediante su DropArea.
## Cada uno requiere tres clics en el DropArea, en orden de izquierda a derecha. La señal
## `item_preparado` entrega el ItemData ya preparado (con item_id) para que el
## almacén lo acumule y la sección de preparación lo consuma.
signal item_preparado(item: ItemData)
## Notifica una selección aceptada, antes de consumir el BaseItem.
signal raw_selected(item: ItemData)
## Solo durante la guía: elegir un ejemplar de cada crudo y cortar después.
var guided_selection: bool = false
var guided_selected_ids: Array[String] = []
var guided_can_cut: bool = true
var guided_can_select: bool = true

## Reglas de preparación admitidas. Cada regla enlaza un item de entrada con su
## `next_data_state` (el item preparado). El cilantro queda fuera del flujo.
const RECETAS: Array[Resource] = [
	preload("res://resources/items/encebollado_cebolla_colorada.tres"),
	preload("res://resources/items/encebollado_albacora.tres"),
	preload("res://resources/items/encebollado_yuca.tres")
]

const HOVER_OUTLINE_SHADER := preload("res://src/entities/item/cutting_hover_outline.gdshader")

var entrada_activa: ItemData = null
var ingrediente_activo: StringName = &""
var total_procesados: int = 0
var _hovered_fixed_sprite: Sprite2D = null
var _click_tweens: Dictionary = {}

@onready var zona_central: ZonaProcesamiento = %ZonaCentral
@onready var drop_area: Area2D = $DropArea
@onready var drop_shape: CollisionShape2D = $DropArea/CollisionShape2D
@onready var mensaje: Label = %Mensaje
@onready var puntos: Label = %ProgresoPuntos
@onready var progreso: Label = %ProgresoTotal
@onready var materia_prima_fuente: FoodSpawner = $MateriaPrima
## Centros visuales de los tres crudos; el DropArea recibe todos los cortes.
@export var cutting_markers: Array[Marker2D] = []

const SIDE_LEFT: int = 1
const SIDE_RIGHT: int = 2

func _enter_tree() -> void:
	# La fuente crea sus primeros ítems antes del _ready de la estación.
	var source := $MateriaPrima as FoodSpawner
	if source.slot_regions.is_empty():
		source.food_spawned.connect(_fit_raw_pile_hitbox)


func _ready() -> void:
	zona_central.ingrediente_terminado.connect(_cuando_termina_ingrediente)
	if not cutting_markers.is_empty():
		zona_central.set_visual_slots(cutting_markers)
	_refrescar_progreso()
	_refrescar_puntos()
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager != null:
		var inventory := game_manager.get("materia_prima") as Inventario
		if inventory != null:
			inventory.inventario_actualizado.connect(_on_raw_stock_changed)
		var station_signal: Signal = game_manager.get("station_changed")
		station_signal.connect(_on_station_changed)
	# Al ocultar la estación, apaga el aviso aunque no haya variado el stock.
	visibility_changed.connect(_refresh_raw_stock_visuals)
	_refresh_raw_stock_visuals()


## Ajusta el área táctil al sprite fijo de corte con un pequeño margen.
func _fit_raw_pile_hitbox(food: ItemData, item: BaseItem) -> void:
	var pile := _fixed_sprite_for(food)
	var collider := item.get_node_or_null("Area2D/CollisionShape2D") as CollisionShape2D
	if pile == null or pile.texture == null or collider == null:
		return
	var shape := RectangleShape2D.new()
	shape.size = pile.texture.get_size() * pile.scale.abs() / item.scale.abs() * 1.1
	collider.position = Vector2.ZERO
	collider.shape = shape


func _on_raw_stock_changed(_item: ItemData, _quantity: int) -> void:
	_refresh_raw_stock_visuals()


func _on_station_changed(_side: int) -> void:
	_refresh_raw_stock_visuals()


## Los sprites fijos permanecen visibles en rojo al agotarse su stock; la
## flecha izquierda avisa mientras falta al menos un crudo en esta estación.
func _refresh_raw_stock_visuals() -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager == null:
		return
	var inventory := game_manager.get("materia_prima") as Inventario
	if inventory == null:
		return
	var any_empty := false
	for food in materia_prima_fuente.foods:
		var sprite := _fixed_sprite_for(food)
		if sprite == null:
			continue
		var empty := inventory.cantidad_de(food) <= 0
		sprite.modulate = Color(1.0, 0.38, 0.38) if empty else Color.WHITE
		if empty:
			any_empty = true
			_clear_ingredient_outline(sprite)
	var navigation := get_node_or_null("/root/Main/MouseInteraction")
	if navigation != null:
		var on_cutting_station := is_visible_in_tree() \
			and int(game_manager.call("current_side")) == SIDE_LEFT
		navigation.call("set_arrow_warning", SIDE_LEFT, any_empty and on_cutting_station)


func _exit_tree() -> void:
	var navigation := get_node_or_null("/root/Main/MouseInteraction")
	if navigation != null:
		navigation.call("set_arrow_warning", SIDE_LEFT, false)


## Enciende el contorno del sprite fijo correspondiente al crudo bajo el cursor.
## Lo llama BaseItem desde el collider de la fuente; no altera el ítem instanciado.
func set_ingredient_hover(item: ItemData, enabled: bool) -> void:
	var fixed_sprite := _fixed_sprite_for(item)
	if fixed_sprite == null:
		return
	if enabled and is_instance_valid(_hovered_fixed_sprite) and _hovered_fixed_sprite != fixed_sprite:
		_clear_ingredient_outline(_hovered_fixed_sprite)
	var outline := fixed_sprite.get_node_or_null("HoverOutline") as Sprite2D
	if enabled and outline == null:
		outline = Sprite2D.new()
		outline.name = "HoverOutline"
		outline.texture = fixed_sprite.texture
		outline.scale = Vector2.ONE * 1.1
		outline.show_behind_parent = true
		var material := ShaderMaterial.new()
		material.shader = HOVER_OUTLINE_SHADER
		outline.material = material
		fixed_sprite.add_child(outline)
	if enabled:
		_hovered_fixed_sprite = fixed_sprite
	else:
		_clear_ingredient_outline(fixed_sprite)


## Mantiene el contorno tras consumir la instancia y oscurece brevemente el
## sprite fijo para confirmar cada clic aceptado.
func activate_ingredient_hover(item: ItemData) -> void:
	set_ingredient_hover(item, true)
	var fixed_sprite := _fixed_sprite_for(item)
	if fixed_sprite == null:
		return
	var previous := _click_tweens.get(fixed_sprite.name) as Tween
	if previous != null:
		previous.kill()
	fixed_sprite.self_modulate = Color(0.68, 0.78, 0.68)
	var tween := create_tween()
	tween.tween_property(fixed_sprite, "self_modulate", Color.WHITE, 0.16)
	_click_tweens[fixed_sprite.name] = tween


func _fixed_sprite_for(item: ItemData) -> Sprite2D:
	if item == null:
		return null
	var item_key := item.item_id if item.item_id != "" else item.resource_path.get_file().get_basename()
	match item_key:
		"item_cebolla_colorada": return $Cebolla
		"item_albacora": return $Pescado
		"item_yuca": return $Yuca
	return null


func _clear_ingredient_outline(fixed_sprite: Sprite2D) -> void:
	var outline := fixed_sprite.get_node_or_null("HoverOutline") as Sprite2D
	if outline != null:
		fixed_sprite.remove_child(outline)
		outline.queue_free()
	if _hovered_fixed_sprite == fixed_sprite:
		_hovered_fixed_sprite = null


## Al consumirse el ítem ya no existe su señal mouse_exited. El sprite fijo
## conserva el hover hasta que el cursor sale de su imagen o cambia la estación.
func _process(_delta: float) -> void:
	if not is_instance_valid(_hovered_fixed_sprite):
		return
	var fixed_sprite := _hovered_fixed_sprite
	var texture := fixed_sprite.texture
	if not is_visible_in_tree() or texture == null:
		_clear_ingredient_outline(fixed_sprite)
		return
	var local_mouse := fixed_sprite.to_local(get_global_mouse_position())
	var image_rect := Rect2(-texture.get_size() / 2.0, texture.get_size()) 
	if not image_rect.has_point(local_mouse):
		_clear_ingredient_outline(fixed_sprite)

## El clic puede caer sobre un icono: se detecta por posición dentro del área
## física y siempre avanza el primer ingrediente pendiente.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventMouseButton):
		return
	var click := event as InputEventMouseButton
	if click.button_index != MOUSE_BUTTON_LEFT or not click.pressed:
		return
	if not guided_can_cut or BaseItem.current_item_dragging != null or not zona_central.esta_ocupada():
		return
	if mouse_over_cutting_area():
		zona_central.procesar_click()
		_refrescar_puntos()


## Misma hitbox para procesar ingredientes y para mostrar el cursor de cuchillo.
func mouse_over_cutting_area() -> bool:
	if not is_visible_in_tree() or not guided_can_cut:
		return false
	if drop_shape == null or drop_shape.disabled:
		return false
	var rectangulo := drop_shape.shape as RectangleShape2D
	if rectangulo == null:
		return false
	var posicion_local := drop_shape.get_local_mouse_position()
	return Rect2(-rectangulo.size / 2.0, rectangulo.size).has_point(posicion_local)

## BaseItem llama recibir_item al pulsar en la fuente o al soltar en DropArea.
func recibir_item(item: ItemData) -> bool:
	if item == null or item.next_data_state == null:
		return false
	var item_key := item.item_id if item.item_id != "" else item.resource_path.get_file().get_basename()
	if guided_selection and (not guided_can_select or item_key in guided_selected_ids):
		return false

	var dato: EncebolladoIngrediente = _buscar_por_item(item)
	if dato == null or not dato.se_puede_preparar():
		return false

	if not zona_central.tiene_espacio():
		mensaje.text = tr("RAW_ZONE_FULL")
		return false

	# Sin espacio en la sección de preparación no se acepta otro crudo: evita
	# reservar más preparados de los que caben en el almacén.
	if not _hay_espacio(item):
		mensaje.text = tr("RAW_NO_SPACE")
		_parpadear_fila_preparada(item.next_data_state)
		return false

	# BaseItem consume el nodo aceptado; cada espacio conserva su ItemData.
	zona_central.empezar(dato)
	AudioManager.play_sound(AudioManager.SFX.PICKUP)
	_sincronizar_entrada_activa()
	_refrescar_puntos()
	mensaje.text = tr("RAW_ADDED").format({
		"item": tr(dato.nombre_visible), "count": zona_central.cantidad_en_fila()
	})
	if guided_selection:
		guided_selected_ids.append(item_key)
	raw_selected.emit(item)
	return true


## Resalta los platos de la fila correspondiente en la vista compartida.
func _parpadear_fila_preparada(preparado: ItemData) -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager == null:
		return
	var preparacion := game_manager.call("get_station", SIDE_RIGHT) as PreparationStation
	if preparacion == null:
		return
	var fuente := preparacion.get_node_or_null("Ingredientes") as FoodSpawner
	if fuente != null:
		fuente.parpadear_fila(preparado)

func _buscar_por_item(item: ItemData) -> EncebolladoIngrediente:
	for recurso in RECETAS:
		var dato: EncebolladoIngrediente = recurso as EncebolladoIngrediente
		if dato != null and dato.item_entrada == item:
			return dato
	return null

func _buscar_por_id(id: StringName) -> EncebolladoIngrediente:
	for recurso in RECETAS:
		var dato: EncebolladoIngrediente = recurso as EncebolladoIngrediente
		if dato != null and dato.id == id:
			return dato
	return null

## Compatibilidad con los campos públicos: señalan el primer crudo pendiente.
func _sincronizar_entrada_activa() -> void:
	var primero := zona_central.primer_pendiente()
	entrada_activa = primero.item_entrada if primero != null else null
	ingrediente_activo = primero.id if primero != null else &""

## True si el almacén de la Sección 3 admite otra unidad del preparado de
## `item_entrada`. Resuelve `GameManager` por ruta para funcionar también en
## arranques headless con `--script`. Sin GameManager se permite (pruebas).
func _hay_espacio(item_entrada: ItemData) -> bool:
	var salida: ItemData = item_entrada.next_data_state
	if salida == null:
		return true
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager == null:
		return true
	var almacen := game_manager.get("warehouse") as Inventario
	if almacen == null:
		return true
	return almacen.hay_espacio(salida, zona_central.pendientes_de(item_entrada) + 1)

func _cuando_termina_ingrediente(id: StringName) -> void:
	var dato := _buscar_por_id(id)
	var salida: ItemData = dato.item_entrada.next_data_state if dato != null else null
	_sincronizar_entrada_activa()
	if salida == null:
		mensaje.text = tr("RAW_MISSING_RESULT")
		return
	total_procesados += 1
	_refrescar_progreso()
	mensaje.text = tr("RAW_READY").format({"item": tr(salida.name)})
	item_preparado.emit(salida)

func _refrescar_progreso() -> void:
	progreso.text = tr("RAW_TOTAL").format({"count": total_procesados})

func _refrescar_puntos() -> void:
	puntos.text = zona_central.puntos_progreso()
