extends Control

@onready var scene_layer: CanvasLayer = $SceneLayer
@onready var mouse_interaction: CanvasLayer = $MouseInteraction
@onready var hud: CanvasLayer = $HUD
@onready var visual_effects: CanvasLayer = $VisualEffects
@onready var debug_minigames: CanvasLayer = $DebugMinigames

# Escenas de pantallas
const MAIN_MENU_SCENE = preload("res://src/ui/MainMenu.tscn")
const LEVEL_SELECT_SCENE = preload("res://src/ui/LevelSelect.tscn")
const GALLERY_SCENE = preload("res://src/ui/GalleryView.tscn")
# Panel de resumen de fin de día (ganado/renta/saldo).
const END_OF_DAY_SCENE = preload("res://src/ui/EndOfDay.tscn")
const MINIGAME_FALLBACK_SCENE = preload("res://src/ui/Minigame1.tscn")
const TUTORIAL_SCENE = preload("res://src/ui/TutorialSlides.tscn")
const DIALOGUE_SCENE = preload("res://src/ui/DialogueBox.tscn")
const MILO_CUSTOMER: CustomerData = preload("res://resources/customers/milo.tres")
enum TutorialDialogueStep { INACTIVE, WAIT_FOR_LEFT, WAIT_FOR_PLATE, WAIT_FOR_DELIVERY }
const MINIGAME_INTRO_SCENE = preload("res://src/ui/MinigameIntro.tscn")
const MINIGAME_SCENES = [
	preload("res://src/ui/Minigame1.tscn"),
	preload("res://src/ui/Minigame2.tscn"),
	preload("res://src/ui/Minigame3.tscn"),
	preload("res://src/ui/MinigameHelado.tscn"),
	preload("res://src/ui/MinigameLimpieza.tscn"),
	preload("res://src/ui/MinigameCables.tscn"),
]

# Escenas de las 4 estaciones
const MAIN_STATION_SCENE  = preload("res://src/entities/station/MainStation.tscn")
const LEFT_STATION_SCENE  = preload("res://src/entities/station/corte_desmenuce/CorteDesmenuce.tscn")
const RIGHT_STATION_SCENE = preload("res://src/entities/station/PreparationStation.tscn")
const BACK_STATION_SCENE  = preload("res://src/entities/station/BackStation.tscn")
var _level_ui: Node = null
var _starting_level: bool = false
var _menu_scale_aspect: Window.ContentScaleAspect
var _minigame_modal: MinigameDemo = null
var _minigame_intro: MinigameIntro = null
var _pending_minigame_scene: PackedScene = null
var _music_paused_for_minigame: bool = false
var _tutorial_modal: TutorialSlides = null
var _intro_dialogue: DialogueBox = null
var _tutorial_dialogue_step := TutorialDialogueStep.INACTIVE
var _tutorial_resume_game: bool = false

func _ready() -> void:
	_menu_scale_aspect = get_window().content_scale_aspect
	GameManager.main = self
	GameManager.minigame_requested.connect(_on_minigame_requested)
	GameManager.station_changed.connect(_on_tutorial_station_changed)
	get_tree().paused = false
	mouse_interaction.hide()
	hud.hide()
	change_screen(MAIN_MENU_SCENE)


# Limpia SceneLayer y carga la nueva pantalla
func change_screen(scene: PackedScene) -> void:
	get_window().content_scale_aspect = _menu_scale_aspect
	for child in scene_layer.get_children():
		child.queue_free()
	scene_layer.add_child(scene.instantiate())


## Muestra el catálogo cuando Play no tiene un intento pendiente.
func show_level_select() -> void:
	change_screen(LEVEL_SELECT_SCENE)


## Abre la galería desde el menú sin iniciar una jornada.
func show_gallery() -> void:
	change_screen(GALLERY_SCENE)


# Inicia el juego: instancia las 4 estaciones en SceneLayer y las registra en GameManager
func start_game() -> void:
	if _starting_level:
		return
	_starting_level = true
	_tutorial_dialogue_step = TutorialDialogueStep.INACTIVE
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
	# Centra la resolución base de la partida para que el tablero, el HUD y
	# las zonas táctiles compartan el mismo espacio, con barras si sobra pantalla.
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var level: LevelConfig = GameManager.selected_level
	# Libera las estaciones antes de que el inventario emita el reinicio del día.
	for child in scene_layer.get_children():
		child.free()

	var stations: Dictionary = {}

	var configs: Array = [
		[GameManager.Side.FRONT, level.front_station if level != null and level.front_station != null else MAIN_STATION_SCENE],
		[GameManager.Side.LEFT,  level.left_station if level != null and level.left_station != null else LEFT_STATION_SCENE],
		[GameManager.Side.RIGHT, level.right_station if level != null and level.right_station != null else RIGHT_STATION_SCENE],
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
	if level != null and level.level_id == "level_1":
		var preparation := stations.get(GameManager.Side.RIGHT) as PreparationStation
		if preparation != null:
			preparation.encebollado_preparado.connect(_on_tutorial_plate_prepared)
	# La Sección 2 (corte/desmenuce) alimenta el almacén que consume la
	# Sección 3 (preparación).
	var corte := stations.get(GameManager.Side.LEFT) as CorteDesmenuce
	if corte != null and GameManager.warehouse != null:
		corte.item_preparado.connect(GameManager.warehouse.agregar)
	# Registrar el CustomerSpawner de la estación principal en el HUD para que
	# muestre las órdenes activas en el panel inferior.
	var main_station: Node = stations.get(GameManager.Side.FRONT)
	var spawner: CustomerSpawner = null
	if main_station != null:
		spawner = main_station.get_node_or_null("CustomerSpawner") as CustomerSpawner
	if spawner != null:
		GameManager.configure_customers(spawner)
		if level != null and level.level_id == "level_1" and level.first_customer != null:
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
	debug_minigames.show()
	# Banner de objetivo: onboarding mínimo. Al cerrarse arranca el día real.
	var resuming := level != null and not GameManager.get_checkpoint(level.level_id).is_empty()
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
	if level != null and level.level_id == "level_1" and spawner != null \
	and spawner.first_customer != null and spawner.spawn_customer() != null:
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_DIALOGUE_INTRO", _begin_guided_preparation)
	elif level != null and level.level_id == "level_2":
		var milo := _show_milo_in_queue(main_station)
		_open_dialogue(DialogueBox.Speaker.MILO, "LEVEL_TWO_DIALOGUE_JUICE",
			_show_milo_intro_followup.bind(milo, "LEVEL_TWO_DIALOGUE_SALINITY"))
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


func _begin_guided_preparation() -> void:
	_tutorial_dialogue_step = TutorialDialogueStep.WAIT_FOR_LEFT
	get_tree().paused = false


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


func _on_tutorial_station_changed(side: int) -> void:
	if side == GameManager.Side.LEFT and _tutorial_dialogue_step == TutorialDialogueStep.WAIT_FOR_LEFT:
		_tutorial_dialogue_step = TutorialDialogueStep.WAIT_FOR_PLATE
		_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_DIALOGUE_PREP")


func _on_tutorial_plate_prepared() -> void:
	if _tutorial_dialogue_step != TutorialDialogueStep.WAIT_FOR_PLATE:
		return
	_tutorial_dialogue_step = TutorialDialogueStep.WAIT_FOR_DELIVERY
	_open_dialogue(DialogueBox.Speaker.MILO, "TUTORIAL_DIALOGUE_DELIVER")


## Solo la entrega aceptada por el cliente de apertura completa este diálogo.
func _on_tutorial_customer_spawned(customer: CustomerBase, opening_customer: CustomerData) -> void:
	if customer.customer_data == opening_customer:
		# Milo sigue recibiendo entregas, pero su paciencia no baja durante la guía.
		customer.set_process(false)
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
	_tutorial_dialogue_step = TutorialDialogueStep.INACTIVE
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
	return is_instance_valid(_intro_dialogue) or is_instance_valid(_tutorial_modal)


func _on_tutorial_finished() -> void:
	_tutorial_modal.queue_free()
	_tutorial_modal = null
	if _tutorial_resume_game:
		get_tree().paused = false


# Llamado al volver al menú (oculta la UI de navegación)
func return_to_menu() -> void:
	_tutorial_dialogue_step = TutorialDialogueStep.INACTIVE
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
	debug_minigames.hide()
	change_screen(MAIN_MENU_SCENE)


# Llamado desde menu_pause cuando se pausa el juego
func on_game_paused() -> void:
	GameManager.stop_day()
	GameManager.save_checkpoint()


# Llamado desde menu_pause cuando se reanuda el juego
func on_game_resumed() -> void:
	# Reanuda el timer con el tiempo que ya transcurrió (stop_day no resetea _day_elapsed)
	if _tutorial_dialogue_step == TutorialDialogueStep.INACTIVE:
		GameManager.resume_day()


# Lógica al terminar el día. Liquida la renta y muestra el resumen.
func _on_day_ended() -> void:
	var settlement := GameManager.end_day()
	AudioManager.stop_rain()
	mouse_interaction.hide()
	hud.hide()
	visual_effects.hide()
	debug_minigames.hide()
	get_tree().paused = true
	if bool(settlement.get("monkey_unpaid", false)):
		var dispatch_station := GameManager.get_station(GameManager.Side.FRONT)
		if is_instance_valid(dispatch_station) and dispatch_station.has_method("show_unpaid_monkey"):
			GameManager.show_side(GameManager.Side.FRONT)
			dispatch_station.call("show_unpaid_monkey")
			# Da un momento para ver la reacción antes de cubrir la estación con el resumen.
			await get_tree().create_timer(1.0, true).timeout
	var panel := END_OF_DAY_SCENE.instantiate()
	panel.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(panel)


## Sortea una escena del pool del nivel y pausa la jornada mientras está abierta.
func _on_minigame_requested() -> void:
	if is_instance_valid(_minigame_modal) or is_instance_valid(_minigame_intro):
		return
	var minigame_scene: PackedScene = MINIGAME_FALLBACK_SCENE
	var level: LevelConfig = GameManager.selected_level
	if level != null and not level.minigame_scenes.is_empty():
		minigame_scene = level.minigame_scenes.pick_random()
	_open_minigame(minigame_scene)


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
	add_child(_minigame_modal)
	_minigame_modal.finished.connect(_on_minigame_finished)


## Pruebas manuales: cada botón abre su escena con el flujo normal de pausa.
func _on_debug_coins_pressed() -> void:
	_open_debug_minigame(0)


func _on_debug_flies_pressed() -> void:
	_open_debug_minigame(1)


func _on_debug_fuses_pressed() -> void:
	_open_debug_minigame(2)


func _on_debug_ice_cream_pressed() -> void:
	_open_debug_minigame(3)


func _on_debug_cleaning_pressed() -> void:
	_open_debug_minigame(4)


func _on_debug_wires_pressed() -> void:
	_open_debug_minigame(5)


func _open_debug_minigame(index: int) -> void:
	if GameManager.day_running and not GameManager.minigame_active:
		_open_minigame(MINIGAME_SCENES[index])


## Ganar o perder solo cierra el modal y reanuda la jornada congelada.
func _on_minigame_finished(won: bool) -> void:
	if won:
		AudioManager.play_sound(AudioManager.SFX.MINIGAME_WIN)
	GameManager.finish_minigame(won)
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
