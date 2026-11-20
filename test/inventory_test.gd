extends Node2D

@onready var inventory_ui := $CanvasLayer/InventoryUI as InventoryUI
@onready var inventory := $Player/Inventory as PlayerInventory

func _ready() -> void:
	inventory_ui.setup($Player)
	for type in range(PlayerInventory.EquipmentType.CLOTHES, PlayerInventory.EQUIPMENT_SLOT_NUMBER):
		var item := DevItems.create_equipment_random(type)
		if item != null:
			inventory.put_to_inventory(item)
	for index in range(20):
		var item := DevItems.create_slot_item_random()
		if item != null:
			ItemTestWorld.set_position(item, Vector2(index * 25, 30))
			ItemTestWorld.add(self, item)
