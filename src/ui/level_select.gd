extends Control

const BUTTON_STYLE = preload("res://src/ui/menu_button_style.gd")
const LevelCircle = preload("res://src/ui/level_circle.gd")
const MAX_CUSTOMER_PORTRAITS := 3

@onready var modal: Control = $LevelDetails
@onready var modal_center: CenterContainer = $LevelDetails/Center
@onready var level_title: Label = $LevelDetails/Center/Panel/Margin/Content/Title
@onready var customers_row: HBoxContainer = $LevelDetails/Center/Panel/Margin/Content/CustomersFrame/Margin/Customers
@onready var duration_label: Label = $LevelDetails/Center/Panel/Margin/Content/Duration
@onready var goal_label: Label = $LevelDetails/Center/Panel/Margin/Content/Goal
@onready var play_button: Button = $LevelDetails/Center/Panel/Margin/Content/Play

var _selected_level: LevelConfig
var _modal_tween: Tween
var _portrait_textures: Dictionary[Texture2D, Texture2D] = {}


func _ready() -> void:
	$Heading/Title.text = tr("LEVEL_SELECT_TITLE")
	$Heading/Bank.text = tr("LEVEL_BANK").format({"amount": GameManager.bank_money})
	var levels := GameManager.get_levels()
	# Los círculos son nodos editables; sus posiciones se conservan en la escena.
	for index in $Circles.get_child_count():
		var circle := $Circles.get_child(index) as LevelCircle
		circle.visible = index < levels.size()
		if not circle.visible:
			continue
		var level: LevelConfig = levels[index]
		circle.set_unlocked(GameManager.is_level_unlocked(level))
		circle.pressed.connect(_open_level_details.bind(level))
	BUTTON_STYLE.apply($Back)
	$Back.pressed.connect(GameManager.go_to_menu)
	BUTTON_STYLE.apply(play_button)
	play_button.pressed.connect(_on_play_pressed)
	$LevelDetails/Dim.gui_input.connect(_on_overlay_input)


## Los niveles bloqueados permiten ver la ficha; Jugar respeta el desbloqueo.
func _open_level_details(level: LevelConfig) -> void:
	_selected_level = level
	level_title.text = tr(level.title_key)
	var completed := bool(GameManager.completed_levels.get(level.level_id, false))
	var stars := clampi(int(GameManager.best_stars.get(level.level_id, 1 if completed else 0)), 0, 3)
	var rating: Label = $LevelDetails/Center/Panel/Margin/Content/Rating
	rating.text = "★".repeat(stars) + "☆".repeat(3 - stars)
	rating.visible = completed
	var seconds := roundi(level.balance.day_duration) if level.balance != null else 120
	duration_label.text = tr("LEVEL_DETAIL_TIME").format({"time": "%d:%02d" % [seconds / 60, seconds % 60]})
	goal_label.text = tr("LEVEL_DETAIL_GOAL").format({"amount": level.money_goal})
	var unlocked := GameManager.is_level_unlocked(level)
	play_button.disabled = not unlocked
	play_button.text = tr("MENU_PLAY" if unlocked else "LEVEL_LOCKED")
	for child in customers_row.get_children():
		customers_row.remove_child(child)
		child.queue_free()
	var customers: Array[CustomerData] = level.customer_pool.duplicate()
	# Prioriza al cliente inicial dentro de los tres retratos disponibles.
	if level.first_customer != null:
		customers.erase(level.first_customer)
		customers.push_front(level.first_customer)
	for customer in customers:
		if customer == null or customer.texture == null:
			continue
		var portrait := TextureRect.new()
		portrait.texture = _fit_portrait_texture(customer.texture)
		var height := customers_row.custom_minimum_size.y
		var texture_size := portrait.texture.get_size()
		portrait.custom_minimum_size.x = ceilf(height * texture_size.x / maxf(texture_size.y, 1.0))
		portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		portrait.size_flags_vertical = Control.SIZE_FILL
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		customers_row.add_child(portrait)
		if customers_row.get_child_count() == MAX_CUSTOMER_PORTRAITS:
			break
	modal.show()
	_animate_details(0.0, false)


## Recorta el margen transparente para que la altura corresponda al personaje.
func _fit_portrait_texture(texture: Texture2D) -> Texture2D:
	if _portrait_textures.has(texture):
		return _portrait_textures[texture]
	var source := texture.get_image()
	var fitted := texture
	if source != null and not source.is_empty():
		var bounds := source.get_used_rect()
		if bounds.has_area():
			var trimmed := AtlasTexture.new()
			trimmed.atlas = texture
			trimmed.region = Rect2(bounds)
			trimmed.filter_clip = true
			fitted = trimmed
	_portrait_textures[texture] = fitted
	return fitted


func _on_overlay_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_animate_details(get_viewport_rect().size.y, true)
		get_viewport().set_input_as_handled()


## Anima el contenedor para que el panel conserve su centrado y tamaño de contenido.
func _animate_details(target_y: float, closing: bool) -> void:
	if _modal_tween != null and _modal_tween.is_valid():
		_modal_tween.kill()
	if not closing:
		modal_center.position.y = get_viewport_rect().size.y
	_modal_tween = create_tween()
	_modal_tween.tween_property(modal_center, "position:y", target_y, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN if closing else Tween.EASE_OUT)
	if closing:
		_modal_tween.tween_callback(modal.hide)


func _on_play_pressed() -> void:
	_choose_level(_selected_level)


## Selecciona primero los datos; Main realiza la transición negra.
func _choose_level(level: LevelConfig) -> void:
	if level == null or not GameManager.is_level_unlocked(level):
		return
	play_button.disabled = true
	GameManager.select_level(level, true)
	GameManager.go_to_game()
