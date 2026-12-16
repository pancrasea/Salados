extends Node2D
## Capa visual sin captura del ratón. Recorta el sombreado alrededor de los
## objetivos y pulsa sus bordes; Main proporciona coordenadas del viewport.
var targets: Array[Rect2] = []
var direction: int = 0
var _phase: float = 0.0

func _process(delta: float) -> void:
	_phase += delta * 4.0
	queue_redraw()

func _draw() -> void:
	if targets.is_empty():
		return
	var screen := get_viewport_rect()
	var remaining: Array[Rect2] = [screen]
	# Sustrae cada ventana de luz de los rectángulos oscuros (admite solapes).
	for target in targets:
		var next: Array[Rect2] = []
		for region in remaining:
			var overlap := region.intersection(target)
			if not overlap.has_area():
				next.append(region)
				continue
			next.append(Rect2(region.position, Vector2(region.size.x, overlap.position.y - region.position.y)))
			next.append(Rect2(Vector2(region.position.x, overlap.end.y), Vector2(region.size.x, region.end.y - overlap.end.y)))
			next.append(Rect2(Vector2(region.position.x, overlap.position.y), Vector2(overlap.position.x - region.position.x, overlap.size.y)))
			next.append(Rect2(Vector2(overlap.end.x, overlap.position.y), Vector2(region.end.x - overlap.end.x, overlap.size.y)))
		remaining = next
	for region in remaining:
		if region.has_area():
			draw_rect(region, Color(0.025, 0.035, 0.06, 0.78))
	var glow := Color(1.0, 0.85, 0.35, 0.75 + 0.23 * sin(_phase))
	for target in targets:
		draw_rect(target, Color(glow, 0.16), false, 12.0)
		draw_rect(target, glow, false, 3.0)
	if direction != 0:
		# Una flecha adicional apunta directamente al botón de navegación.
		var center := targets[0].get_center() - Vector2(direction * (105.0 + 12.0 * sin(_phase)), 0)
		var points := PackedVector2Array()
		for point in [Vector2(-42,-15), Vector2(5,-15), Vector2(5,-34), Vector2(48,0), Vector2(5,34), Vector2(5,15), Vector2(-42,15)]:
			points.append(center + Vector2(point.x * direction, point.y))
		draw_colored_polygon(points, glow)
		points.append(points[0])
		draw_polyline(points, Color(0.15, 0.09, 0.03), 4.0, true)
