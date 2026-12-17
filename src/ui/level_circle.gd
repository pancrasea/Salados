extends Button

## Los niveles bloqueados se oscurecen y conservan los estilos de la escena.
func set_unlocked(unlocked: bool) -> void:
	self_modulate = Color.WHITE if unlocked else Color(0.55, 0.55, 0.55)

## La zona clickeable usa el ancho y el alto definidos en la escena.
func _has_point(point: Vector2) -> bool:
	if size.x <= 0.0 or size.y <= 0.0:
		return false
	var radius := size * 0.5
	return ((point - radius) / radius).length_squared() <= 1.0
