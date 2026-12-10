class_name LevelEffect extends Resource

## Efecto seleccionable por la barra de salinidad de un nivel.
@export var effect_id: String = ""
@export var title_key: String = ""
## Multiplica la paciencia restante y la de clientes nuevos (lluvia: 0.6 = -40%).
@export_range(0.05, 1.0, 0.05) var patience_time_multiplier: float = 1.0
