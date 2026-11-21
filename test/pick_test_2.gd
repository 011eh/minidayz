extends Node2D


func _ready():
	var item := DevItems.create_gear_random(PlayerInventory.EquipmentType.CLOTHES)
	if item != null:
		add_child(WorldItem.create(item))
	item = DevItems.create_gear_random(PlayerInventory.EquipmentType.CLOTHES)
	if item != null:
		add_child(WorldItem.create(item))
