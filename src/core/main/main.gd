extends Control

@onready var scene_layer: CanvasLayer = $SceneLayer
@onready var mouse_interaction: CanvasLayer = $MouseInteraction
@onready var hud: CanvasLayer = $HUD
@onready var visual_effects: CanvasLayer = $VisualEffects
@onready var _tutorial_skip_layer: CanvasLayer = $TutorialSkipLayer
@onready var _tutorial_skip_button: Button = $TutorialSkipLayer/Screen/Skip

# Escenas de pantallas
const MAIN_MENU_SCENE = preload("res://src/ui/MainMenu.tscn")
const LEVEL_SELECT_SCENE = preload("res://src/ui/LevelSelect.tscn")
const GALLERY_SCENE = preload("res://src/ui/GalleryView.tscn")
const CREDITS_SCENE = preload("res://src/ui/CreditsView.tscn")
const BUTTON_STYLE := preload("res://src/ui/menu_button_style.gd")
# Panel de resumen de fin de día (ganado/renta/saldo).
const END_OF_DAY_SCENE = preload("res://src/ui/EndOfDay.tscn")
const FINAL_SCREEN_SCENE = preload("res://src/ui/FinalScreen.tscn")
const TUTORIAL_SCENE = preload("res://src/ui/TutorialSlides.tscn")
const DIALOGUE_SCENE = preload("res://src/ui/DialogueBox.tscn")
const LEVEL_ONE_CINEMATIC_SCENE = preload("res://src/ui/LevelOneCinematic.tscn")
const BOSS_PLACEHOLDER_SCENE = preload("res://src/ui/BossPlaceholder.tscn")
const BOSS_PHASE_SCRIPT = preload("res://src/ui/boss_placeholder.gd")
const MILO_CUSTOMER: CustomerData = preload("res://resources/customers/milo.tres")
const RAW_FISH: ItemData = preload("res://resources/items/item_albacora.tres")
const PREPARED_FISH: ItemData = preload("res://resources/items/pescado_desmenuzado.tres")
const ENCEBOLLADO: ItemData = preload("res://resources/items/encebollado.tres")
enum TutorialDialogueStep {
	INACTIVE, WAIT_FOR_LEFT, SELECT_RAW, CUT, PLATE_INGREDIENTS, PLATE_SOUP,
	DISPATCH, WAIT_FOR_FRONT, WAIT_FOR_DELIVERY, WAIT_FOR_JUICE_STATION,
	SERVE_JUICES, DISPATCH_JUICES,
	WAIT_FOR_FISH_STATION, WAIT_FOR_FISH_REFILL, RETURN_TO_CUT,
	DISCARD_STARTER,
}
const SPOTLIGHT_SCRIPT = preload("res://src/ui/tutorial_spotlight.gd")
## Silueta de la primera tabla de cortar en píxeles de estacion_corte.png; las
## otras dos son iguales, desplazadas CUTTING_BOARD_SPACING hacia la derecha.
const CUTTING_BOARD_POINTS: PackedVector2Array = [
	Vector2(189, 649), Vector2(412, 649), Vector2(412, 658), Vector2(304, 833), Vector2(81, 833), Vector2(81, 824),
]
const CUTTING_BOARD_SPACING := 265.0
## Borde superior de la mesa, local a CarretaAsset; tapa las piernas del cliente.
const COUNTER_EDGE := Vector2(0.0, 23.0)
const MINIGAME_INTRO_SCENE = preload("res://src/ui/MinigameIntro.tscn")
const CABLES_MINIGAME_PATH := "res://src/ui/MinigameCables.tscn"
const FUSES_MINIGAME_PATH := "res://src/ui/Minigame3.tscn"

# Escenas de las 4 estaciones
const MAIN_STATION_SCENE  = preload("res://src/entities/station/MainStation.tscn")
const BACK_STATION_SCENE  = preload("res://src/entities/station/BackStation.tscn")
const CUTTING_PLATING_SCENE = preload("res://src/entities/station/CuttingPlatingStation.tscn")
var _level_ui: Node = null
var _starting_level: bool = false
var _menu_scale_aspect: Window.ContentScaleAspect
var _minigame_modal: MinigameDemo = null
var _minigame_intro: MinigameIntro = null
var _pending_minigame_scene: PackedScene = null
var _music_paused_for_minigame: bool = false
var _tutorial_modal: TutorialSlides = null
var _intro_dialogue: DialogueBox = null
var _level_cinematic: LevelOneCinematic
var _victory_credits: Control
var _boss_phase: Node2D
## Botón de pruebas del nivel 5; solo existe en builds de depuración.
var _debug_boss_button: Button
## Salta la cinemática y los diálogos previos al jefe cuando se usó el botón.
var _debug_direct_boss := false
var _tutorial_dialogue_step := TutorialDialogueStep.INACTIVE
var _guided_tutorial_active := false
var _tutorial_resume_game: bool = false
var _spotlight: Node2D
var _tutorial_cut: CorteDesmenuce
var _tutorial_prep: PreparationStation
var _tutorial_milo: CustomerBase
var _tutorial_back: BackStation
var _juice_tutorial_milo: Sprite2D
var _tutorial_juices_sent := 0
var _prepared_selected: Array[String] = []

func _ready() -> void:
	BUTTON_STYLE.apply(_tutorial_skip_button)
	_tutorial_skip_button.pressed.connect(_skip_guided_tutorial)
	$PauseLayer/MenuPause.visibility_changed.connect(_sync_tutorial_skip)
	var spotlight_layer := CanvasLayer.new()
	spotlight_layer.layer = 15
	add_child(spotlight_layer)
	_spotlight = SPOTLIGHT_SCRIPT.new()
	spotlight_layer.add_child(_spotlight)
	_spotlight.hide()
	if OS.is_debug_build():
		_create_debug_boss_button()
	GameManager.main = self
	GameManager.minigame_requested.connect(_on_minigame_requested)
	GameManager.monkey_intro_requested.connect(_on_monkey_intro_requested)
	GameManager.station_changed.connect(_on_tutorial_station_changed)
	get_tree().paused = false
	mouse_interaction.hide()
	hud.hide()
	change_screen(MAIN_MENU_SCENE)


# Limpia SceneLayer y carga la nueva pantalla
func change_screen(scene: PackedScene) -> void:
	for child in scene_layer.get_children():
		child.queue_free()
	scene_layer.add_child(scene.instantiate())


## Muestra el catálogo cuando Play no tiene un intento pendiente.
func show_level_select() -> void:
	change_screen(LEVEL_SELECT_SCENE)


## Abre la galería desde el menú sin iniciar una jornada.
func show_gallery() -> void:
	change_screen(GALLERY_SCENE)


## Abre los créditos desde el menú sin iniciar una jornada.
func show_credits() -> void:
	change_screen(CREDITS_SCENE)


# Inicia el juego: instancia las 4 estaciones en SceneLayer y las registra en GameManager
func start_game() -> void:
	if _starting_level:
		return
	_starting_level = true
	_cancel_boss_phase()
	AudioManager.stop_boss_music()
	_reset_guided_tutorial()
	var transition := CanvasLayer.new()
	transition.layer = 100
	add_child(transition)
	var curtain := ColorRect.new()
	curtain.color = Color(0, 0, 0, 0)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	transition.add_child(curtain)
	# Al reiniciar desde pausa o derrota, el intento anterior queda congelado.
	var fade_in := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade_in.tween_property(curtain, "color:a", 1.0, 0.25)
	await fade_in.finished
	var level: LevelConfig = GameManager.selected_level
	var resuming := level != null and not GameManager.get_checkpoint(level.level_id).is_empty()
	var run_tutorial := level != null and level.level_id == "level_1" and not resuming
	if run_tutorial or (level != null and level.level_id == "level_5" and not resuming):
		_level_cinematic = LEVEL_ONE_CINEMATIC_SCENE.instantiate() as LevelOneCinematic
		_level_cinematic.level_id = level.level_id
		add_child(_level_cinematic)
		await _level_cinematic.finished
		_level_cinematic.queue_free()
		_level_cinematic = null
	# Limpiar pantalla anterior
	for child in scene_layer.get_children():
		child.free()

	var stations: Dictionary = {}

	var configs: Array = [
		[GameManager.Side.FRONT, level.front_station if level != null and level.front_station != null else MAIN_STATION_SCENE],
		[GameManager.Side.LEFT, CUTTING_PLATING_SCENE],
		[GameManager.Side.BACK,  level.back_station if level != null and level.back_station != null else BACK_STATION_SCENE],
	]

	for cfg in configs:
		var side: int = cfg[0]
		var packed: PackedScene = cfg[1]
		var node := packed.instantiate()
		# Solo cambia el arte frontal: el spawner y las colisiones siguen en la escena.
		
		if side == GameManager.Side.FRONT and level != null and level.front_background != null:
			var backdrop := node.get_node_or_null("Fondo") as TextureRect
			if backdrop != null:
				backdrop.texture = level.front_background
				backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
				
		node.hide()
		scene_layer.add_child(node)
		stations[side] = node

	GameManager.setup_stations(stations)
	if run_tutorial:
		var preparation := GameManager.get_station(GameManager.Side.RIGHT) as PreparationStation
		if preparation != null:
			preparation.encebollado_preparado.connect(_on_tutorial_plate_prepared)
			preparation.ingredient_added.connect(_on_tutorial_ingredient_added)
			_tutorial_prep = preparation
			var bell := preparation.get_node("ZonaDespacho/DispatchZone") as DispatchZone
			bell.dispatched.connect(_on_tutorial_dispatched)
	# La Sección 2 (corte/desmenuce) alimenta el almacén que consume la
	# Sección 3 (preparación).
	var corte := GameManager.get_station(GameManager.Side.LEFT) as CorteDesmenuce
	if corte != null and GameManager.warehouse != null:
		corte.item_preparado.connect(GameManager.warehouse.agregar)
		if run_tutorial:
			_tutorial_cut = corte
			corte.raw_selected.connect(_on_tutorial_raw_selected)
			corte.item_preparado.connect(_on_tutorial_cut_finished)
	# Registrar el CustomerSpawner de la estación principal en el HUD para que
	# muestre las órdenes activas en el panel inferior.
	var main_station: Node = stations.get(GameManager.Side.FRONT)
	var spawner: CustomerSpawner = null
	if main_station != null:
		spawner = main_station.get_node_or_null("CustomerSpawner") as CustomerSpawner
	if spawner != null:
		GameManager.configure_customers(spawner)
		if run_tutorial and level.first_customer != null:
			spawner.customer_spawned.connect(_on_tutorial_customer_spawned.bind(level.first_customer))
		hud.call("register_spawner", spawner)
	if is_instance_valid(_level_ui):
		_level_ui.queue_free()
	_level_ui = null
	if level != null and level.ui_scene != null:
		_level_ui = level.ui_scene.instantiate()
		add_child(_level_ui)
	if level != null and level.music != null:
		AudioManager.play_stream(level.music, level.music_volume_db)
	else:
		AudioManager.play_music(AudioManager.MUSIC.GAME_TRACK)
	# start_day diferido: el timer y el spawner arrancan al cerrar el banner.
	visual_effects.call("reset_for_level")
	GameManager.start_day(true)
	if not GameManager.day_ended.is_connected(_on_day_ended):
		GameManager.day_ended.connect(_on_day_ended, CONNECT_ONE_SHOT)
	get_tree().paused = false
	mouse_interaction.show()
	hud.show()
	visual_effects.show()
	# Banner de objetivo: onboarding mínimo. Al cerrarse arranca el día real.
	var banner := hud.get_node_or_null("ObjectiveBanner") as Control
	if banner != null:
		banner.hide()
#	var hud_typed := hud as Node
#	if not resuming:
#		hud_typed.connect("objective_banner_closed", _on_objective_banner_closed, CONNECT_ONE_SHOT)
	var fade_out := create_tween()
	fade_out.tween_property(curtain, "color:a", 0.0, 0.25)
	await fade_out.finished
	transition.queue_free()
	_starting_level = false
	# Los diálogos de entrada de Milo se muestran antes de iniciar la jornada.
	# Genera solo el pedido de Milo durante el tutorial, sin activar el spawner.
	if run_tutorial and spawner != null \
	and spawner.first_customer != null and spawner.spawn_customer() != null:
		_guided_tutorial_active = true
		_sync_tutorial_skip()
		_tutorial_back = GameManager.get_station(GameManager.Side.BACK) as BackStation
		_tutorial_back.refill_finished.connect(_on_tutorial_fish_refilled)
		_begin_guided_discard(main_station)
	elif level != null and level.level_id == "level_2" and not resuming:
		_tutorial_back = GameManager.get_station(GameManager.Side.BACK) as BackStation
		if _tutorial_back != null and _tutorial_back.juice_enabled:
			_guided_tutorial_active = true
			_sync_tutorial_skip()
			_juice_tutorial_milo = _show_milo_in_queue(main_station)
			_tutorial_back.juice_tutorial_active = true
			_tutorial_back.juice_served.connect(_on_tutorial_juice_served)
			var bell := _tutorial_back.get_node("ZonaDespacho/DispatchZone") as DispatchZone
			bell.dispatched.connect(_on_tutorial_juice_dispatched)
			_open_dialogue(DialogueBox.Speaker.MILO, "LEVEL_TWO_DIALOGUE_JUICE", _begin_guided_juices)
		else:
			_on_objective_banner_closed()
	elif level != null and level.level_id == "level_3":
		var milo := _show_milo_in_queue(main_station)
		_open_dialogue(DialogueBox.Speaker.MILO, "LEVEL_THREE_DIALOGUE_INTRO",
			_show_milo_intro_followup.bind(milo, "LEVEL_THREE_DIALOGUE_TOPPINGS"))
	elif level != null and level.level_id == "level_4":
		var milo := _show_milo_in_queue(main_station)
		_open_dialogue(DialogueBox.Speaker.MILO, "LEVEL_FOUR_DIALOGUE_INTRO", _finish_milo_intro.bind(milo))
	else:
		_on_objective_banner_closed()


## Pausa la jornada durante la línea y ejecuta la continuación al cerrarla.
func _open_dialogue(speaker: DialogueBox.Speaker, text_key: String, after: Callable = Callable()) -> void:
	get_tree().paused = true
	if is_instance_valid(_spotlight):
		_spotlight.hide()
	_intro_dialogue = DIALOGUE_SCENE.instantiate() as DialogueBox
	add_child(_intro_dialogue)
	_intro_dialogue.show_line(speaker, tr(text_key))
	_intro_dialogue.dismissed.connect(_on_intro_dialogue_dismissed.bind(after), CONNECT_ONE_SHOT)


func _on_intro_dialogue_dismissed(after: Callable) -> void:
	_intro_dialogue.queue_free()
	_intro_dialogue = null
	if after.is_valid():
		after.call()
	else:
		get_tree().paused = false
	_refresh_spotlight()


func _begin_guided_preparation() -> void:
	_tutorial_cut.guided_selection = true
	_tutorial_cut.guided_can_select = false
	_tutorial_cut.guided_can_cut = false
	_tutorial_prep.guided_mode = 0
	_set_guided_step(TutorialDialogueStep.WAIT_FOR_FISH_STATION)
	get_tree().paused = false


## Un plato de muestra enseña el descarte sin consumir materia prima ni almacén.
func _begin_guided_discard(front: Node) -> void:
	var plate := ENCEBOLLADO.duplicate() as ItemData
	plate.preparation_ingredients = [PREPARED_FISH, PREPARED_FISH, PREPARED_FISH]
	var zone := front.get_node("DraggableZone") as DraggableZone
	if not zone.receive(plate):
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_GUIDE_FISH_MISSING", _begin_guided_preparation)
		return
	var trash := front.get_node("TrashBin") as TrashBin
	trash.discarded.connect(_on_tutorial_starter_discarded)
	_set_guided_step(TutorialDialogueStep.DISCARD_STARTER)
	_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_GUIDE_DISCARD")


func _on_tutorial_starter_discarded(item: BaseItem) -> void:
	if _tutorial_dialogue_step != TutorialDialogueStep.DISCARD_STARTER or item.data.item_id != "encebollado":
		return
	_set_guided_step(TutorialDialogueStep.WAIT_FOR_FISH_STATION)
	_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_GUIDE_FISH_MISSING", _begin_guided_preparation)


## Permite volver a corte únicamente después de recibir el pescado de Milo.
func _on_tutorial_fish_refilled() -> void:
	if _tutorial_dialogue_step != TutorialDialogueStep.WAIT_FOR_FISH_REFILL \
	or GameManager.materia_prima.cantidad_de(RAW_FISH) == 0:
		return
	_set_guided_step(TutorialDialogueStep.RETURN_TO_CUT)
	_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_GUIDE_FISH_READY")


## Dos líneas consecutivas durante la primera aparición real del mono.
func _on_monkey_intro_requested() -> void:
	_open_dialogue(DialogueBox.Speaker.MILO, "MONKEY_INTRO_ALIVE", _show_monkey_intro_followup)


func _show_monkey_intro_followup() -> void:
	_open_dialogue(DialogueBox.Speaker.MILO, "MONKEY_INTRO_OFFER")


func _begin_guided_juices() -> void:
	_set_guided_step(TutorialDialogueStep.WAIT_FOR_JUICE_STATION)
	get_tree().paused = false


func _on_tutorial_juice_served(count_on_table: int) -> void:
	if _tutorial_dialogue_step == TutorialDialogueStep.SERVE_JUICES and count_on_table >= BackStation.JUICE_TUTORIAL_COUNT:
		_set_guided_step(TutorialDialogueStep.DISPATCH_JUICES)
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_GUIDE_JUICE_BELL")


func _on_tutorial_juice_dispatched(item: ItemData) -> void:
	if _tutorial_dialogue_step != TutorialDialogueStep.DISPATCH_JUICES or item.item_id != "jugo_naranja":
		return
	_tutorial_juices_sent += 1
	if _tutorial_juices_sent == BackStation.JUICE_TUTORIAL_COUNT:
		_open_dialogue(DialogueBox.Speaker.MILO, "LEVEL_TWO_DIALOGUE_SALINITY", _finish_guided_juices)


func _finish_guided_juices() -> void:
	var milo := _juice_tutorial_milo
	_reset_guided_tutorial()
	_finish_milo_intro(milo)


## Milo usa el primer puesto como invitado visual, sin pedido ni temporizador.
func _show_milo_in_queue(main_station: Node) -> Sprite2D:
	var queue_origin := main_station.get_node_or_null("CustomerSpawner") as CustomerSpawner if main_station != null else null
	if queue_origin == null:
		return null
	var milo := Sprite2D.new()
	milo.texture = MILO_CUSTOMER.texture
	milo.scale = MILO_CUSTOMER.scale
	milo.position = MILO_CUSTOMER.visual_offset
	queue_origin.add_child(milo)
	return milo


## Mantiene a Milo en la fila hasta que se cierre la última línea.
func _show_milo_intro_followup(milo: Sprite2D, text_key: String) -> void:
	_open_dialogue(DialogueBox.Speaker.MILO, text_key, _finish_milo_intro.bind(milo))


func _finish_milo_intro(milo: Sprite2D) -> void:
	if is_instance_valid(milo):
		milo.hide()
		milo.queue_free()
	get_tree().paused = false
	_on_objective_banner_closed()


## Solo habilita las acciones de la fase actual; fuera de la guía no limita nada.
func _set_guided_step(step: TutorialDialogueStep) -> void:
	_tutorial_dialogue_step = step
	if is_instance_valid(_tutorial_cut):
		_tutorial_cut.guided_can_select = step == TutorialDialogueStep.SELECT_RAW or step == TutorialDialogueStep.INACTIVE
		_tutorial_cut.guided_can_cut = step == TutorialDialogueStep.CUT or step == TutorialDialogueStep.INACTIVE
		_tutorial_cut.guided_selection = step != TutorialDialogueStep.INACTIVE
	if is_instance_valid(_tutorial_prep):
		match step:
			TutorialDialogueStep.INACTIVE: _tutorial_prep.guided_mode = -1
			TutorialDialogueStep.PLATE_INGREDIENTS: _tutorial_prep.guided_mode = 1
			TutorialDialogueStep.PLATE_SOUP: _tutorial_prep.guided_mode = 2
			TutorialDialogueStep.DISPATCH, TutorialDialogueStep.WAIT_FOR_FRONT, TutorialDialogueStep.WAIT_FOR_DELIVERY: _tutorial_prep.guided_mode = 3
			_: _tutorial_prep.guided_mode = 0
	_refresh_spotlight()


## Contrato para MouseInteraction: admite clic y teclado únicamente hacia el destino.
func tutorial_allows_turn(direction: int) -> bool:
	match _tutorial_dialogue_step:
		TutorialDialogueStep.INACTIVE: return true
		TutorialDialogueStep.WAIT_FOR_LEFT: return direction == -1
		TutorialDialogueStep.WAIT_FOR_FRONT, TutorialDialogueStep.WAIT_FOR_JUICE_STATION, \
		TutorialDialogueStep.WAIT_FOR_FISH_STATION, TutorialDialogueStep.RETURN_TO_CUT: return direction == 1
	return false


## Protege el único plato de la guía ante un drop accidental en la basura
## u otra zona: en el juego libre, cualquier destino conserva su lógica.
func tutorial_allows_plate_drop(target: Node) -> bool:
	match _tutorial_dialogue_step:
		TutorialDialogueStep.INACTIVE: return true
		TutorialDialogueStep.DISCARD_STARTER: return target is TrashBin
		TutorialDialogueStep.DISPATCH: return target is DispatchZone
		TutorialDialogueStep.WAIT_FOR_DELIVERY: return target == _tutorial_milo
	return false


func _on_tutorial_station_changed(side: int) -> void:
	if side == GameManager.Side.BACK and _tutorial_dialogue_step == TutorialDialogueStep.WAIT_FOR_FISH_STATION:
		_set_guided_step(TutorialDialogueStep.WAIT_FOR_FISH_REFILL)
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_GUIDE_FISH_REFILL")
	elif side == GameManager.Side.LEFT and _tutorial_dialogue_step == TutorialDialogueStep.RETURN_TO_CUT:
		_set_guided_step(TutorialDialogueStep.SELECT_RAW)
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_DIALOGUE_PREP")
	elif side == GameManager.Side.BACK and _tutorial_dialogue_step == TutorialDialogueStep.WAIT_FOR_JUICE_STATION:
		_set_guided_step(TutorialDialogueStep.SERVE_JUICES)
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_GUIDE_SERVE_JUICES")
	elif side == GameManager.Side.LEFT and _tutorial_dialogue_step == TutorialDialogueStep.WAIT_FOR_LEFT:
		_set_guided_step(TutorialDialogueStep.SELECT_RAW)
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_DIALOGUE_PREP")
	elif side == GameManager.Side.FRONT and _tutorial_dialogue_step == TutorialDialogueStep.WAIT_FOR_FRONT:
		_set_guided_step(TutorialDialogueStep.WAIT_FOR_DELIVERY)
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_DIALOGUE_DELIVER")


func _on_tutorial_raw_selected(_item: ItemData) -> void:
	if _tutorial_dialogue_step == TutorialDialogueStep.SELECT_RAW and _tutorial_cut.guided_selected_ids.size() == 3:
		_set_guided_step(TutorialDialogueStep.CUT)
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_GUIDE_CUT")


func _on_tutorial_cut_finished(_item: ItemData) -> void:
	if _tutorial_dialogue_step == TutorialDialogueStep.CUT and _tutorial_cut.total_procesados == 3:
		_set_guided_step(TutorialDialogueStep.PLATE_INGREDIENTS)
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_GUIDE_PLATE")


func _on_tutorial_ingredient_added(item: ItemData) -> void:
	if _tutorial_dialogue_step != TutorialDialogueStep.PLATE_INGREDIENTS:
		return
	_prepared_selected.append(item.item_id)
	if _prepared_selected.size() == 3:
		_set_guided_step(TutorialDialogueStep.PLATE_SOUP)
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_GUIDE_SOUP")


func _on_tutorial_plate_prepared() -> void:
	if _tutorial_dialogue_step != TutorialDialogueStep.PLATE_SOUP:
		return
	_set_guided_step(TutorialDialogueStep.DISPATCH)
	_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_GUIDE_DISPATCH")


func _on_tutorial_dispatched(item: ItemData) -> void:
	if _tutorial_dialogue_step == TutorialDialogueStep.DISPATCH and item.item_id == "encebollado":
		_set_guided_step(TutorialDialogueStep.WAIT_FOR_FRONT)
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_GUIDE_FRONT")


func _reset_guided_tutorial() -> void:
	_guided_tutorial_active = false
	_sync_tutorial_skip()
	_set_guided_step(TutorialDialogueStep.INACTIVE)
	if is_instance_valid(_tutorial_back):
		_tutorial_back.juice_tutorial_active = false
	_tutorial_back = null
	_juice_tutorial_milo = null
	_tutorial_juices_sent = 0
	_tutorial_cut = null
	_tutorial_prep = null
	_tutorial_milo = null
	_prepared_selected.clear()


## Visible únicamente durante las dos guías, también mientras un diálogo pausa el árbol.
func _sync_tutorial_skip() -> void:
	_tutorial_skip_layer.visible = _guided_tutorial_active and not $PauseLayer/MenuPause.visible


## Libera todos los bloqueos de la guía y arranca el día con el estado actual de cocina.
func _skip_guided_tutorial() -> void:
	if not _guided_tutorial_active:
		return
	if is_instance_valid(_intro_dialogue):
		_intro_dialogue.hide()
		_intro_dialogue.queue_free()
		_intro_dialogue = null
	GameEvents.close_refill_menu.emit()
	if is_instance_valid(_tutorial_milo):
		# El primer cliente del nivel 1 permanece en la fila y recupera su paciencia normal.
		_tutorial_milo.set_process(true)
	if is_instance_valid(_juice_tutorial_milo):
		_juice_tutorial_milo.hide()
		_juice_tutorial_milo.queue_free()
	_reset_guided_tutorial()
	get_tree().paused = false
	_on_objective_banner_closed()


func _process(_delta: float) -> void:
	if _tutorial_dialogue_step != TutorialDialogueStep.INACTIVE:
		_refresh_spotlight()
	_sync_debug_boss_button()


func _create_debug_boss_button() -> void:
	# Debajo de la pausa, los minijuegos y los diálogos.
	var layer := CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	_debug_boss_button = Button.new()
	_debug_boss_button.text = "Skip fase 1 jefe"
	_debug_boss_button.focus_mode = Control.FOCUS_NONE
	_debug_boss_button.add_theme_font_size_override("font_size", 28)
	BUTTON_STYLE.apply(_debug_boss_button)
	layer.add_child(_debug_boss_button)
	_debug_boss_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_debug_boss_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_debug_boss_button.pressed.connect(_debug_skip_to_boss)
	_debug_boss_button.hide()


func _sync_debug_boss_button() -> void:
	if not is_instance_valid(_debug_boss_button):
		return
	var level := GameManager.selected_level
	var in_day := GameManager.day_running and not GameManager.minigame_active
	var in_boss := is_instance_valid(_boss_phase) and not bool(_boss_phase.call("is_minigame_active"))
	_debug_boss_button.visible = level != null and level.level_id == "level_5" and (in_day or in_boss)


## En la jornada va directo a la estación del gusanito; desde ahí, otro clic abre
## su minijuego. La jornada se liquida como ganada para conservar el flujo normal.
func _debug_skip_to_boss() -> void:
	_debug_boss_button.hide()
	if is_instance_valid(_boss_phase):
		_boss_phase.call("_open_boss_minigame")
		return
	if not GameManager.day_running:
		return
	if GameManager.day_ended.is_connected(_on_day_ended):
		GameManager.day_ended.disconnect(_on_day_ended)
	GameManager.money = maxi(GameManager.money, GameManager.selected_level.money_goal)
	_debug_direct_boss = true
	_on_day_ended()


## Resalta los crudos que faltan elegir; el clic se recibe en la caja completa.
func _focus_remaining_boxes() -> void:
	var source := _tutorial_cut.materia_prima_fuente
	for index in source.foods.size():
		if _food_key(source.foods[index]) not in _tutorial_cut.guided_selected_ids:
			_spotlight.add_sprite(_tutorial_cut._fixed_sprite_for(source.foods[index]), source.slot_regions[index])


## Resalta cada unidad visible de las pilas preparadas que faltan servir.
func _focus_remaining_stacks() -> void:
	var source := _tutorial_prep.get_node("Ingredientes") as FoodSpawner
	for child in source.get_children():
		var item := child as BaseItem
		if item == null or item.is_queued_for_deletion() or _food_key(item.data) in _prepared_selected:
			continue
		_spotlight.add_sprite(item.sprite_2d, source.stock_region_for(item.data))


func _food_key(item: ItemData) -> String:
	return item.item_id if item.item_id != "" else item.resource_path.get_file().get_basename()


## Resalta las tablas con crudos pendientes. Están pintadas en ArteEstacion, así
## que su silueta se define con puntos; el clic vale en todo el DropArea.
func _focus_cutting_boards() -> void:
	var art := _tutorial_cut.get_parent().get_node("ArteEstacion") as Sprite2D
	for index in _tutorial_cut.cutting_markers.size():
		for icon in _tutorial_cut.cutting_markers[index].get_children():
			if icon is Sprite2D and icon.texture != null:
				var board := Transform2D(0.0, Vector2(CUTTING_BOARD_SPACING * index, 0.0)) * CUTTING_BOARD_POINTS
				_spotlight.add_polygon(art, board, _tutorial_cut.drop_shape)
				_spotlight.add_sprite(icon, _tutorial_cut.drop_shape)


func _focus_bell(station: Node) -> void:
	var bell := station.get_node("ZonaDespacho/DispatchZone")
	_spotlight.add_sprite(bell.get_node("Campana"), bell.get_node("Area2D/CollisionShape2D"))


## La máscara no intercepta clics; las estaciones validan el orden de acciones.
func _refresh_spotlight() -> void:
	if not is_instance_valid(_spotlight):
		return
	_spotlight.clear_targets()
	var direction := 0
	match _tutorial_dialogue_step:
		TutorialDialogueStep.DISCARD_STARTER:
			var front := GameManager.get_station(GameManager.Side.FRONT)
			if is_instance_valid(front):
				# Solo uno de los dos cuadros del tacho está visible.
				_spotlight.add_sprite(front.get_node("TrashBin/CloseTrash"))
				_spotlight.add_sprite(front.get_node("TrashBin/OpenTrash"))
				for child in front.get_node("DraggableZone").get_children():
					if child is BaseItem and not child.is_queued_for_deletion():
						_spotlight.add_sprite(child.sprite_2d)
		TutorialDialogueStep.WAIT_FOR_LEFT, TutorialDialogueStep.WAIT_FOR_FRONT, TutorialDialogueStep.WAIT_FOR_JUICE_STATION, \
		TutorialDialogueStep.WAIT_FOR_FISH_STATION, TutorialDialogueStep.RETURN_TO_CUT:
			direction = -1 if _tutorial_dialogue_step == TutorialDialogueStep.WAIT_FOR_LEFT else 1
			var arrow := mouse_interaction.get_node("left/Flecha" if direction < 0 else "right/Flecha") as Control
			# Mismo radio que el disco de nav_arrow.gd.
			_spotlight.add_circle(arrow, arrow.size * 0.5, float(arrow.get("tamano")) * 0.5 + 8.0)
		TutorialDialogueStep.WAIT_FOR_FISH_REFILL:
			if is_instance_valid(_tutorial_back):
				# Mientras Milo sale a reponer no hay nada que pulsar ni resaltar.
				_spotlight.add_sprite(_tutorial_back.get_node("RefillerPana/Waiting"), _tutorial_back.get_node("RefillerPana/CollisionShape2D"))
				_spotlight.add_sprite(_tutorial_back.get_node("RefillerPana/Called"))
		TutorialDialogueStep.SELECT_RAW:
			_focus_remaining_boxes()
		TutorialDialogueStep.CUT:
			_focus_cutting_boards()
		TutorialDialogueStep.PLATE_INGREDIENTS:
			_focus_remaining_stacks()
		TutorialDialogueStep.PLATE_SOUP:
			var pot := _tutorial_prep.get_node("Olla") as SoupPot
			_spotlight.add_sprite(pot.get_node("Sprite2D"), pot.liquid_hitbox)
		TutorialDialogueStep.DISPATCH:
			_focus_bell(_tutorial_prep)
		TutorialDialogueStep.SERVE_JUICES:
			var spawner := _tutorial_back.get_node("VasoSpawner") as SpawnerIngredients
			var cup := spawner.current_item
			if is_instance_valid(cup) and cup.is_inside_tree():
				_spotlight.add_sprite(cup.sprite_2d)
			var jar := _tutorial_back.exprimidor
			_spotlight.add_sprite(jar.jar_full if jar.jar_full.visible else jar.jar_step1)
		TutorialDialogueStep.DISPATCH_JUICES:
			_focus_bell(_tutorial_back)
		TutorialDialogueStep.WAIT_FOR_DELIVERY:
			var front: Station = GameManager.get_station(GameManager.Side.FRONT)
			if is_instance_valid(_tutorial_milo):
				var counter := front.get_node("CarretaAsset") as Sprite2D
				_spotlight.add_sprite(_tutorial_milo.get_node("Visual"), null, (counter.get_global_transform_with_canvas() * COUNTER_EDGE).y)
			for child in front.get_node("DraggableZone").get_children():
				if child is BaseItem and child.data.item_id == "encebollado":
					_spotlight.add_sprite(child.sprite_2d)
	_spotlight.direction = direction
	_spotlight.visible = _spotlight.has_targets() and not is_instance_valid(_intro_dialogue)
	if _spotlight.visible:
		_spotlight.commit()


## Solo la entrega aceptada por el cliente de apertura completa este diálogo.
func _on_tutorial_customer_spawned(customer: CustomerBase, opening_customer: CustomerData) -> void:
	if customer.customer_data == opening_customer:
		# Milo sigue recibiendo entregas, pero su paciencia no baja durante la guía.
		customer.set_process(false)
		_tutorial_milo = customer
		customer.served.connect(_on_tutorial_milo_served, CONNECT_ONE_SHOT)


func _on_tutorial_milo_served(_customer: CustomerBase) -> void:
	if _tutorial_dialogue_step != TutorialDialogueStep.WAIT_FOR_DELIVERY:
		return
	_open_dialogue(DialogueBox.Speaker.LUCHO, "TUTORIAL_DIALOGUE_READY", _show_milo_refill_dialogue)


func _show_milo_refill_dialogue() -> void:
	_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_DIALOGUE_REFILL", _show_milo_pause_tip)


func _show_milo_pause_tip() -> void:
	_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_DIALOGUE_PAUSE_TIP", _finish_guided_preparation)


## Inicia el reloj y las llegadas normales tras la última línea de Milo.
func _finish_guided_preparation() -> void:
	_reset_guided_tutorial()
	get_tree().paused = false
	_on_objective_banner_closed()


## Abre las diapositivas a petición del jugador. Si se abren desde pausa,
## al cerrarlas se vuelve al menú de pausa.
func open_tutorial(from_pause: bool = false) -> void:
	if is_instance_valid(_tutorial_modal):
		return
	_tutorial_resume_game = not from_pause
	_tutorial_modal = TUTORIAL_SCENE.instantiate() as TutorialSlides
	add_child(_tutorial_modal)
	_tutorial_modal.finished.connect(_on_tutorial_finished)
	get_tree().paused = true


func is_tutorial_active() -> bool:
	return is_instance_valid(_intro_dialogue) or is_instance_valid(_tutorial_modal) or is_instance_valid(_level_cinematic) or is_instance_valid(_victory_credits) \
		or (is_instance_valid(_boss_phase) and bool(_boss_phase.call("is_minigame_active")))


func _on_tutorial_finished() -> void:
	_tutorial_modal.queue_free()
	_tutorial_modal = null
	if _tutorial_resume_game:
		get_tree().paused = false


# Llamado al volver al menú (oculta la UI de navegación)
func return_to_menu() -> void:
	_cancel_boss_phase()
	AudioManager.stop_boss_music()
	_reset_guided_tutorial()
	GameManager.stop_day()
	if is_instance_valid(_minigame_intro):
		_minigame_intro.queue_free()
		_minigame_intro = null
		AudioManager.end_minigame_music(_music_paused_for_minigame)
	_pending_minigame_scene = null
	if is_instance_valid(_intro_dialogue):
		_intro_dialogue.queue_free()
		_intro_dialogue = null
	if is_instance_valid(_tutorial_modal):
		_tutorial_modal.queue_free()
		_tutorial_modal = null
	AudioManager.stop_rain()
	if is_instance_valid(_minigame_modal):
		AudioManager.end_minigame_music(_music_paused_for_minigame)
		_minigame_modal.queue_free()
		_minigame_modal = null
	_music_paused_for_minigame = false
	GameManager.minigame_active = false
	GameManager.teardown_stations()
	var banner := hud.get_node_or_null("ObjectiveBanner") as Control
	if banner != null:
		banner.hide()
	if hud.is_connected("objective_banner_closed", _on_objective_banner_closed):
		hud.disconnect("objective_banner_closed", _on_objective_banner_closed)
	if is_instance_valid(_level_ui):
		_level_ui.queue_free()
	_level_ui = null
	get_tree().paused = false
	mouse_interaction.hide()
	hud.hide()
	visual_effects.hide()
	change_screen(MAIN_MENU_SCENE)


# Llamado desde menu_pause cuando se pausa el juego
func on_game_paused() -> void:
	if is_instance_valid(_boss_phase):
		return
	GameManager.stop_day()
	GameManager.save_checkpoint()


# Llamado desde menu_pause cuando se reanuda el juego
func on_game_resumed() -> void:
	if is_instance_valid(_boss_phase):
		return
	# Reanuda el timer con el tiempo que ya transcurrió (stop_day no resetea _day_elapsed)
	if _tutorial_dialogue_step == TutorialDialogueStep.INACTIVE:
		GameManager.resume_day()


# Lógica al terminar el día. Liquida la renta y muestra el resumen.
func _on_day_ended() -> void:
	GameEvents.close_refill_menu.emit()
	var settlement := GameManager.end_day()
	AudioManager.stop_rain()
	mouse_interaction.hide()
	hud.hide()
	visual_effects.hide()
	get_tree().paused = true
	if bool(settlement.get("monkey_unpaid", false)):
		var dispatch_station := GameManager.get_station(GameManager.Side.FRONT)
		if is_instance_valid(dispatch_station) and dispatch_station.has_method("show_unpaid_monkey"):
			GameManager.show_side(GameManager.Side.FRONT)
			dispatch_station.call("show_unpaid_monkey")
			# Da un momento para ver la reacción antes de cubrir la estación con el resumen.
			await get_tree().create_timer(1.0, true).timeout
	var level := GameManager.selected_level
	if level != null and level.level_id in ["level_1", "level_5"] and bool(settlement.get("won", false)):
		if level.level_id == "level_5":
			await _finish_level_five(false)
			return
		else:
			_level_cinematic = LEVEL_ONE_CINEMATIC_SCENE.instantiate() as LevelOneCinematic
			_level_cinematic.epilogue = true
			add_child(_level_cinematic)
			await _level_cinematic.finished
			_level_cinematic.queue_free()
			_level_cinematic = null
	_show_end_of_day()


func _show_end_of_day() -> void:
	var panel := END_OF_DAY_SCENE.instantiate()
	panel.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(panel)


## Reinicia el combate tras una derrota sin repetir la jornada ni la cinemática B.
func restart_boss_phase() -> void:
	await _finish_level_five(true)


## Comparte la salida del jefe entre el primer intento y sus reintentos.
func _finish_level_five(retry: bool) -> void:
	var outcome := await _play_level_five_final_story(retry)
	if outcome == BOSS_PHASE_SCRIPT.Outcome.CANCELLED:
		return
	if outcome == BOSS_PHASE_SCRIPT.Outcome.DEFEAT:
		_show_end_of_day()
		return
	# El epílogo final lleva a los créditos y a la ilustración de despedida.
	scene_layer.hide()
	var credits_layer := CanvasLayer.new()
	credits_layer.layer = 105
	add_child(credits_layer)
	_victory_credits = CREDITS_SCENE.instantiate() as Control
	_victory_credits.set("after_victory", true)
	_victory_credits.process_mode = Node.PROCESS_MODE_ALWAYS
	credits_layer.add_child(_victory_credits)
	await Signal(_victory_credits, "finished")
	credits_layer.hide()
	credits_layer.queue_free()
	scene_layer.show()
	_victory_credits = null
	add_child(FINAL_SCREEN_SCENE.instantiate())


## La historia final continúa únicamente después de superar la fase provisional del jefe.
func _play_level_five_final_story(retry: bool = false) -> int:
	AudioManager.stop_boss_music()
	var show_story := not retry and not _debug_direct_boss
	_debug_direct_boss = false
	if show_story:
		await _play_level_five_part("B")
		AudioManager.pause_boss_music()
	var outcome := await _play_boss_placeholder(show_story)
	AudioManager.stop_boss_music()
	GameManager.complete_boss_phase(outcome == BOSS_PHASE_SCRIPT.Outcome.VICTORY)
	if outcome != BOSS_PHASE_SCRIPT.Outcome.VICTORY:
		return outcome
	await _play_level_five_part("C")
	return outcome


## Separa el combate provisional de la jornada ya liquidada y sus colliders.
func _play_boss_placeholder(show_intro: bool = false) -> int:
	GameManager.teardown_stations()
	for child in scene_layer.get_children():
		child.queue_free()
	await get_tree().process_frame
	_boss_phase = BOSS_PLACEHOLDER_SCENE.instantiate() as Node2D
	var level := GameManager.selected_level
	_boss_phase.set("level_config", level)
	# Solo la primera aparición del mono en esta fase abre el diálogo de Milo.
	_boss_phase.connect("monkey_revealed", _open_dialogue.bind(DialogueBox.Speaker.MILO, "BOSS_MONKEY_REVEAL"), CONNECT_ONE_SHOT)
	scene_layer.add_child(_boss_phase)
	hud.call("set_pause_only", true)
	hud.show()
	get_tree().paused = false
	if level.boss_phase_music != null:
		AudioManager.play_stream(level.boss_phase_music, level.boss_phase_music_volume_db)
	if show_intro:
		_open_dialogue(DialogueBox.Speaker.MILO, "L5_BOSS_TUTORIAL_MILO", _show_boss_tutorial_followup)
	var outcome: int = await Signal(_boss_phase, "finished")
	if outcome != BOSS_PHASE_SCRIPT.Outcome.CANCELLED:
		get_tree().paused = true
	hud.hide()
	hud.call("set_pause_only", false)
	_boss_phase.hide()
	_boss_phase.queue_free()
	_boss_phase = null
	return outcome


## El tutorial ocurre sobre la estación del jefe antes de que arranque el recorrido.
func _show_boss_tutorial_followup() -> void:
	_open_dialogue(DialogueBox.Speaker.LUCHO, "L5_BOSS_TUTORIAL_LUCHO")


## Cancela la secuencia pendiente antes de que pausa cambie al menú o reinicie el nivel.
func _cancel_boss_phase() -> void:
	if is_instance_valid(_boss_phase):
		_boss_phase.call("cancel")


func _play_level_five_part(part: String) -> bool:
	_level_cinematic = LEVEL_ONE_CINEMATIC_SCENE.instantiate() as LevelOneCinematic
	_level_cinematic.level_id = "level_5"
	_level_cinematic.level_five_part = part
	_level_cinematic.epilogue = true
	add_child(_level_cinematic)
	await _level_cinematic.finished
	var was_skipped := _level_cinematic.skipped
	_level_cinematic.queue_free()
	_level_cinematic = null
	return was_skipped


## Sortea una escena del pool del nivel y pausa la jornada mientras está abierta.
func _on_minigame_requested() -> void:
	if is_instance_valid(_minigame_modal) or is_instance_valid(_minigame_intro):
		return
	var scene := GameManager.next_minigame_scene()
	if scene == null:
		GameManager.minigame_active = false
		return
	_open_minigame(scene)


## Pausa la jornada y muestra el aviso antes de iniciar el timer del minijuego.
func _open_minigame(scene: PackedScene) -> void:
	if scene == null or is_instance_valid(_minigame_intro) or is_instance_valid(_minigame_modal):
		return
	GameEvents.close_refill_menu.emit()
	GameManager.minigame_active = true
	_pending_minigame_scene = scene
	_music_paused_for_minigame = AudioManager.begin_minigame_music()
	_minigame_intro = MINIGAME_INTRO_SCENE.instantiate() as MinigameIntro
	_minigame_intro.configure(scene)
	add_child(_minigame_intro)
	_minigame_intro.finished.connect(_on_minigame_intro_finished)
	get_tree().paused = true


func _on_minigame_intro_finished() -> void:
	_minigame_intro.queue_free()
	_minigame_intro = null
	_minigame_modal = _pending_minigame_scene.instantiate() as MinigameDemo
	_pending_minigame_scene = null
	_minigame_modal.level_config = GameManager.selected_level
	add_child(_minigame_modal)
	_minigame_modal.finished.connect(_on_minigame_finished)


## Ganar o perder solo cierra el modal y reanuda la jornada congelada.
func _on_minigame_finished(won: bool) -> void:
	if won:
		AudioManager.play_sound(AudioManager.SFX.MINIGAME_WIN)
	GameManager.finish_minigame(won, _minigame_modal.scene_file_path in [CABLES_MINIGAME_PATH, FUSES_MINIGAME_PATH])
	_minigame_modal.hide()
	_minigame_modal.queue_free()
	_minigame_modal = null
	AudioManager.end_minigame_music(_music_paused_for_minigame)
	_music_paused_for_minigame = false
	get_tree().paused = false


# Arranca el día y el spawner cuando el jugador cierra el banner de objetivo.
func _on_objective_banner_closed() -> void:
	# Arrancar el timer del día.
	GameManager.resume_day()
	if not GameManager.day_running:
		return
	# Arrancar el spawner de clientes.
	var main_station: Node = GameManager.call("get_station", GameManager.Side.FRONT)
	if main_station != null:
		var spawner := main_station.get_node_or_null("CustomerSpawner") as CustomerSpawner
		if spawner != null:
			spawner.start_spawning()
