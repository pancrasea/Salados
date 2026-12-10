extends "res://src/ui/minigame_demo.gd"

## Minijuego 2: elimina ocho moscas antes del límite de tiempo. Conserva
## `finished(won)` para que Main gestione la pausa y la recompensa.

const FLY_COUNT := 8
const GREEN_SPEED_FACTOR := 0.6
const RED_ZIGZAG_ANGLE := 1.2
const GREEN_CURVE_SPEED := 0.675
const RED_SEGMENT_MIN := 0.44
const RED_SEGMENT_MAX := 0.8
const GREEN_CURVE_MIN := 2.4
const GREEN_CURVE_MAX := 4.0

@onready var _fly_area: Panel = $Overlay/Center/Panel/Margin/Content/FlyArea

var _flies: Array[MinigameFly] = []
var _velocities: Dictionary = {}
var _turn_time: Dictionary = {}
var _turn_direction: Dictionary = {}
var _swatted_count: int = 0


func _ready() -> void:
	_timer.timeout.connect(_finish.bind(false))
	_timer.start(time_limit_seconds)
	_update_time_label()
	_spawn_flies()


## Distribuye cuatro moscas de cada color en dos filas con posiciones variadas.
func _spawn_flies() -> void:
	var red_slots: Array[bool] = [true, true, true, true, false, false, false, false]
	red_slots.shuffle()
	for index in FLY_COUNT:
		var fly := MinigameFly.new()
		fly.radius = randf_range(40.0, 48.0)
		fly.color_variant = MinigameFly.ColorVariant.RED if red_slots[index] else MinigameFly.ColorVariant.GREEN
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
		var speed_factor := GREEN_SPEED_FACTOR if fly.color_variant == MinigameFly.ColorVariant.GREEN else 1.0
		_velocities[fly] = _random_velocity() * speed_factor
		_turn_time[fly] = randf_range(RED_SEGMENT_MIN, RED_SEGMENT_MAX) if fly.color_variant == MinigameFly.ColorVariant.RED else randf_range(GREEN_CURVE_MIN, GREEN_CURVE_MAX)
		_turn_direction[fly] = 1.0 if randi() % 2 == 0 else -1.0


func _random_velocity() -> Vector2:
	return Vector2.from_angle(randf_range(-PI, PI)) * randf_range(75.0, 130.0)


func _process(delta: float) -> void:
	super._process(delta)
	for fly in _flies:
		var velocity: Vector2 = _velocities[fly]
		var remaining: float = float(_turn_time[fly]) - delta
		if fly.color_variant == MinigameFly.ColorVariant.RED:
			if remaining <= 0.0:
				# Alterna giros bruscos sin teletransportar la mosca.
				velocity = velocity.rotated(RED_ZIGZAG_ANGLE * float(_turn_direction[fly]))
				_turn_direction[fly] = -float(_turn_direction[fly])
				remaining = randf_range(RED_SEGMENT_MIN, RED_SEGMENT_MAX)
		else:
			# La velocidad verde permanece al 60%; solo cambia suavemente el rumbo.
			velocity = velocity.rotated(GREEN_CURVE_SPEED * float(_turn_direction[fly]) * delta)
			if remaining <= 0.0:
				_turn_direction[fly] = -float(_turn_direction[fly])
				remaining = randf_range(GREEN_CURVE_MIN, GREEN_CURVE_MAX)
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


func _on_fly_clicked(fly: MinigameFly) -> void:
	AudioManager.play_sound(AudioManager.SFX.HIT)
	_flies.erase(fly)
	_velocities.erase(fly)
	_turn_time.erase(fly)
	_turn_direction.erase(fly)
	fly.queue_free()
	_swatted_count += 1
	if _swatted_count == FLY_COUNT:
		_finish(true)
