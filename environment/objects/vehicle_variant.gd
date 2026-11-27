@tool
class_name VehicleVariant
extends Resource

@export var display_name: String
@export var sprite_row := 0
@export var loot_position := Vector2.ZERO
@export var search_offset := Vector2.ZERO
@export var search_size := Vector2.ZERO
@export var highlight_position := Vector2.ZERO
@export var highlight_region := Rect2()
@export var loot_pool: LootPool
