class_name CuttingPlatingStation extends Station

## Una sola vista que conserva ambos controladores de juego e inventario.
@onready var cutting: CorteDesmenuce = $Corte
@onready var plating: PreparationStation = $Emplatado
@onready var prepared_source: FoodSpawner = $Emplatado/Ingredientes
