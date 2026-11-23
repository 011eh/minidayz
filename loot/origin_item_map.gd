@tool
class_name OriginItemMap
extends Resource

@export var original_ids: PackedInt32Array = []
@export var original_names: PackedStringArray = []
@export var project_ids: PackedInt32Array = []
@export var project_names: PackedStringArray = []

func project_id(original_item_id: int) -> int:
	var index := original_ids.find(original_item_id)
	return project_ids[index] if index >= 0 and index < project_ids.size() else -1
