extends CanvasLayer

## Panel de fin de día. Muestra el resumen de la liquidación que
## `GameManager.end_day()` deja en `last_settlement` (ganado, renta, saldo o
## deuda). Se muestra con el juego en pausa; el botón vuelve al menú principal.

@onready var resumen: Label = $Fondo/Centro/Panel/Margin/VBox/Resumen
@onready var boton: Button = $Fondo/Centro/Panel/Margin/VBox/Boton


func _ready() -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	var datos: Dictionary = game_manager.get("last_settlement") if game_manager != null else {}
	var ganado := int(datos.get("earnings", 0))
	var renta := int(datos.get("rent", 0))
	var saldo := int(datos.get("balance", 0))
	var deuda := int(datos.get("debt", 0))
	var texto := "\n".join([
		tr("END_EARNINGS").format({"earnings": ganado}),
		tr("END_RENT").format({"rent": renta}),
		tr("END_BALANCE").format({"balance": saldo}),
	])
	if deuda > 0:
		texto += "\n\n" + tr("END_DEBT").format({"debt": deuda})
	if datos.has("goal"):
		var result_key := "LEVEL_RESULT_MISTAKES" if datos.get("loss_reason", "") == "mistakes" else ("LEVEL_RESULT_WIN" if datos.get("won", false) else "LEVEL_RESULT_LOSE")
		texto += "\n\n" + tr(result_key)
		texto += "\n" + tr("LEVEL_GOAL_RESULT").format({"earned": ganado, "goal": int(datos["goal"])})
		texto += "\n" + tr("LEVEL_BANK").format({"amount": int(datos.get("bank", 0))})
	resumen.text = texto
	boton.pressed.connect(_on_boton_pressed)


func _on_boton_pressed() -> void:
	queue_free()
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager != null:
		game_manager.call("go_to_menu")
