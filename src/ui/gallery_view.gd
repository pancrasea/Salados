extends Control

## Presenta el catálogo en páginas de 4 × 4; cada foto abre su ficha ampliada.
const GALLERY_RESOURCE: GalleryData = preload("res://resources/config/gallery/gallery.tres")
const PAGE_SIZE: int = 16
const BUTTON_STYLE = preload("res://src/ui/menu_button_style.gd")
const PNG_OUTLINE: Shader = preload("res://src/ui/gallery_png_outline.gdshader")

@onready var _grid: GridContainer = $Content/PhotoGrid
@onready var _page_label: Label = $Content/Pager/PageLabel
@onready var _previous_button: Button = $Content/Pager/PreviousButton
@onready var _next_button: Button = $Content/Pager/NextButton
@onready var _preview: Control = $PreviewOverlay
@onready var _preview_frame: PanelContainer = $PreviewOverlay/Center/PreviewCard/PreviewContent/PhotoFrame
@onready var _preview_margin: MarginContainer = $PreviewOverlay/Center/PreviewCard/PreviewContent/PhotoFrame/PhotoMargin
@onready var _preview_image: TextureRect = $PreviewOverlay/Center/PreviewCard/PreviewContent/PhotoFrame/PhotoMargin/PhotoImage
@onready var _preview_title: Label = $PreviewOverlay/Center/PreviewCard/PreviewContent/PhotoTitle
@onready var _preview_caption: Label = $PreviewOverlay/Center/PreviewCard/PreviewContent/PhotoCaption
@onready var _close_button: Button = $PreviewOverlay/Center/PreviewCard/PreviewContent/CloseButton

var _page: int = 0


func _ready() -> void:
	$Content/Header/Title.text = tr("GALLERY_TITLE")
	$Content/Header/BackButton.text = tr("GALLERY_BACK")
	_previous_button.text = tr("GALLERY_PREVIOUS")
	_next_button.text = tr("GALLERY_NEXT")
	_close_button.text = tr("GALLERY_CLOSE")
	for button: Button in [$Content/Header/BackButton, _previous_button, _next_button, _close_button]:
		BUTTON_STYLE.apply_text_colors(button)
	$Content/Header/BackButton.pressed.connect(_go_back)
	_previous_button.pressed.connect(_change_page.bind(-1))
	_next_button.pressed.connect(_change_page.bind(1))
	_close_button.pressed.connect(_close_photo)
	$PreviewOverlay/Backdrop.gui_input.connect(_on_preview_backdrop_input)
	_preview.hide()
	_render_page()


## Reconstruye exactamente 16 casillas; las vacías reservan sitio para futuras fotos.
func _render_page() -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for offset in PAGE_SIZE:
		var index := _page * PAGE_SIZE + offset
		var photo: GalleryPhoto = GALLERY_RESOURCE.photos[index] if index < GALLERY_RESOURCE.photos.size() else null
		_add_slot(photo, _is_unlocked(index))
	var page_count := maxi((GALLERY_RESOURCE.photos.size() + PAGE_SIZE - 1) / PAGE_SIZE, 1)
	_page_label.text = tr("GALLERY_PAGE").format({"current": _page + 1, "total": page_count})
	_previous_button.disabled = _page == 0
	_next_button.disabled = _page + 1 >= page_count


## Cada nivel superado libera su parte del catálogo: con cinco niveles, un 20 %.
## Las fotos se reparten en el orden del catálogo (1.ª y 6.ª al nivel 1, etc.).
func _is_unlocked(index: int) -> bool:
	var levels := GameManager.get_levels()
	if levels.is_empty():
		return true
	var level := levels[index % levels.size()]
	return level != null and bool(GameManager.completed_levels.get(level.level_id, false))


func _add_slot(photo: GalleryPhoto, unlocked: bool) -> void:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(220.0, 150.0)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.08, 0.82)
	style.border_color = Color.WHITE if unlocked and _is_png(photo) else Color(0.85, 0.76, 0.56, 0.75 if photo != null else 0.25)
	style.set_border_width_all(3)
	style.set_content_margin_all(3.0)
	frame.add_theme_stylebox_override("panel", style)
	_grid.add_child(frame)
	if photo == null or photo.image == null:
		return
	if not unlocked:
		# Sin imagen, título ni clic: la foto no se revela hasta superar el nivel.
		var locked := Label.new()
		locked.text = tr("LEVEL_LOCKED")
		locked.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		locked.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		locked.add_theme_font_size_override("font_size", 30)
		locked.add_theme_color_override("font_color", Color(0.85, 0.76, 0.56))
		frame.add_child(locked)
		return
	var button := TextureButton.new()
	button.texture_normal = photo.image
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED if photo.thumbnail_contain else TextureButton.STRETCH_KEEP_ASPECT_COVERED
	if _is_png(photo):
		button.material = _new_png_outline_material(14.0)
	button.custom_minimum_size = Vector2(214.0, 144.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = tr(photo.title)
	button.pressed.connect(_open_photo.bind(photo))
	frame.add_child(button)


func _change_page(direction: int) -> void:
	var page_count := maxi((GALLERY_RESOURCE.photos.size() + PAGE_SIZE - 1) / PAGE_SIZE, 1)
	_page = clampi(_page + direction, 0, page_count - 1)
	_render_page()


## Muestra imagen, título y leyenda por encima de un fondo negro.
func _open_photo(photo: GalleryPhoto) -> void:
	# En el marco de 1200 × 650, reduce el área anterior de 1000 × 450 a la mitad.
	var horizontal_padding := 350 if photo.small_preview else 0
	var vertical_padding := 213 if photo.small_preview else 0
	_preview_margin.add_theme_constant_override("margin_left", horizontal_padding)
	_preview_margin.add_theme_constant_override("margin_right", horizontal_padding)
	_preview_margin.add_theme_constant_override("margin_top", vertical_padding)
	_preview_margin.add_theme_constant_override("margin_bottom", vertical_padding)
	_preview_image.texture = photo.image
	_preview_image.material = _new_png_outline_material() if _is_png(photo) else null
	var frame_style := _preview_frame.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	frame_style.border_color = Color.WHITE if _is_png(photo) else Color.TRANSPARENT
	_preview_frame.add_theme_stylebox_override("panel", frame_style)
	_preview_title.text = tr(photo.title)
	_preview_caption.text = tr(photo.caption)
	_preview.show()
	_close_button.grab_focus()


## Los PNG reciben borde blanco; los transparentes también resaltan su silueta.
func _is_png(photo: GalleryPhoto) -> bool:
	if photo == null or photo.image == null:
		return false
	# El encebollado usa una región de un atlas PNG; mirar la textura fuente.
	var source: Texture2D = photo.image
	if source is AtlasTexture:
		source = (source as AtlasTexture).atlas
	return source != null and source.resource_path.get_extension().to_lower() == "png"


func _new_png_outline_material(width: float = 6.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PNG_OUTLINE
	material.set_shader_parameter("outline_pixels", width)
	return material


func _close_photo() -> void:
	_preview.hide()


func _on_preview_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_close_photo()


func _go_back() -> void:
	GameManager.go_to_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _preview.visible:
			_close_photo()
		else:
			_go_back()
		get_viewport().set_input_as_handled()
