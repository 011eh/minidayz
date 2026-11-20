class_name ItemSlotRef
extends RefCounted

enum Kind { EQUIPMENT, GEAR_SLOT, GROUND }

var kind: Kind
var inventory: PlayerInventory
var equipment_type := -1
var gear: Gear
var index := -1
var world_item: WorldItem

static func equipment(value: PlayerInventory, type: int) -> ItemSlotRef:
	var result := ItemSlotRef.new()
	result.kind = Kind.EQUIPMENT
	result.inventory = value
	result.equipment_type = type
	return result

static func in_gear(container: Gear, slot: int) -> ItemSlotRef:
	var result := ItemSlotRef.new()
	result.kind = Kind.GEAR_SLOT
	result.gear = container
	result.index = slot
	return result

static func ground(node: WorldItem) -> ItemSlotRef:
	var result := ItemSlotRef.new()
	result.kind = Kind.GROUND
	result.world_item = node
	return result

func is_valid() -> bool:
	match kind:
		Kind.EQUIPMENT:
			return is_instance_valid(inventory) and not inventory.is_queued_for_deletion() \
				and equipment_type >= 0 and equipment_type < PlayerInventory.EQUIPMENT_SLOT_NUMBER \
				and equipment_type < inventory.equipment_slots.size()
		Kind.GEAR_SLOT:
			return is_instance_valid(gear) and Item.is_live(gear) and index >= 0 and index < gear.slots.size()
		Kind.GROUND:
			return is_instance_valid(world_item) and not world_item.is_queued_for_deletion() \
				and world_item.is_inside_tree()
	return false

func get_item() -> Item:
	if not is_valid():
		return null
	match kind:
		Kind.EQUIPMENT: return inventory.equipment_slots[equipment_type]
		Kind.GEAR_SLOT: return gear.slots[index]
		Kind.GROUND: return world_item.instance
	return null

func same_slot(other: ItemSlotRef) -> bool:
	if other == null or kind != other.kind:
		return false
	match kind:
		Kind.EQUIPMENT: return inventory == other.inventory and equipment_type == other.equipment_type
		Kind.GEAR_SLOT: return gear == other.gear and index == other.index
		Kind.GROUND: return world_item == other.world_item
	return false
