extends CanvasLayer

## Panel de fin de día. Muestra el resumen de la liquidación que
## `GameManager.end_day()` deja en `last_settlement` (ganado, renta, saldo o
## deuda). Se muestra con el juego en pausa; el botón vuelve al menú principal.

@onready var resumen: Label = $Fondo/Centro/Panel/Margin/VBox/Resumen
@onready var boton: Button = $Fondo/Centro/Panel/Margin/VBox/Boton
@onready var next_level_button: Button = $Fondo/Centro/Panel/Margin/VBox/NextLevelButton


func _ready() -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	var datos: Dictionary = game_manager.get("last_settlement") if game_manager != null else {}
	var ganado := int(datos.get("earnings", 0))
	var neto := int(datos.get("net_earnings", ganado - int(datos.get("rent", 0))))
	var renta := int(datos.get("rent", 0))
	var saldo := int(datos.get("balance", 0))
	var deuda := int(datos.get("debt", 0))
	var atendidos := int(datos.get("customers_served", 0))
	var perdidos := int(datos.get("customers_lost", 0))
	var errores := int(datos.get("mistakes", 0))
	var stars := int(datos.get("stars", 0))

	var texto := "\n".join([
		tr("END_EARNINGS").format({"earnings": ganado}),
		tr("END_RENT").format({"rent": renta}),
		tr("END_NET").format({"net": neto}),
		tr("END_BALANCE").format({"balance": saldo}),
	])
	if deuda > 0:
		texto += "\n\n" + tr("END_DEBT").format({"debt": deuda})

	texto += "\n\n" + tr("END_STATS").format({
		"served":   atendidos,
		"lost":     perdidos,
		"mistakes": errores,
	})

	if datos.has("goal"):
		var goal_progress := int(datos.get("goal_progress", ganado))
		var result_key := "LEVEL_RESULT_WIN" if datos.get("won", false) else "LEVEL_RESULT_LOSE"
		if datos.get("sanity_defeat", false):
			result_key = "LEVEL_RESULT_SANITY_LOSE"
		texto += "\n\n" + tr(result_key)
		texto += "\n" + tr("LEVEL_GOAL_RESULT").format({"earned": goal_progress, "goal": int(datos["goal"])})
		texto += "\n" + tr("END_STARS").format({"stars": "★".repeat(stars) + "☆".repeat(3 - stars)})
		texto += "\n" + tr("LEVEL_BANK").format({"amount": int(datos.get("bank", 0))})
	resumen.text = texto
	boton.pressed.connect(_on_boton_pressed)
	# Solo se ofrece avanzar cuando la victoria desbloqueó otro nivel.
	if game_manager != null and bool(datos.get("won", false)):
		var next_level: LevelConfig = game_manager.call("get_next_level") as LevelConfig
		next_level_button.visible = next_level != null and bool(game_manager.call("is_level_unlocked", next_level))
	next_level_button.pressed.connect(_on_next_level_pressed)


func _on_boton_pressed() -> void:
	queue_free()
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager != null:
		game_manager.call("go_to_menu")


func _on_next_level_pressed() -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	queue_free()
	get_tree().paused = false
	if game_manager != null:
		game_manager.call("go_to_next_level")
