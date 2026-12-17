extends CanvasLayer
## Emite una sola vez, tanto al terminar la última línea como al omitir.
signal finished

# Cada entrada combina el número de plano con el hablante. 12 es la calle,
# no la ilustración del epílogo. Las traducciones siguen el orden del guion.
const CUES = "00N00L00M00L00L00M00M01N02N03N00M00M00L00L00M00M00L00M00L00M00M04N05T04T06T07N08T09L00M00N00P00M00P00L00P00N00P00P00P00M00L00M00M00L10M00M00P00P00P00M00P00P00L00P00M00P12N12L12N11P12L12P12P12N12M12L"
const ART = "res://assets/story/level_1/"
const STREET = "res://assets/sprites/ui/fondos/fondo_izq.jpg"
const GOLD = Color("ffca61")
const CREAM = Color("fff0cc")
var index := 0
var _closed := false
var _shot := -1
var _page := Control.new()
var _picture := TextureRect.new()
var _previous := TextureRect.new()
var _portrait := TextureRect.new()
var _name := Label.new()
var _body := Label.new()
var _skip := Button.new()
var _next := Button.new()
var _letters: Tween
var _fade: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 105
	var backdrop := ColorRect.new()
	backdrop.color = Color("140f19")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_page)
	_page.size = Vector2(1920, 1080)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_resize)
	_resize()
	for image: TextureRect in [_previous, _picture, _portrait]:
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_place(image, Rect2(0, 0, 1920, 820))
	_place_bar(Color("32202a"), Rect2(0,820,1920,260))
	_place_bar(GOLD, Rect2(0,820,1920,5))
	_portrait.position = Vector2(52,850)
	_portrait.size = Vector2(195,200)
	_portrait.move_to_front()
	_place(_name, Rect2(282,845,1320,54))
	_name.add_theme_font_size_override("font_size",42)
	_place(_body, Rect2(282,905,1320,157))
	_body.add_theme_font_size_override("font_size",38)
	_body.add_theme_color_override("font_color",CREAM)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_button(_skip, "MENU_SKIP", Rect2(1650,36,226,72), _finish)
	_button(_next, "GALLERY_NEXT", Rect2(1640,942,236,78), _advance)
	backdrop.gui_input.connect(_click)
	_show_line()

func _resize() -> void:
	var view := get_viewport().get_visible_rect().size
	_page.scale = Vector2.ONE * minf(view.x / 1920.0, view.y / 1080.0)
	_page.position = (view - _page.size * _page.scale) * 0.5

func _place(node: Control, rect: Rect2) -> void:
	_page.add_child(node)
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _place_bar(color: Color, rect: Rect2) -> void:
	var bar := ColorRect.new()
	bar.color = color
	_place(bar, rect)

func _button(button: Button, key: String, rect: Rect2, action: Callable) -> void:
	_place(button, rect)
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.focus_mode = Control.FOCUS_NONE
	button.text = tr(key)
	button.add_theme_font_size_override("font_size", 32)
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("382231") if state == "normal" else Color("784032")
		style.border_color = GOLD
		style.set_border_width_all(3)
		style.set_corner_radius_all(18)
		button.add_theme_stylebox_override(state, style)
		button.add_theme_color_override(("font_color" if state == "normal" else "font_" + state + "_color"), CREAM)
	button.pressed.connect(action)

# Conserva solo el plano activo y el anterior durante el fundido.
func _show_art(shot: int) -> void:
	if shot == _shot:
		return
	_shot = shot
	if _fade != null:
		_fade.kill()
	_previous.texture = _picture.texture
	var ext := "jpg" if shot in [4,9,10,11] else "png"
	_picture.texture = load(STREET if shot == 12 else ART + "%02d.%s" % [shot,ext])
	_picture.modulate.a = 0.0
	_fade = create_tween()
	_fade.tween_property(_picture, "modulate:a", 1.0, 0.32)
	_fade.tween_callback(func(): _previous.texture = null)

func _show_line() -> void:
	var cue := CUES.substr(index * 3, 3)
	var shot := int(cue.left(2))
	var who := cue.right(1)
	_show_art(shot)
	_name.text = {"L":"Lucho","T":tr("L1_THOUGHT"),"M":"Milo","P":tr("L1_GUY"),"N":""}[who]
	_name.add_theme_color_override("font_color", {"M":Color("ff9561"),"P":Color("8fe2e0")}.get(who,GOLD))
	_portrait.visible = shot in [0,12] and who != "N"
	if _portrait.visible:
		if who == "P":
			if not _portrait.texture is AtlasTexture:
				var portrait := AtlasTexture.new()
				portrait.atlas = load(ART + "11.jpg")
				portrait.region = Rect2(405,330,252,255)
				_portrait.texture = portrait
		else:
			_portrait.texture = load("res://assets/sprites/milo_face.png" if who == "M" else "res://assets/sprites/luxo_face.png")
	var left := 282 if _portrait.visible else 70
	_name.position.x = left
	_body.position = Vector2(left, 881 if who == "N" else 905)
	_body.size = Vector2(1600-left,157)
	_body.text = tr("L1_STORY_%02d" % (index+1))
	_body.visible_ratio = 0.0
	_letters = create_tween()
	_letters.tween_property(_body, "visible_ratio", 1.0, _body.text.length()/50.0)
	_next.text = tr("MENU_CONTINUE" if (index+1)*3 == CUES.length() else "GALLERY_NEXT")

func _click(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_advance()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				_finish()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_RIGHT:
				get_viewport().set_input_as_handled()
				_advance()

func _advance() -> void:
	if _closed:
		return
	if _letters.is_running():
		_letters.kill()
		_body.visible_ratio = 1.0
		return
	index += 1
	if index * 3 >= CUES.length():
		_finish()
	else:
		_show_line()

func _finish() -> void:
	if _closed:
		return
	_closed = true
	hide()
	finished.emit()
