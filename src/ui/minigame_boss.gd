extends MinigameDemo

## Cada vagón reproduce la trayectoria de la cabeza con un retraso temporal.
@export_range(0.1, 1.5, 0.01) var wagon_delay_seconds := 0.24
@export_range(1.0, 5.0, 0.5) var zigzag_cycles := 2.5
@export var road_start := Vector2(990, 210)
@export var road_end := Vector2(990, 970)
@export var zigzag_amplitude := Vector2(65, 265)
@export var perspective_scale := Vector2(0.12, 1.6)
## Amplitud y periodo de la guía de apuntado, en grados y segundos.
@export_range(0.0, 80.0, 1.0) var aim_arc_degrees := 50.0
@export_range(0.5, 5.0, 0.1) var aim_sweep_seconds := 1.8
## Velocidad del encebollado en coordenadas del fondo por segundo.
@export_range(100.0, 3000.0, 50.0) var projectile_speed := 1000.0
const DIALOGUE_SCENE := preload("res://src/ui/DialogueBox.tscn")
const INTRO_KEY := "L5_BOSS_MINIGAME_MILO"
const PREDICTION_STEP := 1.0 / 120.0

## Estado suministrado por la fase del jefe antes de abrir cada intento.
var boss_lives := 4
## La fase del jefe lo activa solo en la primera apertura de cada pelea.
var show_intro := false
## Mientras Milo habla, el gusanito y el tiempo esperan y no se puede disparar.
var _intro_active := false
var _shot_active := false
var _shot_started := 0.0
var _shot_checked_until := 0.0
var _shot_direction := Vector2.UP

@onready var _background: TextureRect = $Overlay/Background
@onready var _playfield: Node2D = $Overlay/Playfield
@onready var _launcher: Node2D = $Overlay/Playfield/Launcher
@onready var _projectile: Node2D = $Overlay/Playfield/Launcher/Projectile
@onready var _boss_life_icons: Node2D = $Overlay/Playfield/BossLives
const AIM_GUIDE_SCRIPT := preload("res://src/ui/boss_aim_guide.gd")
@onready var _aim_guide: AIM_GUIDE_SCRIPT = $Overlay/Playfield/Launcher/AimGuide
@onready var _head_center: Marker2D = $Overlay/Playfield/Head/FaceCenter
@onready var _head_target: Area2D = $Overlay/Playfield/HeadTarget
@onready var _head_collider: CollisionShape2D = $Overlay/Playfield/HeadTarget/CollisionShape2D
@onready var _train: Array[Sprite2D] = [
	$Overlay/Playfield/Head,
	$Overlay/Playfield/Wagon1,
	$Overlay/Playfield/Wagon2,
	$Overlay/Playfield/Wagon3,
]


func _ready() -> void:
	_background.resized.connect(_fit_playfield.bind(_playfield, _background))
	_fit_playfield(_playfield, _background)
	# La coordenada del recorrido corresponde a las ruedas sobre el suelo.
	for piece in _train:
		piece.offset.y = -piece.texture.get_height() * 0.5
	for index in _boss_life_icons.get_child_count():
		(_boss_life_icons.get_child(index) as Sprite2D).visible = index < boss_lives
	_timer.timeout.connect(_on_timeout)
	_timer.start(time_limit_seconds)
	_update_time_label()
	_update_train(0.0)
	_update_aim_target()
	if show_intro:
		_show_intro()


## Al abrirse por primera vez en la pelea, Milo explica el objetivo antes de que arranque el recorrido.
func _show_intro() -> void:
	_intro_active = true
	_timer.paused = true
	var dialogue := DIALOGUE_SCENE.instantiate() as DialogueBox
	add_child(dialogue)
	dialogue.show_line(DialogueBox.Speaker.MILO, tr(INTRO_KEY))
	await dialogue.dismissed
	dialogue.hide()
	dialogue.queue_free()
	_timer.paused = false
	_intro_active = false


func _process(delta: float) -> void:
	super._process(delta)
	if not _completed:
		var elapsed := time_limit_seconds - _timer.time_left
		_update_train(elapsed)
		_aim_guide.rotation = deg_to_rad(aim_arc_degrees) * sin(elapsed * TAU / aim_sweep_seconds)
		if _shot_active:
			_update_projectile(elapsed)
		if not _completed:
			_update_aim_target()


## El centro acompaña la perspectiva de la cabeza; el collider conserva su radio fijo.
func _update_aim_target() -> void:
	_head_target.global_position = _head_center.global_position


func _input(event: InputEvent) -> void:
	if _completed or _intro_active or _shot_active:
		return
	var mouse_click := event as InputEventMouseButton
	var screen_tap := event as InputEventScreenTouch
	if (mouse_click != null and mouse_click.button_index == MOUSE_BUTTON_LEFT and mouse_click.pressed) or (screen_tap != null and screen_tap.pressed):
		_shot_active = true
		_shot_started = time_limit_seconds - _timer.time_left
		_shot_checked_until = _shot_started
		_shot_direction = Vector2.UP.rotated(_aim_guide.rotation)
		_aim_guide.hide()
		get_viewport().set_input_as_handled()


func _update_projectile(elapsed: float) -> void:
	_projectile.position = _shot_direction * projectile_speed * (elapsed - _shot_started)
	if _flight_hits(_shot_started, _shot_checked_until, elapsed, _shot_direction):
		AudioManager.play_sound(AudioManager.SFX.HIT)
		_finish(true)
		return
	_shot_checked_until = elapsed
	if not _projectile_on_screen(_launcher.position + _projectile.position):
		_projectile.position = Vector2.ZERO
		_shot_active = false
		_aim_guide.show()


func _projectile_on_screen(point: Vector2) -> bool:
	return get_viewport().get_visible_rect().grow(40.0).has_point(_playfield.get_global_transform_with_canvas() * point)


## Muestrea el movimiento relativo del disparo y la cabeza; cada tramo se comprueba
## de forma continua contra el rectángulo para que un disparo rápido no lo atraviese.
func _flight_hits(shot_time: float, from_time: float, until_time: float, direction: Vector2) -> bool:
	var rectangle := _head_collider.shape as RectangleShape2D
	if rectangle == null or _head_collider.disabled:
		return false
	var bounds := Rect2(-rectangle.size * 0.5, rectangle.size)
	var sample_time := from_time
	var previous := _relative_projectile(shot_time, sample_time, direction)
	while sample_time < until_time:
		sample_time = minf(sample_time + PREDICTION_STEP, until_time)
		var current := _relative_projectile(shot_time, sample_time, direction)
		if _segment_hits_rect(previous, current, bounds):
			return true
		if not _projectile_on_screen(_launcher.position + direction * projectile_speed * (sample_time - shot_time)):
			return false
		previous = current
	return false


func _relative_projectile(shot_time: float, time: float, direction: Vector2) -> Vector2:
	var progress := clampf(time / time_limit_seconds, 0.0, 1.0)
	var target := _road_position(progress) + _head_center.position * _road_scale(progress) + _head_collider.position
	var projectile := _launcher.position + direction * projectile_speed * (time - shot_time)
	return projectile - target


func _segment_hits_rect(start: Vector2, end: Vector2, bounds: Rect2) -> bool:
	if bounds.has_point(start) or bounds.has_point(end):
		return true
	var corners: Array[Vector2] = [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]
	for index in corners.size():
		if Geometry2D.segment_intersects_segment(start, end, corners[index], corners[(index + 1) % corners.size()]) != null:
			return true
	return false


## Resuelve el último tramo del disparo antes de declarar que el gusanito llegó al jugador.
func _on_timeout() -> void:
	if _shot_active and _flight_hits(_shot_started, _shot_checked_until, time_limit_seconds, _shot_direction):
		_finish(true)
	else:
		_finish(false)


## Avance en perspectiva por la calle, con giros alternados de izquierda a derecha.
func _update_train(elapsed: float) -> void:
	for index in _train.size():
		var piece := _train[index]
		var delayed_time := elapsed - wagon_delay_seconds * index
		piece.visible = delayed_time >= 0.0
		if not piece.visible:
			continue
		var progress := clampf(delayed_time / time_limit_seconds, 0.0, 1.0)
		piece.position = _road_position(progress)
		piece.scale = Vector2.ONE * _road_scale(progress)


func _road_position(progress: float) -> Vector2:
	var amplitude := lerpf(zigzag_amplitude.x, zigzag_amplitude.y, progress)
	var zigzag := asin(sin(progress * TAU * zigzag_cycles)) / (PI * 0.5)
	return road_start.lerp(road_end, progress) + Vector2(zigzag * amplitude, 0.0)


func _road_scale(progress: float) -> float:
	return lerpf(perspective_scale.x, perspective_scale.y, progress)
