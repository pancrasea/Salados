extends CanvasLayer

## Cursor de la partida activa. En menús, pausas y minijuegos vuelve el cursor
## del sistema; la zona de corte usa la misma hitbox que procesa sus clics.
@onready var hand: Sprite2D = $Mano
@onready var knife: Sprite2D = $Cuchillo
@onready var navigation: CanvasLayer = $"../MouseInteraction"

var _custom_cursor_active: bool = false
var _knife_active: bool = false
var _cut_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hand.hide()
	knife.hide()
	# El PNG tiene margen transparente: (398, 434) es la esquina visible del mango.
	knife.offset = knife.texture.get_size() / 2.0 - Vector2(398.0, 434.0)


func _process(_delta: float) -> void:
	var active := navigation.visible and not get_tree().paused
	if active != _custom_cursor_active:
		_custom_cursor_active = active
		# El cursor del sistema permanece visible al probar la rama mobile en PC.
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var on_board := active and _mouse_over_cutting_board()
	if on_board != _knife_active:
		_knife_active = on_board
		if _cut_tween != null:
			_cut_tween.kill()
		knife.rotation_degrees = 0.0
	# En móvil solo se dibuja el cuchillo al interactuar con la tabla.
	knife.visible = on_board
	var mouse_position := get_viewport().get_mouse_position()
	knife.position = mouse_position


## Anima el corte alrededor de la esquina inferior derecha, fija en el clic.
func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT or not click.pressed:
		return
	if not _custom_cursor_active or not _mouse_over_cutting_board():
		return
	if _cut_tween != null:
		_cut_tween.kill()
	knife.rotation_degrees = 0.0
	_cut_tween = create_tween()
	_cut_tween.tween_property(knife, "rotation_degrees", -45.0, 0.08)
	_cut_tween.tween_property(knife, "rotation_degrees", 0.0, 0.12)


func _mouse_over_cutting_board() -> bool:
	var manager := get_node_or_null("/root/GameManager")
	if manager == null or int(manager.call("current_side")) != 1:
		return false
	var station := manager.call("get_station", 1) as CorteDesmenuce
	return is_instance_valid(station) and station.mouse_over_cutting_area()


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
