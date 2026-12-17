extends "res://src/ui/minigame_demo.gd"

## Minijuego 2: elimina ocho moscas antes del límite de tiempo. Conserva
## `finished(won)` para que Main gestione la pausa y la recompensa.

const FLY_COUNT := 8
const ORBIT_RADIUS := 155.0
const ORBIT_SPEED := 0.42
const RED_ZIGZAG_ANGLE := 1.2
const RED_SEGMENT_MIN := 0.44
const RED_SEGMENT_MAX := 0.8
const FLY_VARIANTS := [MinigameFly.ColorVariant.BLACK, MinigameFly.ColorVariant.GREEN, MinigameFly.ColorVariant.RED]

@onready var _fly_area: Panel = $Overlay/Center/Panel/Margin/Content/FlyArea

var _flies: Array[MinigameFly] = []
var _velocities: Dictionary = {}
var _turn_time: Dictionary = {}
var _turn_direction: Dictionary = {}
var _swatted_count: int = 0
var _variant_count := 3
var _orbit_centers: Dictionary[MinigameFly, Vector2] = {}
var _orbit_angles: Dictionary[MinigameFly, float] = {}


func _ready() -> void:
	_timer.timeout.connect(_finish.bind(false))
	if level_config != null:
		_variant_count = level_config.minigame_fly_variants
	# El Container calcula el tamaño real antes de posicionar las órbitas.
	await get_tree().process_frame
	_spawn_flies()
	_timer.start(time_limit_seconds)
	_update_time_label()


## Reparte las variantes permitidas, con al menos una de cada color.
func _spawn_flies() -> void:
	var variants: Array[int] = []
	for index in FLY_COUNT:
		variants.append(FLY_VARIANTS[index % _variant_count])
	variants.shuffle()
	for index in FLY_COUNT:
		var fly := MinigameFly.new()
		fly.radius = randf_range(40.0, 48.0)
		fly.color_variant = variants[index] as MinigameFly.ColorVariant
		_fly_area.add_child(fly)
		var column := index % 4
		var row := index / 4
		var cell_size := _fly_area.size / Vector2(4.0, 2.0)
		var cell_center := Vector2((column + 0.5) * cell_size.x, (row + 0.5) * cell_size.y)
		var jitter := Vector2(randf_range(-25.0, 25.0), randf_range(-20.0, 20.0))
		fly.position = Vector2(
			clampf(cell_center.x + jitter.x - fly.size.x * 0.5, 0.0, _fly_area.size.x - fly.size.x),
			clampf(cell_center.y + jitter.y - fly.size.y * 0.5, 0.0, _fly_area.size.y - fly.size.y)
		)
		fly.clicked.connect(_on_fly_clicked)
		_flies.append(fly)
		_velocities[fly] = _random_velocity()
		_turn_time[fly] = randf_range(RED_SEGMENT_MIN, RED_SEGMENT_MAX)
		_turn_direction[fly] = 1.0 if randi() % 2 == 0 else -1.0
		if _variant_count == 2 or fly.color_variant == MinigameFly.ColorVariant.GREEN:
			_orbit_centers[fly] = fly.position
			_orbit_angles[fly] = randf_range(0.0, TAU)
			_move_in_orbit(fly, 0.0)


func _random_velocity() -> Vector2:
	return Vector2.from_angle(randf_range(-PI, PI)) * randf_range(75.0, 130.0)


func _process(delta: float) -> void:
	super._process(delta)
	for fly in _flies:
		if _orbit_centers.has(fly):
			_move_in_orbit(fly, delta)
			continue
		var velocity: Vector2 = _velocities[fly]
		var remaining: float = float(_turn_time[fly]) - delta
		if fly.color_variant == MinigameFly.ColorVariant.RED:
			if remaining <= 0.0:
				# Alterna giros bruscos sin teletransportar la mosca.
				velocity = velocity.rotated(RED_ZIGZAG_ANGLE * float(_turn_direction[fly]))
				_turn_direction[fly] = -float(_turn_direction[fly])
				remaining = randf_range(RED_SEGMENT_MIN, RED_SEGMENT_MAX)
		var next_position := fly.position + velocity * delta
		var max_position := Vector2(
			maxf(_fly_area.size.x - fly.size.x, 0.0),
			maxf(_fly_area.size.y - fly.size.y, 0.0)
		)
		if next_position.x < 0.0 or next_position.x > max_position.x:
			velocity.x *= -1.0
			next_position.x = clampf(next_position.x, 0.0, max_position.x)
		if next_position.y < 0.0 or next_position.y > max_position.y:
			velocity.y *= -1.0
			next_position.y = clampf(next_position.y, 0.0, max_position.y)
		fly.position = next_position
		_velocities[fly] = velocity
		_turn_time[fly] = remaining


## Órbita amplia y lenta, reducida solo cuando lo exige el área visible.
func _move_in_orbit(fly: MinigameFly, delta: float) -> void:
	var available := (_fly_area.size - fly.size).max(Vector2.ZERO)
	var radius := minf(ORBIT_RADIUS, minf(available.x, available.y) * 0.5)
	var inset := Vector2.ONE * radius
	var center := _orbit_centers[fly].clamp(inset, available - inset)
	_orbit_angles[fly] += ORBIT_SPEED * float(_turn_direction[fly]) * delta
	fly.position = center + Vector2.from_angle(_orbit_angles[fly]) * radius


func _on_fly_clicked(fly: MinigameFly) -> void:
	AudioManager.play_sound(AudioManager.SFX.HIT)
	_flies.erase(fly)
	_velocities.erase(fly)
	_turn_time.erase(fly)
	_turn_direction.erase(fly)
	_orbit_centers.erase(fly)
	_orbit_angles.erase(fly)
	fly.queue_free()
	_swatted_count += 1
	if _swatted_count == FLY_COUNT:
		_finish(true)
