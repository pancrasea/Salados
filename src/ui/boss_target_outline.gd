@tool
extends CollisionShape2D

## Dibuja la hitbox fija de la cabeza para facilitar la depuración y el ajuste.
func _ready() -> void:
	if shape != null:
		shape.changed.connect(queue_redraw)


func _draw() -> void:
	var rectangle := shape as RectangleShape2D
	if rectangle == null:
		return
	var bounds := Rect2(-rectangle.size * 0.5, rectangle.size)
	draw_rect(bounds, Color(1.0, 0.08, 0.08, 0.18))
	draw_rect(bounds, Color(1.0, 0.08, 0.08, 1.0), false, 3.0)
