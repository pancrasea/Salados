extends Button

## Amplía la zona táctil sin cambiar las dimensiones del marcador.
@export_range(0.0, 60.0, 1.0) var hit_padding: float = 28.0

## Los niveles bloqueados se oscurecen y conservan los estilos de la escena.
func set_unlocked(unlocked: bool) -> void:
	self_modulate = Color.WHITE if unlocked else Color(0.55, 0.55, 0.55)

## Conserva el centro y las proporciones configuradas en la escena.
func _has_point(point: Vector2) -> bool:
	if size.x <= 0.0 or size.y <= 0.0:
		return false
	var radius := size * 0.5
	return ((point - radius) / (radius + Vector2.ONE * hit_padding)).length_squared() <= 1.0
