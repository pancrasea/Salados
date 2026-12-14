extends Resource
class_name CustomerData

## Reusable configuration for one customer archetype or instance.
## Crea un .tres por arquetipo y asígnalo al pool de CustomerSpawner.

## Name shown by interfaces that display customer identity.
@export var display_name: String = "Cliente"
## Voz al entrar en el estado de enojo (30 % de paciencia o menos).
@export_enum("Hombre", "Mujer") var angry_voice_gender: int = 0
## Sprite que se muestra en el Visual del cliente. Si es null se conserva
## la textura que tenga la escena como fallback.
@export var texture: Texture2D
## Etapas opcionales de apariencia por paciencia; prevalecen sobre texture_alt.
@export var skin_variants: Array[CustomerSkinVariant] = []
## Compatibilidad con los arquetipos actuales: cambia de textura al 30 %.
@export var texture_alt: Texture2D
@export var scale: Vector2 = Vector2.ZERO
## Desplazamiento del sprite respecto a su puesto en la fila.
@export var visual_offset: Vector2 = Vector2.ZERO
## Paciencia en segundos. 0 = usar `RunBalance.default_patience` (valor central
## de la partida); el arquetipo solo la define cuando necesita diferenciarse.
@export_range(0.0, 300.0, 1.0) var patience_seconds: float = 0.0
## Item definition that must be delivered to satisfy this order.
## Solo se usa en modo clásico (sin OrderData); en la demo se ignora.
@export var requested_item: ItemData
## Tres pedidos preferidos, en orden de desbloqueo. El spawner sortea solo
## entre las primeras opciones habilitadas por LevelConfig.
@export var favorite_orders: Array[OrderData] = []
## Pago fijo por atender a este arquetipo; no se aplica un multiplicador.
@export_range(0, 100000, 1) var reward: int = 10
## Campo legado reservado; el pago actual usa reward sin multiplicadores.
@export_range(0.0, 100.0, 0.5) var tip_percent: float = 0.0
