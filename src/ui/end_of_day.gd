extends CanvasLayer

## Resume meta, HP, banco y estrellas de `last_settlement` con el juego pausado.
const BUTTON_STYLE = preload("res://src/ui/menu_button_style.gd")
const WIN_BACKGROUND = preload("res://assets/ganar_screen.png")
const LOSE_BACKGROUND = preload("res://assets/loser_screen.png")
const RESULT_DELAY: float = 2.0

@onready var result_background: TextureRect = $Fondo/ResultBackground
@onready var result_center: CenterContainer = $Fondo/Centro

@onready var earned_label: Label = $Fondo/Centro/Panel/VBox/Resumen/GanadoHoy
@onready var hp_excess_label: Label = $Fondo/Centro/Panel/VBox/Resumen/HpExcedente
@onready var goal_state_label: Label = $Fondo/Centro/Panel/VBox/Resumen/MetaEstado
@onready var goal_progress_label: Label = $Fondo/Centro/Panel/VBox/Resumen/MetaProgreso
@onready var bank_label: Label = $Fondo/Centro/Panel/VBox/Resumen/Banco
@onready var star_labels: Array[Label] = [
	$Fondo/Centro/Panel/VBox/Stars/Star1,
	$Fondo/Centro/Panel/VBox/Stars/Star2,
	$Fondo/Centro/Panel/VBox/Stars/Star3,
]
@onready var boton: Button = $Fondo/Centro/Panel/VBox/Actions/Boton
@onready var next_level_button: Button = $Fondo/Centro/Panel/VBox/Actions/NextLevelButton
@onready var restart_button: Button = $Fondo/Centro/Panel/VBox/Actions/RestartButton


func _ready() -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	var datos: Dictionary = game_manager.get("last_settlement") if game_manager != null else {}
	var level: LevelConfig = game_manager.get("selected_level") as LevelConfig if game_manager != null else null
	var earned := int(datos.get("earnings", 0))
	var goal := int(datos.get("goal", 0))
	var progress := int(datos.get("goal_progress", earned))
	var hp_limit := level.max_mistakes if level != null else 10
	var hp := maxi(hp_limit - int(datos.get("sanity_damage", 0)), 0)
	var excess := maxi(progress - goal, 0)
	var stars := clampi(int(datos.get("stars", 0)), 0, 3)
	var reached := progress >= goal

	earned_label.text = tr("END_EARNINGS").format({"earnings": earned})
	hp_excess_label.text = tr("END_HP_EXCESS").format({"hp": hp, "excess": excess})
	goal_state_label.text = tr("END_GOAL_REACHED" if reached else "END_GOAL_MISSED")
	goal_state_label.add_theme_color_override("font_color", Color("#23784a") if reached else Color("#a91f2c"))
	goal_progress_label.text = tr("END_GOAL_PROGRESS").format({"earned": progress, "goal": goal})
	bank_label.text = tr("LEVEL_BANK").format({"amount": int(datos.get("bank", 0))})
	for index in star_labels.size():
		var earned_star := index < stars
		star_labels[index].text = "★" if earned_star else "☆"
		star_labels[index].add_theme_color_override("font_color", Color("#f0b638") if earned_star else Color("#999999"))
		star_labels[index].add_theme_color_override("font_outline_color", Color("#6a3d13") if earned_star else Color("#666666"))
		star_labels[index].add_theme_constant_override("outline_size", 4)
	BUTTON_STYLE.apply(boton)
	BUTTON_STYLE.apply(next_level_button)
	BUTTON_STYLE.apply(restart_button)
	boton.pressed.connect(_on_boton_pressed)
	# Solo se ofrece avanzar cuando la victoria desbloqueó otro nivel.
	if game_manager != null and bool(datos.get("won", false)):
		var next_level: LevelConfig = game_manager.call("get_next_level") as LevelConfig
		next_level_button.visible = next_level != null and bool(game_manager.call("is_level_unlocked", next_level))
		$Fondo/Centro/Panel/VBox/LevelUnlocked.visible = level != null and level.level_id == "level_1" and next_level_button.visible
	else:
		restart_button.visible = level != null and datos.has("won")
	next_level_button.pressed.connect(_on_next_level_pressed)
	restart_button.pressed.connect(_on_restart_pressed)
	_show_result(bool(datos.get("won", false)))


## El fondo aparece primero; el resumen sube desde debajo de la pantalla a los 2 s.
func _show_result(won: bool) -> void:
	result_background.texture = WIN_BACKGROUND if won else LOSE_BACKGROUND
	var reveal_material := result_background.material as ShaderMaterial
	var animation := create_tween()
	animation.tween_property(reveal_material, "shader_parameter/reveal", 1.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	animation.tween_interval(RESULT_DELAY - 0.9)
	animation.tween_callback(_show_result_panel)


func _show_result_panel() -> void:
	result_center.position.y = get_viewport().get_visible_rect().size.y
	result_center.show()
	var animation := create_tween()
	animation.tween_property(result_center, "position:y", 0.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _on_boton_pressed() -> void:
	queue_free()
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager != null:
		game_manager.call("go_to_menu")


func _on_next_level_pressed() -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	queue_free()
	if game_manager != null:
		game_manager.call("go_to_next_level")


func _on_restart_pressed() -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	queue_free()
	if game_manager != null:
		game_manager.call("restart_level")
