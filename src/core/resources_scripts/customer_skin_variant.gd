class_name CustomerSkinVariant extends Resource

## Se activa cuando la paciencia restante cae a este porcentaje o menos.
@export_range(0.0, 1.0, 0.01) var at_or_below_ratio: float = 0.3
@export var texture: Texture2D
