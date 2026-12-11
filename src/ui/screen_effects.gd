extends CanvasLayer

## Superpone lluvia al efecto `rain` y una viñeta que crece con el daño.
## Solo representa el estado; GameManager conserva las reglas de juego.

@onready var _effect_rect: ColorRect = $EffectRect
@onready var _shader_material: ShaderMaterial = _effect_rect.material as ShaderMaterial

var _game_manager: Node = null
var _rain_active: bool = false
var _tunnel_strength: float = 0.0


func _ready() -> void:
	_game_manager = get_node_or_null("/root/GameManager")
	if _game_manager == null:
		return
	var effect_signal: Signal = _game_manager.get("salinity_effect_changed")
	effect_signal.connect(_on_salinity_effect_changed)
	var sanity_signal: Signal = _game_manager.get("sanity_changed")
	sanity_signal.connect(_on_sanity_changed)
	_on_salinity_effect_changed(_game_manager.get("active_salinity_effect") as LevelEffect)
	_on_sanity_changed(int(_game_manager.get("sanity_damage")))


func _on_salinity_effect_changed(effect: LevelEffect) -> void:
	_rain_active = effect != null and effect.effect_id == "rain"
	_update_shader()


func _on_sanity_changed(damage: int) -> void:
	var level: LevelConfig = _game_manager.get("selected_level") if _game_manager != null else null
	var limit := level.max_mistakes if level != null else 10
	# Primer error visible; intensidad máxima con el último HP antes de perder.
	var progress := clampf(float(damage) / maxf(float(limit - 1), 1.0), 0.0, 1.0)
	_tunnel_strength = 0.0 if damage <= 0 or limit <= 0 else 0.2 + 0.8 * progress
	_update_shader()


func _update_shader() -> void:
	if _shader_material == null:
		return
	_shader_material.set_shader_parameter("rain_strength", 1.0 if _rain_active else 0.0)
	_shader_material.set_shader_parameter("tunnel_strength", _tunnel_strength)
