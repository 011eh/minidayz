extends ItemUI

class_name ItemCardUI


func _refresh() -> void:
	if not Item.is_live(item):
		change_ui_visible(false)
		return
	if item is Gear:
		update_helmet_ui(item)
	else:
		update_general_ui(item)
		icon.texture = item.resource.icon
		if item is RangedWeapon:
			$Info/BulletNumber.text = NUMBER_FORMAT % item.get_round_count()
	change_ui_visible(true)

func update_helmet_ui(gear: Gear) -> void:
	icon.texture = gear.resource.icon
	number_or_durability.text = (NUMBER_FORMAT + '%%') % gear.durability

func change_ui_visible(show_data: bool) -> void:
	has_data = show_data
	if not show_data:
		item = null
	visible = show_data

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not can_receive_drag(data):
		return false
	if data.item.is_equipment():
		return item_actions.inventory.can_equip(data.source, data.item)
	return equipment_type == EQUIPMENT_TYPE.MELEE_WEAPON \
		and item_actions.inventory.can_equip(data.source, data.item, EQUIPMENT_TYPE.MELEE_WEAPON)

func _drop_data(at_position: Vector2, data: Variant) -> void:
	if _can_drop_data(at_position, data):
		item_actions.inventory.equip(data.source, data.item)
