class_name InventoryTestInput
extends RefCounted

static func bind_open_lock(ui: InventoryUI) -> void:
	var callback := _apply_open_lock.bind(ui)
	if not ui.opened_changed.is_connected(callback):
		ui.opened_changed.connect(callback)
	_apply_open_lock(ui.is_open, ui)

static func _apply_open_lock(is_open: bool, ui: InventoryUI) -> void:
	if is_instance_valid(ui.player):
		ui.player.locks.set_locked(ui, ControlLocks.COMBAT, is_open)

static func slot(inventory: PlayerInventory, type: int, index: int) -> ItemSlotRef:
	var gear: Gear
	if type >= 0 and type < inventory.equipment_slots.size():
		gear = inventory.equipment_slots[type] as Gear
	return ItemSlotRef.in_gear(gear, index)

static func source(inventory: PlayerInventory, item: Item) -> ItemSlotRef:
	for type in range(inventory.equipment_slots.size()):
		var equipped := inventory.equipment_slots[type]
		if equipped == item:
			return ItemSlotRef.equipment(inventory, type)
		if equipped is Gear:
			var index: int = equipped.slots.find(item)
			if index != -1:
				return ItemSlotRef.in_gear(equipped, index)
	var node := ItemTestWorld.world(item)
	if not node.is_inside_tree():
		inventory.owner.get_parent().add_child(node)
	return ItemSlotRef.ground(node)

static func place(inventory: PlayerInventory, type: int, index: int, item: Item) -> bool:
	return inventory.move(source(inventory, item), slot(inventory, type, index), item)

static func equip(inventory: PlayerInventory, item: Item, type: int = -1) -> bool:
	return inventory.equip(source(inventory, item), item, type)
