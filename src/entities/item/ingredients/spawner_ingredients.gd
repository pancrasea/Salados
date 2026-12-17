class_name SpawnerIngredients extends Node2D

@export var item_data: ItemData
@export var item_scene: PackedScene

var current_item: BaseItem = null

func _ready() -> void:
	if item_data:
		_try_generate_item()

func _process(_delta: float) -> void:
	if current_item == null and item_data != null:
		_try_generate_item()

## Repone un vaso vacío cada vez que se consume el anterior.
func _try_generate_item() -> void:
	var new_item := item_scene.instantiate() as BaseItem
	new_item.data = item_data
	
	get_parent().call_deferred("add_child",new_item)
	new_item.set_deferred("global_position", global_position)
	
	current_item = new_item
	
	new_item.tree_exited.connect(_on_remove_item)

func _on_remove_item() -> void:
	current_item = null
