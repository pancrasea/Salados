extends Area2D

@onready var waiting: AnimatedSprite2D = $Waiting
@onready var called: Sprite2D = $Called
@onready var running: Sprite2D = $Running
@onready var _station: BackStation = get_parent() as BackStation

const REFILL_MENU = preload("res://src/ui/MenuRefill.tscn")
var menu_node: Node = null

func _ready() -> void:
	GameEvents.call_refill_item.connect(_on_call_item_refill)
	_station.refill_finished.connect(_on_refill_finished)

func _on_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	# Filtra el toque antes de cambiar sprites, incluso si llega un evento en cola.
	if not input_pickable or not is_visible_in_tree() or not _station.can_refill():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		waiting.hide()
		called.show()
		running.hide()
		mostrar_componente()

func mostrar_componente():
	if not _station.can_refill():
		return
	if not is_instance_valid(menu_node):
		menu_node = REFILL_MENU.instantiate()
		add_child(menu_node)
		var refill_panel := menu_node.get_node("Panel") as Control
		refill_panel.visibility_changed.connect(_on_refill_menu_visibility_changed.bind(refill_panel))
	
	menu_node.show()
	var panel = menu_node.get_node("Panel")
	# El menú puede reutilizarse, así que toma la disponibilidad de esta estación.
	var juice_button: TextureButton = panel.get_node("VBoxContainer/GridContainer/OrangeButton")
	juice_button.visible = _station.juice_enabled
	panel.show()


func _on_refill_menu_visibility_changed(panel: Control) -> void:
	if not panel.visible and _station.can_refill():
		_on_refill_finished()


func _on_call_item_refill():
	input_pickable = false
	waiting.visible = false
	called.visible = false
	running.visible = true

	# Solo la salida animada tiene su propio tiempo. El regreso depende del cooldown.
	await get_tree().create_timer(0.5, false).timeout
	running.hide()


func _on_refill_finished() -> void:
	waiting.visible = true
	called.visible = false
	running.visible = false
	input_pickable = true
