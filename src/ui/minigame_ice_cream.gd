extends MinigameDemo

const SINGLE_BITES: Array[Texture2D] = [
	preload("res://assets/sprites/minigames/objects/helado/Paleta_1_1.png"),
	preload("res://assets/sprites/minigames/objects/helado/Paleta_1_2.png"),
	preload("res://assets/sprites/minigames/objects/helado/Paleta_1_3.png"),
	preload("res://assets/sprites/minigames/objects/helado/Paleta_1_4.png"),
	preload("res://assets/sprites/minigames/objects/helado/Paleta_1_5.png"),
]
const LEFT_BITES: Array[Texture2D] = [
	preload("res://assets/sprites/minigames/objects/helado/Paleta_2_1_1.png"),
	preload("res://assets/sprites/minigames/objects/helado/Paleta_2_1_2.png"),
	preload("res://assets/sprites/minigames/objects/helado/Paleta_2_1_3.png"),
	preload("res://assets/sprites/minigames/objects/helado/Paleta_2_1_4.png"),
]
const RIGHT_BITES: Array[Texture2D] = [
	preload("res://assets/sprites/minigames/objects/helado/Paleta_2_2_1.png"),
	preload("res://assets/sprites/minigames/objects/helado/Paleta_2_2_2.png"),
	preload("res://assets/sprites/minigames/objects/helado/Paleta_2_2_3.png"),
	preload("res://assets/sprites/minigames/objects/helado/Paleta_2_2_4.png"),
]
const JOINED_POP := preload("res://assets/sprites/minigames/objects/helado/Paleta_2.png")
const SINGLE_STICK := preload("res://assets/sprites/minigames/objects/helado/Palo de helado.png")
const TWIN_STICKS := preload("res://assets/sprites/minigames/objects/helado/Palo de helado gemelos.png")

@onready var _background: TextureRect = $Overlay/Background
@onready var _playfield: Node2D = $Overlay/Playfield

var _bites_taken: Dictionary[TextureButton, int] = {}
var _remaining_pieces := 0


func _ready() -> void:
	_background.resized.connect(_fit_playfield.bind(_playfield, _background))
	_fit_playfield(_playfield, _background)
	if randf() < 0.5:
		_spawn_single_pop()
	else:
		_spawn_joined_pop()
	super._ready()


func _spawn_single_pop() -> void:
	_remaining_pieces = 1
	var button := _make_button(SINGLE_BITES[0], Vector2(755, 200))
	_track_bites(button, SINGLE_BITES, SINGLE_STICK, Vector2(157, 241))


func _spawn_joined_pop() -> void:
	var button := _make_button(JOINED_POP, Vector2(800, 220))
	button.pressed.connect(_split_pop.bind(button), CONNECT_ONE_SHOT)


## El primer clic separa las mitades; cada una lleva sus propias mordidas.
func _split_pop(joined: TextureButton) -> void:
	joined.hide()
	joined.queue_free()
	_remaining_pieces = 2
	var left := _make_button(LEFT_BITES[0], Vector2(806, 220))
	var right := _make_button(RIGHT_BITES[0], Vector2(945, 219))
	var split := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	split.tween_property(left, "position:x", 750.0, 0.16)
	split.tween_property(right, "position:x", 1001.0, 0.16)
	_track_bites(left, LEFT_BITES, _stick_half(Rect2(0, 0, 106, 469)), Vector2(62, 192))
	_track_bites(right, RIGHT_BITES, _stick_half(Rect2(106, 0, 107, 469)), Vector2(27, 193))


func _make_button(texture: Texture2D, top_left: Vector2) -> TextureButton:
	var button := TextureButton.new()
	button.texture_normal = texture
	button.position = top_left
	button.size = texture.get_size()
	button.focus_mode = Control.FOCUS_NONE
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_playfield.add_child(button)
	return button


func _stick_half(region: Rect2) -> AtlasTexture:
	var stick := AtlasTexture.new()
	stick.atlas = TWIN_STICKS
	stick.region = region
	return stick


func _track_bites(button: TextureButton, stages: Array[Texture2D], stick: Texture2D, stick_offset: Vector2) -> void:
	_bites_taken[button] = 0
	button.pressed.connect(_take_bite.bind(button, stages, stick, stick_offset))


## Cada pulsación avanza exactamente una etapa y deja el palo al agotar la pieza.
func _take_bite(button: TextureButton, stages: Array[Texture2D], stick: Texture2D, stick_offset: Vector2) -> void:
	if _completed or not _bites_taken.has(button):
		return
	var bite := _bites_taken[button] + 1
	if bite < stages.size():
		_bites_taken[button] = bite
		button.texture_normal = stages[bite]
		return

	_bites_taken.erase(button)
	var remaining_stick := Sprite2D.new()
	remaining_stick.texture = stick
	remaining_stick.centered = false
	remaining_stick.position = button.position + stick_offset
	_playfield.add_child(remaining_stick)
	button.hide()
	button.queue_free()
	_remaining_pieces -= 1
	if _remaining_pieces == 0:
		# Deja ver el último palito antes de que Main cierre la escena.
		var remaining_time := _timer.time_left
		_timer.stop()
		_pie_timer.set_progress(remaining_time, time_limit_seconds)
		set_process(false)
		var reveal := create_tween()
		reveal.tween_interval(0.2)
		reveal.tween_callback(_finish.bind(true))
