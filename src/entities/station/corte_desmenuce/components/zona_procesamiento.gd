extends PanelContainer
class_name ZonaProcesamiento

## Zona de preparación. El modo central muestra hasta tres crudos en fila;
## `procesar_click` completa uno a la vez, de izquierda a derecha.
signal ingrediente_terminado(ingrediente_id: StringName)

## 2 acepta ambas preparaciones en la zona central; 0 y 1 conservan las zonas.
@export_enum("Cortar:0", "Desmenuzar:1", "Ambos:2") var tipo_aceptado: int = 0
## Claves del CSV para el título y la ayuda de cada instancia de la zona.
@export var titulo_visible: String = "PROCESS_CUT_TITLE"
@export var ayuda_visible: String = "PROCESS_THREE_CLICKS"

const MAX_INGREDIENTES: int = 3

var actual: EncebolladoIngrediente
var clics: int = 0
var _ingredientes: Array[EncebolladoIngrediente] = [null, null, null]
## Orden de llegada de los espacios ocupados; los iconos y puntos no se mueven.
var _turnos: Array[int] = []
var _world_icons: Array[Sprite2D] = []

@onready var titulo: Label = $Contenido/Titulo
@onready var instruccion: Label = $Contenido/Instruccion
@onready var etiqueta_ingrediente: Label = $Contenido/Ingrediente
@onready var icono_ingrediente: TextureRect = $Contenido/IconoIngrediente
@onready var fila: HBoxContainer = $Contenido/FilaIngredientes
@onready var indicador: Label = $Contenido/IndicadorClics
@onready var barra: ProgressBar = $Contenido/BarraProgreso
@onready var estado: Label = $Contenido/Estado

func _ready() -> void:
	titulo.text = tr(titulo_visible)
	instruccion.text = tr(ayuda_visible)
	fila.visible = tipo_aceptado == 2
	if tipo_aceptado == 2:
		# El DropArea recibe los clics; la UI solo muestra los iconos.
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		fila.mouse_filter = Control.MOUSE_FILTER_IGNORE
		($Contenido as VBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
		etiqueta_ingrediente.hide()
		estado.hide()
		indicador.hide()
		barra.hide()
		for indice in range(MAX_INGREDIENTES):
			_dibujar_espacio(indice)
	_dibujar_estado()


## Los íconos de la cola quedan atados a los centros editados en la escena.
func set_visual_slots(slots: Array[Marker2D]) -> void:
	fila.hide()
	for slot in slots:
		var icon := Sprite2D.new()
		slot.add_child(icon)
		_world_icons.append(icon)

## Conserva el significado original: hay al menos un ingrediente en proceso.
func esta_ocupada() -> bool:
	if tipo_aceptado == 2:
		return cantidad_en_fila() > 0
	return actual != null

## Permite otro crudo solo cuando queda un espacio libre en la fila central.
func tiene_espacio() -> bool:
	if tipo_aceptado == 2:
		return cantidad_en_fila() < MAX_INGREDIENTES
	return not esta_ocupada()


func cantidad_en_fila() -> int:
	var cantidad := 0
	for dato in _ingredientes:
		if dato != null:
			cantidad += 1
	return cantidad

## Cuenta los crudos pendientes cuyo preparado ocupará cupo en el almacén.
func pendientes_de(item: ItemData) -> int:
	var cantidad := 0
	for dato in _ingredientes:
		if dato != null and dato.item_entrada == item:
			cantidad += 1
	return cantidad

func primer_pendiente() -> EncebolladoIngrediente:
	return _ingredientes[_turnos[0]] if not _turnos.is_empty() else null

## Mantiene nueve contornos fijos. Las ternas se muestran en orden inverso
## al de entrada para vaciarse de derecha a izquierda, igual que sus puntos.
func puntos_progreso() -> String:
	var grupos: PackedStringArray = []
	for indice in range(MAX_INGREDIENTES - 1, -1, -1):
		var marcas: PackedStringArray = []
		for punto in range(3):
			var lleno := _ingredientes[indice] != null \
				and (_turnos.is_empty() or indice != _turnos[0] or punto < 3 - clics)
			marcas.append("●" if lleno else "○")
		grupos.append(" ".join(marcas))
	return "   ".join(grupos)

## Añade al primer espacio libre sin reiniciar los clics de los demás.
func empezar(dato: EncebolladoIngrediente) -> void:
	if dato == null:
		return
	if tipo_aceptado != 2 and int(dato.preparacion) != tipo_aceptado:
		return
	if tipo_aceptado == 2:
		for indice in range(MAX_INGREDIENTES):
			if _ingredientes[indice] == null:
				_ingredientes[indice] = dato
				_turnos.append(indice)
				_dibujar_espacio(indice)
				return
		return
	if actual != null:
		return
	actual = dato
	clics = 0
	_dibujar_estado()

func _gui_input(event: InputEvent) -> void:
	if tipo_aceptado == 2 or actual == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		clics = min(clics + 1, actual.clics_necesarios)
		
		AudioManager.play_sound(AudioManager.SFX.KNIFE_CUT)

		var terminado: bool = clics >= actual.clics_necesarios
		var terminado_id: StringName = actual.id
		var texto_final: String = actual.texto_resultado()
		_dibujar_estado()
		accept_event()
		if terminado:
			actual = null
			icono_ingrediente.texture = null
			icono_ingrediente.hide()
			etiqueta_ingrediente.text = "✓ " + texto_final
			estado.text = tr("PROCESS_DONE")
			indicador.text = tr("PROCESS_COMPLETE")
			ingrediente_terminado.emit(terminado_id)

## Un clic en cualquier punto del DropArea avanza solo el primer ingrediente.
func procesar_click() -> void:
	if tipo_aceptado != 2 or _turnos.is_empty():
		return
	var indice := _turnos[0]
	var dato := _ingredientes[indice]
	clics = mini(clics + 1, dato.clics_necesarios)
	AudioManager.play_sound(AudioManager.SFX.KNIFE_CUT)
	if clics >= dato.clics_necesarios:
		_ingredientes[indice] = null
		_turnos.pop_front()
		clics = 0
		_dibujar_espacio(indice)
		ingrediente_terminado.emit(dato.id)

func _dibujar_espacio(indice: int) -> void:
	var dato := _ingredientes[indice]
	var texture := dato.item_entrada.icon if dato != null and dato.item_entrada != null else null
	if indice < _world_icons.size():
		var icon_world := _world_icons[indice]
		icon_world.texture = texture
		if texture != null:
			icon_world.scale = Vector2.ONE * (115.0 / maxf(texture.get_width(), texture.get_height()))
		return
	var espacio := fila.get_child(indice) as Control
	var icono := espacio.get_node("Icono") as TextureRect
	icono.texture = texture
	icono.visible = icono.texture != null

func _dibujar_estado() -> void:
	if tipo_aceptado == 2:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		return

	var estilo := StyleBoxFlat.new()
	var tipo_visible := int(actual.preparacion) if actual != null else tipo_aceptado
	estilo.bg_color = Color("eff5fc00")
	estilo.border_color = Color("eff5fc00")
	estilo.set_border_width_all(3)
	estilo.set_corner_radius_all(12)
	estilo.content_margin_left = 14
	estilo.content_margin_top = 12
	estilo.content_margin_right = 14
	estilo.content_margin_bottom = 12
	add_theme_stylebox_override("panel", estilo)

	if actual == null:
		icono_ingrediente.texture = null
		icono_ingrediente.hide()
		etiqueta_ingrediente.text = tr("PROCESS_AVAILABLE")
		indicador.text = "○ ○ ○"
		barra.max_value = 3
		barra.value = 0
		estado.text = tr("PROCESS_DRAG_HERE")
		return

	etiqueta_ingrediente.text = tr(actual.nombre_visible)
	icono_ingrediente.texture = actual.item_entrada.icon if actual.item_entrada != null else null
	icono_ingrediente.visible = icono_ingrediente.texture != null
	barra.max_value = actual.clics_necesarios
	barra.value = clics
	var marcas: PackedStringArray = []
	for i in range(actual.clics_necesarios):
		marcas.append("●" if i < clics else "○")
	indicador.text = " ".join(marcas)
	estado.text = tr("PROCESS_CLICKS").format({"current": clics, "total": actual.clics_necesarios})
