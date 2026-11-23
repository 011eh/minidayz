@tool
class_name LootSpawnRule
extends Resource

@export var project_item_id: int = -1
@export var project_item_name: String
@export var number: LootSample
@export var durability: LootSample
@export var water: LootSample
@export var food: LootSample
@export var loaded: LootSample
@export_range(0.0, 1.0) var loaded_chance := 0.5
@export var farmer_bonus := 0
