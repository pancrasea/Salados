extends "res://src/ui/minigame_demo.gd"

## Minijuego 2: elimina tres moscas antes del límite de tiempo. Conserva
## `finished(won)` para que Main gestione la pausa y la recompensa.

const FLY_COUNT := 3

@onready var _fly_area: Panel = $Overlay/Center/Panel/Margin/Content/FlyArea

var _flies: Array[MinigameFly] = []
var _velocities: Dictionary = {}
var _turn_time: Dictionary = {}
var _swatted_count: int = 0


func _ready() -> void:
	_timer.timeout.connect(_finish.bind(false))
	_timer.start(time_limit_seconds)
	_update_time_label()
	_spawn_flies()


## Crea tres objetivos separados, con tamaño y rumbo inicial aleatorios.
func _spawn_flies() -> void:
	for index in FLY_COUNT:
		var fly := MinigameFly.new()
		fly.radius = randf_range(11.0, 16.0)
		_fly_area.add_child(fly)
		fly.position = Vector2(55 + (index % 3) * 205 + randf_range(-20.0, 20.0), 35 + floori(index / 3.0) * 130 + randf_range(-15.0, 15.0))
		fly.clicked.connect(_on_fly_clicked)
		_flies.append(fly)
		_velocities[fly] = _random_velocity()
		_turn_time[fly] = randf_range(0.35, 1.0)


func _random_velocity() -> Vector2:
	return Vector2.from_angle(randf_range(-PI, PI)) * randf_range(75.0, 130.0)


func _process(delta: float) -> void:
	super._process(delta)
	for fly in _flies:
		var velocity: Vector2 = _velocities[fly]
		var remaining: float = float(_turn_time[fly]) - delta
		if remaining <= 0.0:
			# Cambia el rumbo periódicamente sin saltar de posición.
			velocity = velocity.rotated(randf_range(-1.7, 1.7)).normalized() * randf_range(75.0, 130.0)
			remaining = randf_range(0.35, 1.0)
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
	fly.queue_free()
	_swatted_count += 1
	if _swatted_count == FLY_COUNT:
		_finish(true)
