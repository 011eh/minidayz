extends ItemCardUI

class_name PickPileItemUI


@onready
var name_label := %Name


func _refresh() -> void:
	if not Item.is_live(item):
		change_ui_visible(false)
		return
	equipment_type = PlayerInventory.get_equipment_type(item) if item.is_equipment() else PlayerInventory.EquipmentType.SIMPLE_ITEM
	icon.rotation_degrees = item.resource.icon_rotation_degrees

	name_label.text = tr(item.resource.item_name)
	super._refresh()

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return is_instance_valid(data) and data is ItemDragData and data.context == item_actions and data.is_current() \
		and item_actions.inventory.can_drop(data.source, data.item)

func _drop_data(at_position: Vector2, data: Variant) -> void:
	if _can_drop_data(at_position, data):
		item_actions.inventory.drop(data.source, data.item)

func _show_item_menu() -> void:
	pass
