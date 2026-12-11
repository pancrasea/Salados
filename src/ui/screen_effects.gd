extends CanvasLayer

## Superpone lluvia, calor, apagón y la viñeta que crece con el daño.
## Solo representa el estado; GameManager conserva las reglas de juego.

@onready var _effect_rect: ColorRect = $EffectRect
@onready var _shader_material: ShaderMaterial = _effect_rect.material as ShaderMaterial

var _game_manager: Node = null
var _rain_active: bool = false
var _tunnel_strength: float = 0.0
var _current_effect_id: String = ""
var _blackout_tween: Tween = null
var _heat_tween: Tween = null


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
	var previous_id := _current_effect_id
	_current_effect_id = effect.effect_id if effect != null else ""
	_rain_active = _current_effect_id == "rain"
	if (_current_effect_id == "sunny") != (previous_id == "sunny"):
		_fade_heat(_current_effect_id == "sunny")
	if _current_effect_id == "blackout":
		_start_blackout_flicker()
	elif previous_id == "blackout":
		_restore_brightness()
	_update_shader()


## Limpia el material compartido al iniciar otro intento, incluso del mismo nivel.
func reset_for_level() -> void:
	if is_instance_valid(_blackout_tween):
		_blackout_tween.kill()
	if is_instance_valid(_heat_tween):
		_heat_tween.kill()
	_current_effect_id = ""
	_rain_active = false
	_tunnel_strength = 0.0
	if _shader_material != null:
		_shader_material.set_shader_parameter("blackout_strength", 0.0)
		_shader_material.set_shader_parameter("heat_strength", 0.0)
	_update_shader()


## Atenúa el calor al entrar o salir; retoma desde la intensidad actual.
func _fade_heat(enabled: bool) -> void:
	if _shader_material == null:
		return
	if is_instance_valid(_heat_tween):
		_heat_tween.kill()
	_heat_tween = create_tween()
	_heat_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_heat_tween.tween_property(_shader_material, "shader_parameter/heat_strength", 1.0 if enabled else 0.0, 0.8)


## Simula el fallo eléctrico con dos destellos antes de fijar el brillo al 50 %.
func _start_blackout_flicker() -> void:
	if _shader_material == null:
		return
	if is_instance_valid(_blackout_tween):
		_blackout_tween.kill()
	_shader_material.set_shader_parameter("blackout_strength", 0.0)
	_blackout_tween = create_tween()
	_blackout_tween.tween_property(_shader_material, "shader_parameter/blackout_strength", 1.0, 0.08)
	_blackout_tween.tween_property(_shader_material, "shader_parameter/blackout_strength", 0.12, 0.07)
	_blackout_tween.tween_property(_shader_material, "shader_parameter/blackout_strength", 1.0, 0.10)
	_blackout_tween.tween_property(_shader_material, "shader_parameter/blackout_strength", 0.20, 0.08)
	_blackout_tween.tween_property(_shader_material, "shader_parameter/blackout_strength", 1.0, 0.12)


## Al quitar saladez, la luz parpadea antes de recuperar el brillo completo.
func _restore_brightness() -> void:
	if _shader_material == null:
		return
	if is_instance_valid(_blackout_tween):
		_blackout_tween.kill()
	_blackout_tween = create_tween()
	_blackout_tween.tween_property(_shader_material, "shader_parameter/blackout_strength", 0.12, 0.08)
	_blackout_tween.tween_property(_shader_material, "shader_parameter/blackout_strength", 0.85, 0.07)
	_blackout_tween.tween_property(_shader_material, "shader_parameter/blackout_strength", 0.18, 0.09)
	_blackout_tween.tween_property(_shader_material, "shader_parameter/blackout_strength", 0.65, 0.08)
	_blackout_tween.tween_property(_shader_material, "shader_parameter/blackout_strength", 0.0, 0.12)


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
