class_name GalleryPhoto extends Resource

## Entrada de galería. `title` y `caption` aceptan claves del CSV de traducciones.
@export var image: Texture2D
@export var title: String = ""
@export_multiline var caption: String = ""
## Muestra el PNG entero en la miniatura; útil para personajes transparentes.
@export var thumbnail_contain: bool = false
## Deja más espacio alrededor de la imagen al abrir su ficha.
@export var small_preview: bool = false
