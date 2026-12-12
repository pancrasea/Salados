extends Control

const BUTTON_STYLE = preload("res://src/ui/menu_button_style.gd")

## Construye las tarjetas desde LevelCatalog; no conoce niveles concretos.
func _ready() -> void:
	# Mantiene todos los niveles accesibles aunque los botones ocupen más altura.
	var scroll := ScrollContainer.new()
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_top = 24.0
	scroll.offset_bottom = -24.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(1500, 0)
	column.add_theme_constant_override("separation", 22)
	center.add_child(column)

	var title := Label.new()
	title.text = tr("LEVEL_SELECT_TITLE")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 84)
	column.add_child(title)

	var bank := Label.new()
	bank.text = tr("LEVEL_BANK").format({"amount": GameManager.bank_money})
	bank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bank.add_theme_font_size_override("font_size", 52)
	column.add_child(bank)

	for level in GameManager.get_levels():
		if level == null:
			continue
		var button := Button.new()
		var unlocked := GameManager.is_level_unlocked(level)
		var status := tr("LEVEL_AVAILABLE") if unlocked else tr("LEVEL_LOCKED")
		# Partidas anteriores al sistema de estrellas conservan una victoria visible.
		var completed := bool(GameManager.completed_levels.get(level.level_id, false))
		var stars_int := clampi(int(GameManager.best_stars.get(level.level_id, 1 if completed else 0)), 0, 3)
		var stars_str := ""
		if completed:
			stars_str = "\n" + "★".repeat(stars_int) + "☆".repeat(3 - stars_int)

		button.text = tr("LEVEL_CARD").format({
			"name": tr(level.title_key), "goal": level.money_goal,
			"seconds": int(level.balance.day_duration) if level.balance != null else 120,
			"status": status,
		}) + stars_str
		# El botón largo conserva los datos y estrellas de cada nivel.
		BUTTON_STYLE.apply(button, true)
		button.add_theme_font_size_override("font_size", 44)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.disabled = not unlocked
		button.pressed.connect(_choose_level.bind(level))
		column.add_child(button)

	var back := Button.new()
	back.text = tr("LEVEL_BACK")
	BUTTON_STYLE.apply(back)
	back.add_theme_font_size_override("font_size", 52)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(GameManager.go_to_menu)
	column.add_child(back)


## Selecciona primero los datos; Main realiza la transición negra.
func _choose_level(level: LevelConfig) -> void:
	if not GameManager.is_level_unlocked(level):
		return
	GameManager.select_level(level, true)
	GameManager.go_to_game()
