class_name LevelConfig extends Resource

## Datos de un nivel. Los cuatro PackedScene permiten sustituir la estación
## completa (fondo, decoraciones y colisiones) sin cambiar GameManager. Las
## escenas de atrás y corte deben conservar BackStation y CorteDesmenuce;
## la principal debe conservar el nodo CustomerSpawner.
@export var level_id: String = ""
@export var title_key: String = ""
@export var money_goal: int = 50
## Permite cerrar la jornada inmediatamente al alcanzar la meta.
@export var goal_ends_day: bool = false
## Precio base del encebollado en este nivel. -1 usa el precio del recurso.
@export_range(-1, 100000, 1) var encebollado_price: int = -1
## Errores que agotan el HP y terminan el nivel como derrota.
@export_range(0, 100, 1) var max_mistakes: int = 10
## Probabilidad fija al completar correctamente un pedido.
@export_range(0.0, 1.0, 0.01) var minigame_chance: float = 0.10
## Compatibilidad con niveles anteriores; el HP agotado ya termina el nivel.
@export_range(0.0, 1.0, 0.01) var minigame_chance_when_sanity_empty: float = 0.10
## Escenas del nivel en orden de aparición. Al terminar la lista vuelve al inicio.
@export var minigame_scenes: Array[PackedScene] = []
## Ajustes para los minijuegos que se reutilizan en varios niveles.
@export_range(3, 15, 1) var minigame_coin_count: int = 6
@export_range(1, 3, 1) var minigame_fly_variants: int = 3
## Velocidad de la mosca negra respecto al movimiento base.
@export_range(0.1, 8.0, 0.1) var minigame_black_fly_speed: float = 1.0
## Velocidad de la roja respecto a la negra y longitud de cada tramo del zigzag.
@export_range(0.1, 8.0, 0.1) var minigame_red_fly_speed: float = 1.0
@export_range(0.1, 8.0, 0.1) var minigame_red_fly_path: float = 1.0
@export var minigame_middle_fuse_on: bool = false
## Cantidades de elementos interactivos para fusibles y cables por nivel.
@export_range(3, 5, 1) var minigame_fuse_count: int = 3
@export_range(2, 4, 1) var minigame_wire_count: int = 4
## Segundos de luz al ganar Cables durante un apagón.
@export_range(0.0, 60.0, 1.0) var minigame_power_restore_seconds: float = 0.0
@export var balance: RunBalance
@export var front_station: PackedScene
## Textura opcional para Fondo de la estación de clientes; null conserva la escena.
@export var front_background: Texture2D
## Textura frontal opcional mientras está activo el apagón.
@export var blackout_front_background: Texture2D
@export var left_station: PackedScene
@export var right_station: PackedScene
@export var back_station: PackedScene
@export var ui_scene: PackedScene
@export var music: AudioStream
## Ganancia base de la pista del nivel, antes del slider global de música.
@export_range(-40.0, 20.0, 0.001) var music_volume_db: float = -10.215
## Tema del gusanito, compartido entre su aparición en la historia y el combate.
@export var boss_music: AudioStream
@export_range(-40.0, 20.0, 0.001) var boss_music_volume_db: float = -10.215
## Música de la estación durante la segunda fase, entre encuentros con el jefe.
@export var boss_phase_music: AudioStream
@export_range(-40.0, 20.0, 0.001) var boss_phase_music_volume_db: float = -10.215

## Salinidad en puntos porcentuales. Al alcanzar el umbral se elige un efecto
## de la pool una sola vez por intento y permanece hasta terminar el día.
## False oculta la barra y desactiva su progreso y eventos en este nivel.
@export var salinity_enabled: bool = true
@export_range(0.0, 100.0, 1.0) var initial_salinity: float = 10.0
@export_range(0.0, 100.0, 1.0) var salinity_per_customer: float = 10.0
@export_range(0.0, 100.0, 1.0) var salinity_threshold: float = 60.0
@export var salinity_effects: Array[LevelEffect] = []
## Precio del mono y puntos de saladez que quita cada pago.
@export_range(0, 100000, 1) var monkey_cost: int = 4
@export_range(0.0, 100.0, 1.0) var monkey_salinity_reduction: float = 100.0
## Tiempo sin minijuegos tras pagar al mono, medido en segundos de jornada activa.
@export_range(0.0, 60.0, 1.0) var monkey_minigame_protection_seconds: float = 15.0

## Clientes y pedidos disponibles durante este nivel.
@export var customer_pool: Array[CustomerData] = []
## Cliente de apertura opcional. Las siguientes llegadas usan customer_pool.
@export var first_customer: CustomerData
## Cantidad de pedidos preferidos disponibles por cliente en este nivel.
@export_range(1, 3, 1) var customer_order_options: int = 3
## Peso de una preferencia con jugo frente a otra; 1 conserva el sorteo uniforme.
@export_range(1.0, 10.0, 0.5) var juice_preference_weight: float = 1.0
## Multiplica la paciencia inicial del arquetipo en este nivel (1 = normal).
@export_range(0.1, 5.0, 0.1) var customer_patience_multiplier: float = 1.0
## Intervalo mínimo entre intentos de aparición; 0 usa el ritmo de RunBalance.
@export_range(0.0, 120.0, 0.5) var min_customer_spawn_interval: float = 0.0
@export var order_base: ItemData
## Pool y cantidad de ingredientes preparados para el encebollado del nivel.
## El sorteo permite repeticiones; el líquido de sopa queda fijo en la receta.
@export var prepared_ingredient_pool: Array[ItemData] = []
@export_range(1, 6, 1) var prepared_ingredient_count: int = 3
@export var standalone_pool: Array[ItemData] = []
## Campo legado conservado para recursos existentes; el pago usa OrderData.price().
@export_range(0, 100000, 1) var standalone_reward_cap: int = 10
@export_range(0.0, 1.0, 0.05) var standalone_chance: float = 0.2
@export var extras_pool: Array[ItemData] = []
## 1 conserva la distribución actual; niveles iniciales pueden pedir menos extras.
@export_range(0.0, 1.0, 0.05) var extras_chance: float = 1.0
@export_range(0, 5, 1) var min_extras: int = 0
@export_range(0, 5, 1) var max_extras: int = 3
## Límite de toppings en extras; el jugo no consume este cupo.
@export_range(0, 5, 1) var max_toppings: int = 3
## Campo legado: el precio actual no usa un piso por arquetipo.
@export var use_minimum_reward: bool = false
## Campo legado: los preparados internos ya no suman al precio de venta.
@export_range(0.1, 10.0, 0.1) var ingredient_price_multiplier: float = 1.0


## Conserva el precio del catálogo para los demás platos y agregados.
func get_item_price(item: ItemData) -> int:
	if item.item_id == "encebollado" and encebollado_price >= 0:
		return encebollado_price
	return item.price
