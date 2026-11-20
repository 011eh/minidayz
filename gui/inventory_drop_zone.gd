class_name InventoryDropZone
extends Control

enum Kind { EQUIPMENT, MELEE }

@export var kind: Kind
var item_actions: ItemActions.Context

func _ready() -> void:
	ItemDropHighlight.attach(self)

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not is_instance_valid(data) or not data is ItemDragData or data.context != item_actions or not data.is_current():
		return false
	if data.item.is_equipment():
		return item_actions.inventory.can_equip(data.source, data.item)
	return kind == Kind.MELEE and item_actions.inventory.can_equip(data.source, data.item, PlayerInventory.EquipmentType.MELEE_WEAPON)

func _drop_data(at_position: Vector2, data: Variant) -> void:
	if _can_drop_data(at_position, data):
		item_actions.inventory.equip(data.source, data.item)
