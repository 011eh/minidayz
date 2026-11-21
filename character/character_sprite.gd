extends Node2D

@export var layers: Array[Sprite2D] = []

func set_texture(index: int, item: Item) -> void:
	if index < 0 or index >= layers.size() or layers[index] == null:
		return
	layers[index].texture = item.resource.texture if is_instance_valid(item) else null
