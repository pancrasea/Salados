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
const MINIGAME_INTRO_SCENE = preload("res://src/ui/MinigameIntro.tscn")
const MINIGAME_SCENES = [
	preload("res://src/ui/Minigame1.tscn"),
	preload("res://src/ui/Minigame2.tscn"),
	preload("res://src/ui/Minigame3.tscn"),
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
var _tutorial_resume_game: bool = false
var _tutorial_start_resumed_day: bool = false

func _ready() -> void:
	_menu_scale_aspect = get_window().content_scale_aspect
	GameManager.main = self
	GameManager.minigame_requested.connect(_on_minigame_requested)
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
	var transition := CanvasLayer.new()
	transition.layer = 100
	add_child(transition)
	var curtain := ColorRect.new()
	curtain.color = Color(0, 0, 0, 0)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	transition.add_child(curtain)
	var fade_in := create_tween()
	fade_in.tween_property(curtain, "color:a", 1.0, 0.25)
	await fade_in.finished
	# Centra la resolución base de la partida para que el tablero, el HUD y
	# las zonas táctiles compartan el mismo espacio, con barras si sobra pantalla.
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var level: LevelConfig = GameManager.selected_level
	# Limpiar pantalla anterior
	for child in scene_layer.get_children():
		child.queue_free()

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
	# La Sección 2 (corte/desmenuce) alimenta el almacén que consume la
	# Sección 3 (preparación).
	var corte := stations.get(GameManager.Side.LEFT) as CorteDesmenuce
	if corte != null and GameManager.warehouse != null:
		corte.item_preparado.connect(GameManager.warehouse.agregar)
	# Registrar el CustomerSpawner de la estación principal en el HUD para que
	# muestre las órdenes activas en el panel inferior.
	var main_station: Node = stations.get(GameManager.Side.FRONT)
	if main_station != null:
		var spawner := main_station.get_node_or_null("CustomerSpawner") as CustomerSpawner
		if spawner != null:
			GameManager.configure_customers(spawner)
			hud.call("register_spawner", spawner)
	if is_instance_valid(_level_ui):
		_level_ui.queue_free()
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
	# El tutorial abre antes de arrancar el reloj y los clientes del nivel 1.
	if level != null and level.level_id == "level_1":
		_tutorial_start_resumed_day = true
		open_tutorial()
	else:
		_on_objective_banner_closed()


## Abre las tres páginas con el juego congelado. Desde pausa conserva ese menú
## al cerrar; el inicio automático del nivel 1 devuelve el control al juego.
func open_tutorial(from_pause: bool = false) -> void:
	if is_instance_valid(_tutorial_modal):
		return
	_tutorial_resume_game = not from_pause
	_tutorial_modal = TUTORIAL_SCENE.instantiate() as TutorialSlides
	add_child(_tutorial_modal)
	_tutorial_modal.finished.connect(_on_tutorial_finished)
	get_tree().paused = true


func is_tutorial_active() -> bool:
	return is_instance_valid(_tutorial_modal)


func _on_tutorial_finished() -> void:
	_tutorial_modal.queue_free()
	_tutorial_modal = null
	if _tutorial_resume_game:
		get_tree().paused = false
		if _tutorial_start_resumed_day:
			_on_objective_banner_closed()
	_tutorial_start_resumed_day = false


# Llamado al volver al menú (oculta la UI de navegación)
func return_to_menu() -> void:
	GameManager.stop_day()
	if is_instance_valid(_minigame_intro):
		_minigame_intro.queue_free()
		_minigame_intro = null
		AudioManager.end_minigame_music(_music_paused_for_minigame)
	_pending_minigame_scene = null
	if is_instance_valid(_tutorial_modal):
		_tutorial_modal.queue_free()
		_tutorial_modal = null
	_tutorial_start_resumed_day = false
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
