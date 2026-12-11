class_name MenuButtonStyle
extends RefCounted

## Aplica las regiones del spritesheet a botones con texto traducible.
## `wide` usa la columna larga para los niveles; la corta sirve al menú.
const ATLAS: Texture2D = preload("res://assets/sprites/ui/buttons/btn_ui.png")
const SMALL_X := 45.0
const WIDE_X := 363.0
const SMALL_WIDTH := 288.0
const WIDE_WIDTH := 905.0
const HEIGHT := 84.0


static func apply(button: Button, wide: bool = false) -> void:
	var x := WIDE_X if wide else SMALL_X
	var width := WIDE_WIDTH if wide else SMALL_WIDTH
	for state: Array in [
		["normal", 234.0],
		["hover", 341.0],
		["pressed", 450.0],
		["hover_pressed", 450.0],
		["disabled", 677.0],
	]:
		var state_name := StringName(state[0])
		var y := float(state[1])
		var region := AtlasTexture.new()
		region.atlas = ATLAS
		region.region = Rect2(x, y, width, HEIGHT)
		var style := StyleBoxTexture.new()
		style.texture = region
		style.texture_margin_left = 40.0
		style.texture_margin_right = 40.0
		style.texture_margin_top = 20.0
		style.texture_margin_bottom = 20.0
		button.add_theme_stylebox_override(state_name, style)
	button.custom_minimum_size = Vector2(820.0 if wide else 288.0, HEIGHT)
	apply_text_colors(button)


## Mantiene legibles las etiquetas blancas en cada estado del botón.
static func apply_text_colors(button: Button) -> void:
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, Color.WHITE)
	button.add_theme_color_override("font_outline_color", Color("#6b270a"))
	button.add_theme_constant_override("outline_size", 3)
