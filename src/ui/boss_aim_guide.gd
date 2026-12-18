@tool
extends Node2D

const FULL_LENGTH := 600.0
const START_DISTANCE := 80
const VISIBLE_LENGTH := (FULL_LENGTH - START_DISTANCE) / 5.0

## Extremo de la trayectoria real, que permanece invisible después de la guía corta.
func full_line_endpoint() -> Vector2:
	return Vector2(0, -FULL_LENGTH)


## Guía visual que gira alrededor del centro del plato, sin disparar proyectiles.
func _draw() -> void:
	for distance in range(START_DISTANCE, START_DISTANCE + int(VISIBLE_LENGTH) + 1, 17):
		var point := Vector2(0, -distance)
		draw_circle(point, 6.0, Color(0.12, 0.08, 0.05, 0.85))
		draw_circle(point, 4.0, Color.WHITE)
