extends Control

@onready var icono : TextureRect = $HBoxContainer/TextureRect
@onready var boton : TextureButton = $HBoxContainer/TextureButton

var tween : Tween

func _ready() -> void:
	icono.modulate.a = 0.0
	_apply_localized_atlas()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_localized_atlas()


## Cambia ambos estados del botón al atlas del idioma actual.
func _apply_localized_atlas() -> void:
	var path := tr("MENU_WIDGET_ATLAS")
	if not ResourceLoader.exists(path):
		path = "res://assets/sprites/ui/buttons/botones_hd_es.png"
	var atlas := load(path) as Texture2D
	if atlas == null:
		return
	for property in ["texture_normal", "texture_hover"]:
		var original := boton.get(property) as AtlasTexture
		if original == null:
			continue
		var localized := original.duplicate() as AtlasTexture
		localized.atlas = atlas
		boton.set(property, localized)

func _reset_tween():
	if tween and tween.is_valid():
		tween.kill()
	tween = create_tween()

func _on_mouse_entered() -> void:
	icono.modulate.a = 1.0
	AudioManager.play_sound(AudioManager.SFX.UI_HOVER)

	_reset_tween()
	tween.tween_property(boton, "offset_transform_scale:x", 1.1, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)

func _on_mouse_exited() -> void:
	icono.modulate.a = 0.0
	
	_reset_tween()
	tween.tween_property(boton, "offset_transform_scale:x", 1.0, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
