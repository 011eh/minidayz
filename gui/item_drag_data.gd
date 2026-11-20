class_name ItemDragData
extends RefCounted

var item: Item
var source: ItemSlotRef
var context: Object:
	set(value):
		context = value
		_data_generation = value.inventory.data_generation if is_instance_valid(value) else -1
var _data_generation := -1

func is_current() -> bool:
	if not is_instance_valid(item) or not Item.is_live(item) or source == null or source.get_item() != item \
			or not is_instance_valid(context) or not context.can_act():
		return false
	var inventory: PlayerInventory = context.inventory
	if inventory.data_generation != _data_generation:
		return false
	if source.kind == ItemSlotRef.Kind.GROUND:
		return inventory.can_query_item(item) and not inventory.contains_instance(item)
	return inventory.contains_instance(item) and (source.kind != ItemSlotRef.Kind.GEAR_SLOT \
		or inventory.contains_instance(source.gear)) and (source.kind != ItemSlotRef.Kind.EQUIPMENT \
		or source.inventory == inventory)
