extends Node2D
class_name PlayerInventory

signal equipment_changed(type: EquipmentType, item: Item)
signal slot_item_changed(type: EquipmentType, item: Item)
signal item_dropped(instance: Item, position: Vector2)
signal data_replaced(value: InventoryData)

@export var world_root: Node
var world_drop: Callable
var world_drop_available: Callable

enum EquipmentType {
	PLAYER_SLOT,
	CLOTHES,
	PANTS,
	HELMET,
	VEST,
	BACKPACK,
	MAIN_WEAPON,
	PISTOL,
	MELEE_WEAPON,
	SIMPLE_ITEM
}

const EQUIPMENT_SLOT_NUMBER := 9
const WEAPON_OFFSET := EquipmentType.MAIN_WEAPON
static var _inventories: Array[PlayerInventory] = []
var data := InventoryData.new()
var data_generation: int:
	get: return _data_generation
var _data_generation := 0
var item_actions: ItemActions:
	get:
		if item_actions == null and is_instance_valid(owner) and owner is Player:
			# Resolve the specialization after the base action dependency graph has compiled.
			var actions_script := load("res://character/player/player_item_actions.gd") as GDScript
			item_actions = actions_script.new(self, owner.status)
		return item_actions
var _slot_snapshots: Array = []
var _observed_items: Dictionary[int, Item] = {}
var _replacing_data := false
var _command_active := false
var _mutation_depth := 0
var _blocked_items: Dictionary[Item, Array] = {}
var _taken_items: Array[Item] = []
var _dropped_items: Array[Item] = []
var _equipment_notifications: Dictionary[int, Item] = {}

var equipment_slots: Array[Item]:
	get: return data.equipment_slots
	set(value):
		if not _command_active and not _replacing_data:
			data.equipment_slots = value

func _init() -> void:
	_inventories.append(self)
	for item in equipment_slots:
		var snapshot: Array = [item]
		if item is Gear:
			snapshot.append_array(item.slots)
		_slot_snapshots.append(snapshot)
	_sync_item_signals()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_inventories.erase(self)

enum ReceiveMode { PICKUP, STORE, QUERY, SLOT, EQUIP }

func put_to_inventory(item: Item) -> bool:
	return _receive_command(item, ReceiveMode.PICKUP)

func store_item(item: Item) -> bool:
	return _receive_command(item, ReceiveMode.STORE)

func has_space_for(item: Item) -> bool:
	return _receive(item, ReceiveMode.QUERY)

func contains_instance(item: Item) -> bool:
	return is_instance_valid(item) and _observed_items.has(item.get_instance_id())

func move(source: ItemSlotRef, target: ItemSlotRef, expected: Item) -> bool:
	if not can_move(source, target, expected) or not _validate_command_source(source, expected) \
			or _contains_item(expected, target.gear):
		return false
	var previous := target.get_item()
	if previous != null and not can_accept_item(previous):
		return false
	if source.kind == ItemSlotRef.Kind.GEAR_SLOT and previous != null and _contains_item(previous, source.gear):
		return false
	_begin_command([expected])
	if source.kind == ItemSlotRef.Kind.GROUND:
		_put_to_gear_slot(expected, target.gear, target.index)
	else:
		_write_gear_slot(target.gear, target.index, expected)
		if source.kind == ItemSlotRef.Kind.EQUIPMENT:
			equipment_slots[source.equipment_type] = null
			_equipment_notifications[source.equipment_type] = null
		else:
			_write_gear_slot(source.gear, source.index, previous)
	_end_command()
	return true

func equip(source: ItemSlotRef, expected: Item, type: int = -1) -> bool:
	if not can_equip(source, expected, type) or not _validate_command_source(source, expected):
		return false
	var equipment_type := get_equipment_type(expected)
	if not expected.is_equipment() and expected.can_equip_in(EquipmentType.MELEE_WEAPON):
		equipment_type = EquipmentType.MELEE_WEAPON
	_begin_command([expected])
	var success := _receive(expected, ReceiveMode.EQUIP, [], equipment_type)
	_end_command()
	return success

func drop(source: ItemSlotRef, expected: Item) -> bool:
	if not can_drop(source, expected) or not _validate_command_source(source, expected):
		return false
	_begin_command([expected])
	_drop_to_world(expected)
	_end_command()
	return true

func can_move(source: ItemSlotRef, target: ItemSlotRef, expected: Item) -> bool:
	if not _current_command_source(source, expected) or not _valid_container_slot(target) \
			or source.same_slot(target) or expected == target.gear:
		return false
	match source.kind:
		ItemSlotRef.Kind.GROUND:
			return target.get_item() == null and not expected.is_equipment() and expected.fits_in_container()
		ItemSlotRef.Kind.EQUIPMENT:
			return target.get_item() == null and not expected.is_equipment() and expected.can_equip_in(EquipmentType.MELEE_WEAPON)
		ItemSlotRef.Kind.GEAR_SLOT:
			return true
	return false

func can_equip(source: ItemSlotRef, expected: Item, type: int = -1) -> bool:
	if not _current_command_source(source, expected) or (source.kind == ItemSlotRef.Kind.EQUIPMENT and expected.is_equipment()):
		return false
	var equipment_type := get_equipment_type(expected)
	if not expected.is_equipment() and expected.can_equip_in(EquipmentType.MELEE_WEAPON):
		equipment_type = EquipmentType.MELEE_WEAPON
	return equipment_type > EquipmentType.PLAYER_SLOT and equipment_type < EQUIPMENT_SLOT_NUMBER \
		and (type == -1 or type == equipment_type)

func can_drop(source: ItemSlotRef, expected: Item) -> bool:
	return _current_command_source(source, expected) and source.kind != ItemSlotRef.Kind.GROUND \
		and world_drop_available.is_valid() and world_drop_available.call()

func _current_command_source(source: ItemSlotRef, expected: Item) -> bool:
	if _command_active or _replacing_data or not can_manage_items() or source == null \
			or not source.is_valid() or not Item.is_live(expected) or source.get_item() != expected:
		return false
	match source.kind:
		ItemSlotRef.Kind.EQUIPMENT:
			return source.inventory == self and source.equipment_type != EquipmentType.PLAYER_SLOT and contains_instance(expected)
		ItemSlotRef.Kind.GEAR_SLOT:
			return _valid_container_slot(source) and contains_instance(expected)
		ItemSlotRef.Kind.GROUND:
			return can_query_item(expected) and not contains_instance(expected)
	return false

func can_query_item(value: Variant) -> bool:
	if not value is Item or not Item.is_live(value) or value == equipment_slots[EquipmentType.PLAYER_SLOT]:
		return false
	if owner is Player and owner.is_driving() and not contains_instance(value):
		return false
	for inventory in _inventories:
		if inventory != self and inventory.contains_instance(value):
			return false
	return true

func split_stack(item: NumberItem, amount: int, source: ItemSlotRef = null) -> bool:
	if _command_active or _replacing_data or not can_manage_items() or not Item.is_live(item) \
			or not can_accept_item(item) or not item.resource.stackable or amount < 1 or amount >= item.number:
		return false
	if source != null:
		if source.kind != ItemSlotRef.Kind.GROUND or not _validate_command_source(source, item):
			return false
	elif not contains_instance(item):
		return false
	var part := item.duplicate() as NumberItem
	if part == null:
		return false
	part.number = amount
	_begin_command([item, part])
	item.number -= amount
	if not _receive(part, ReceiveMode.SLOT):
		_drop_to_world(part)
	_end_command()
	return true

func _validate_command_source(source: ItemSlotRef, expected: Item) -> bool:
	if _command_active or _replacing_data or not can_manage_items() or source == null \
			or not source.is_valid() or not is_instance_valid(expected) \
			or source.get_item() != expected or not can_accept_item(expected):
		return false
	match source.kind:
		ItemSlotRef.Kind.EQUIPMENT:
			return source.inventory == self and source.equipment_type != EquipmentType.PLAYER_SLOT
		ItemSlotRef.Kind.GEAR_SLOT:
			return _valid_container_slot(source)
		ItemSlotRef.Kind.GROUND:
			return get_inventory_owner(expected) == null
	return false

func _valid_container_slot(slot: ItemSlotRef) -> bool:
	return slot != null and slot.kind == ItemSlotRef.Kind.GEAR_SLOT and slot.is_valid() \
		and equipment_slots.has(slot.gear) and _has_capacity(slot.gear)

func _begin_command(candidates: Array[Item] = []) -> void:
	_command_active = true
	_mutation_depth += 1
	for item in _get_items(true, true) + candidates:
		_block_item_tree(item)

func _end_command(publish_status: Callable = Callable(), publish_world: Callable = Callable(), world_already_published := false) -> void:
	if not world_already_published and not _dropped_items.is_empty() and world_drop.is_valid():
		world_drop.call(_dropped_items.duplicate(), owner.global_position)
	_sync_item_signals()
	var changed: Array[Item] = []
	for item in _blocked_items:
		var snapshot := _blocked_items[item]
		item.set_block_signals(snapshot[0])
		if not snapshot[0] and snapshot[1] != _item_state(item):
			changed.append(item)
	_blocked_items.clear()
	if publish_world.is_valid():
		publish_world.call()
	for item in _taken_items:
		item.taken.emit()
	_taken_items.clear()
	for item in _dropped_items:
		item_dropped.emit(item, owner.global_position)
	_dropped_items.clear()
	for item in changed:
		item.emit_changed()
	for type in _equipment_notifications:
		equipment_changed.emit(type, _equipment_notifications[type])
	_equipment_notifications.clear()
	_mutation_depth -= 1
	_notify_changes()
	if publish_status.is_valid():
		publish_status.call()
	_command_active = false

func _block_item_tree(item: Item) -> void:
	if item == null or _blocked_items.has(item):
		return
	_blocked_items[item] = [item.is_blocking_signals(), _item_state(item)]
	item.set_block_signals(true)
	for child in _contained_items(item):
		_block_item_tree(child)

func _item_state(item: Item) -> Array:
	var state: Array = [item.resource, item.consumed]
	if item is NumberItem:
		state.append_array([item.number, item.water_remaining, item.food_remaining])
	if item is DurabilityItem:
		state.append(item.durability)
	if item is Gear:
		state.append(item.slots.duplicate())
	if item is RangedWeapon:
		state.append(item.round)
	return state

func _mark_taken(item: Item) -> void:
	if not _taken_items.has(item):
		_taken_items.append(item)

func _write_gear_slot(gear: Gear, index: int, value: Item) -> void:
	_mutation_depth += 1
	gear.set_slot(index, value)
	_mutation_depth -= 1

func can_replace_data(value: InventoryData) -> bool:
	return not _replacing_data and not _command_active and _can_replace_data(value)

func drop_all_on_death() -> bool:
	if not WorldActionContext.is_live(self) or not owner is Player or not WorldActionContext.is_live(owner) \
			or owner.inventory != self or owner.status.health > 0.0 or not can_replace_data(data) \
			or not world_drop.is_valid() or not world_drop_available.is_valid() or not world_drop_available.call():
		return false
	var roots: Array[Item] = []
	var pocket := equipment_slots[EquipmentType.PLAYER_SLOT] as Gear
	for item in pocket.slots:
		if item != null:
			roots.append(item)
	for type in range(EquipmentType.CLOTHES, EQUIPMENT_SLOT_NUMBER):
		if equipment_slots[type] != null:
			roots.append(equipment_slots[type])
	_begin_command(roots)
	# The trusted world sink accepts the complete set before any inventory ownership is detached.
	if not roots.is_empty() and not world_drop.call(roots.duplicate(), owner.global_position):
		_end_command()
		return false
	for item in roots:
		_detach_item(item)
	_dropped_items.append_array(roots)
	_end_command(Callable(), Callable(), true)
	return true

func replace_data(value: InventoryData) -> bool:
	if not can_replace_data(value):
		return false
	if value == data:
		return true
	_replacing_data = true
	_data_generation += 1
	data = value
	_slot_snapshots.clear()
	_sync_item_signals()
	for type in range(EQUIPMENT_SLOT_NUMBER):
		equipment_changed.emit(type, equipment_slots[type])
	_notify_changes()
	data_replaced.emit(data)
	_replacing_data = false
	return true

func _can_replace_data(value: InventoryData) -> bool:
	if value == null or value.equipment_slots.size() != EQUIPMENT_SLOT_NUMBER:
		return false
	var pocket := value.equipment_slots[EquipmentType.PLAYER_SLOT] as Gear
	if not Item.is_live(pocket) or pocket.resource != preload("res://item/res/gear/player_pocket.tres"):
		return false
	var foreign_items := {}
	for inventory in _inventories:
		if inventory != self:
			for stored in inventory._get_items(true, true):
				foreign_items[stored.get_instance_id()] = true
	var visited := {}
	for type in range(EQUIPMENT_SLOT_NUMBER):
		var item := value.equipment_slots[type]
		if item == null:
			continue
		if not _can_accept_tree(item, visited, foreign_items) or not item.can_equip_in(type):
			return false
		var contents: Array[Item] = []
		_collect_item_tree(item, contents, {})
		for stored in contents:
			if stored is Gear and stored.slots.size() != stored.get_resource().slot_number:
				return false
	return true

func put_to_slot(item: Item, gears: Array[Gear] = []) -> bool:
	return _receive_command(item, ReceiveMode.SLOT, gears)

func _receive_command(item: Item, mode: ReceiveMode, gears: Array[Gear] = []) -> bool:
	if _command_active or _replacing_data:
		return false
	_begin_command([item])
	var success := _receive(item, mode, gears)
	_end_command()
	return success

func _receive(item: Item, mode: ReceiveMode, gears: Array[Gear] = [], type: int = -1, index: int = -1) -> bool:
	if not can_accept_item(item):
		return false
	if mode in [ReceiveMode.PICKUP, ReceiveMode.STORE, ReceiveMode.QUERY] and _get_items(true).has(item):
		if mode != ReceiveMode.QUERY:
			_mark_taken(item)
		return true
	if mode in [ReceiveMode.STORE, ReceiveMode.QUERY] and not _space_for(item):
		return false
	if mode == ReceiveMode.QUERY:
		return true
	if mode == ReceiveMode.EQUIP or (item.is_equipment() and mode != ReceiveMode.SLOT \
			and (mode == ReceiveMode.PICKUP or equipment_slots[get_equipment_type(item)] == null)):
		var equipment_type := get_equipment_type(item)
		if equipment_type <= EquipmentType.PLAYER_SLOT or equipment_type >= EQUIPMENT_SLOT_NUMBER \
				or (type != -1 and type != equipment_type) or not (item.is_equipment() or (item.can_equip_in(EquipmentType.MELEE_WEAPON) and not item.is_equipment())):
			return false
		_equip_item(equipment_type, item)
		return equipment_slots[equipment_type] == item
	if not item.fits_in_container() or (item is Gear and equipment_slots.has(item)):
		return false
	if type != -1:
		var gear := _slot_target(type, index)
		if gear == null or gear.slots[index] != null or _contains_item(item, gear):
			return false
		var success := _put_to_gear_slot(item, gear, index)
		_notify_changes()
		return success
	if gears.is_empty():
		gears = get_gear_sort_by_durability()
	if mode != ReceiveMode.SLOT and item is NumberItem and item.resource.stackable:
		if _stack_item(item, find_stackable_items(item, gears)):
			_notify_changes()
			return true
	var success := _place_in_slots(item, gears)
	_notify_changes()
	return success

func get_gear_sort_by_durability() -> Array[Gear]:
	var gears: Array[Gear] = []
	for item in equipment_slots.slice(0, WEAPON_OFFSET):
		if item is Gear and Item.is_live(item) and _has_capacity(item):
			gears.append(item)
	gears.sort_custom(func(first: Gear, second: Gear) -> bool: return first.durability > second.durability)
	return gears

func find_stackable_items(item: NumberItem, gears: Array[Gear]) -> Array[NumberItem]:
	var matches: Array[NumberItem] = []
	if not item.resource.stackable:
		return matches
	for gear in gears:
		if not equipment_slots.has(gear):
			continue
		for stored in gear.slots:
			if stored is NumberItem and Item.is_live(stored) and stored != item \
					and stored.resource.stackable and stored.resource == item.resource \
					and stored.number < stored.resource.stack_limit:
				matches.append(stored)
	return matches

func _place_in_slots(item: Item, gears: Array[Gear]) -> bool:
	for gear in gears:
		if gear == null or not equipment_slots.has(gear) or gear == item or _contains_item(item, gear) \
				or not _has_capacity(gear):
			continue
		while gear.has_empty_slot():
			if _put_to_gear_slot(item, gear, gear.find_empty_slot()):
				return true
	return false

func _put_to_gear_slot(item: Item, gear: Gear, index: int) -> bool:
	if item is NumberItem and item.resource.stackable:
		var limit: int = item.resource.stack_limit
		if limit > 0 and item.number > limit:
			var stack := item.duplicate() as NumberItem
			stack.number = limit
			_block_item_tree(stack)
			_write_gear_slot(gear, index, stack)

			item.number -= limit
			return false
	_detach_item(item)
	_write_gear_slot(gear, index, item)
	_mark_taken(item)
	return true

func _stack_item(item: NumberItem, inventory_items: Array[NumberItem]) -> bool:
	for stored in inventory_items:
		if not Item.is_live(stored) or stored == item:
			continue
		var transferred := mini(item.number, stored.resource.stack_limit - stored.number)
		stored.number += transferred
		item.number -= transferred
		if item.number == 0:
			_detach_item(item)
			_mark_taken(item)
			return true
	return false

func find_item(item_id: int) -> Item:
	for item in _get_items():
		if item.get_item_id() == item_id:
			return item
	return null

func count_item(item_id: int) -> int:
	var count := 0
	for item in _get_items():
		if item.get_item_id() == item_id:
			count += item.number if item is NumberItem else 1
	return count

func _space_for(item: Item) -> bool:
	if _get_items(true).has(item):
		return true
	if item.is_equipment():
		var type := get_equipment_type(item)
		if type <= EquipmentType.PLAYER_SLOT or type >= EQUIPMENT_SLOT_NUMBER:
			return false
		if equipment_slots[type] == null:
			return true
	if not item.fits_in_container():
		return false
	var gears := get_gear_sort_by_durability()
	var empty_slots := 0
	for gear in gears:
		for stored in gear.slots:
			if not Item.is_live(stored):
				empty_slots += 1
	if item is NumberItem and item.resource.stackable:
		var capacity: int = empty_slots * item.resource.stack_limit
		for stored in find_stackable_items(item, gears):
			capacity += stored.resource.stack_limit - stored.number
		return capacity >= item.number
	return empty_slots > 0

func remove_item(item_id: int, amount: int) -> bool:
	if _command_active or _replacing_data or amount < 0 or count_item(item_id) < amount:
		return false
	_begin_command()
	var remaining := amount
	for item in _get_items():
		if remaining == 0:
			break
		if Item.is_live(item) and item.get_item_id() == item_id:
			var consumed := mini(remaining, item.number if item is NumberItem else 1)
			_consume_item(item, consumed)
			remaining -= consumed
	_end_command()
	return remaining == 0

func consume_item(item: Item, amount: int = 1) -> bool:
	if _command_active or _replacing_data:
		return false
	_begin_command([item])
	var success := _consume_item(item, amount)
	_end_command()
	return success

func commit_action(costs: Array[Dictionary], result: Item = null, apply: Callable = Callable(), drop_at_feet := false,
		publish_world: Callable = Callable()) -> Dictionary:
	if not can_manage_items() or not WorldActionContext.is_live(owner):
		return {}
	var candidates: Array[Item] = []
	var needs_drop := false
	for cost in costs:
		var item: Variant = cost.get("item")
		var amount: Variant = cost.get("amount", 0)
		var wear: Variant = cost.get("wear", 0.0)
		if not item is Item or not can_accept_item(item) or candidates.has(item) \
				or not Item.valid_number(amount, 0, item.number if item is NumberItem else 1) or float(amount) != int(amount) \
				or not Item.valid_number(wear, 0.0, INF) or (wear > 0.0 and not item is DurabilityItem):
			return {}
		candidates.append(item)
		if item is Gear and (amount > 0 or _wear_destroys(item, cost)) and item.slots.any(Item.is_live):
			needs_drop = true
	if result != null:
		if not can_accept_item(result) or get_inventory_owner(result) != null or candidates.has(result):
			return {}
		needs_drop = needs_drop or drop_at_feet or not _space_for(result)
		candidates.append(result)
	if needs_drop and (not world_drop.is_valid() or not world_drop_available.is_valid() or not world_drop_available.call()):
		return {}
	var status := (owner as Player).status
	var before := status.values.to_dict()
	var status_blocked := status.is_blocking_signals()
	var values_blocked := status.values.is_blocking_signals()
	_begin_command(candidates)
	if apply.is_valid():
		status.set_block_signals(true)
		status.values.set_block_signals(true)
	for cost in costs:
		var item: Item = cost.item
		if cost.get("amount", 0) > 0:
			_consume_item(item, int(cost.amount))
		if cost.get("wear", 0.0) > 0.0:
			var destroys := _wear_destroys(item, cost)
			item.wear(cost.wear)
			if destroys:
				_consume_item(item, 1)
	var dropped := false
	if result != null and (drop_at_feet or not _receive(result, ReceiveMode.STORE)):
		_drop_to_world(result)
		dropped = true
	var value: Variant = apply.call() if apply.is_valid() else null
	var publish := Callable()
	if apply.is_valid():
		status.set_block_signals(status_blocked)
		status.values.set_block_signals(values_blocked)
		publish = func():
			if status.values.to_dict() != before:
				if not values_blocked: status.values.emit_changed()
				if not status_blocked:
					if before.is_sick != status.is_sick: status.sick_state_changed.emit(status.is_sick)
					status.status_changed.emit()
	_end_command(publish, publish_world)
	return {"dropped": dropped, "value": value}

func _wear_destroys(item: Item, cost: Dictionary) -> bool:
	var wear: float = cost.get("wear", 0.0)
	return item is DurabilityItem and wear > 0.0 \
		and ((cost.get("destroy_at_zero", false) and wear >= item.durability) \
			or (cost.get("destroy_if_overdrawn", false) and wear > item.durability))

func commit_craft(recipe: Recipe, first: Item, second: Item, result: Item, quantity: int) -> bool:
	if _command_active or _replacing_data or not can_manage_items() or recipe == null \
			or not recipe.can_craft(first, second, self) or recipe.output_quantity(first, second) != quantity \
			or quantity <= 0 or not can_accept_item(result) or get_inventory_owner(result) != null \
			or result == first or result == second or result.resource != recipe.result \
			or (result is NumberItem and result.number != quantity) \
			or not world_drop.is_valid() or not world_drop_available.is_valid() or not world_drop_available.call():
		return false
	var costs: Array[Dictionary] = []
	for item: Item in [first, second]:
		var component := recipe.get_component(item.resource)
		var amount := component.amount_for(item)
		var wear := component.durability_per_result * quantity
		if not is_finite(wear) or wear < 0.0 or (wear > 0.0 and not item is DurabilityItem) \
				or (component.consumed and (amount <= 0 or amount > (item.number if item is NumberItem else 1))):
			return false
		costs.append({"item": item, "amount": amount if component.consumed else 0, "wear": wear,
			"destroy_if_overdrawn": wear > 0.0 and get_inventory_owner(item) == null})
	return not commit_action(costs, result, Callable(), recipe.drop_at_feet).is_empty()

func _consume_item(item: Item, amount: int) -> bool:
	if not can_accept_item(item) or amount <= 0:
		return false
	if item is NumberItem:
		if item.number < amount:
			return false
		if item.number == amount:
			_detach_item(item)
		item.number -= amount
	else:
		if amount != 1:
			return false
		_detach_item(item)
		if item is Gear:
			_drop_contents(item)
		item.consumed = true
	if not Item.is_live(item):
		_mark_taken(item)
	_notify_changes()
	return true

static func get_equipment_type(item: Item) -> EquipmentType:
	return item.resource.equip_slot as EquipmentType if item.resource.equip_slot != ItemResource.EquipSlot.NONE else EquipmentType.SIMPLE_ITEM

func _equip_item(type: EquipmentType, item: Item) -> void:
	if equipment_slots[type] == item:
		return
	_detach_item(item)
	var previous := equipment_slots[type]
	if previous != null:
		if not (previous.can_equip_in(EquipmentType.MELEE_WEAPON) and not previous.is_equipment()) or not _receive(previous, ReceiveMode.SLOT):
			_drop_item(type)
	equipment_slots[type] = item
	_mark_taken(item)
	_equipment_notifications[type] = item
	if item is Gear:
		_release_broken_gear(item)
	_notify_changes()

func drop_item(type: EquipmentType, slot_index: int = -1, update_ui: bool = false) -> void:
	if _command_active or _replacing_data:
		return
	_begin_command()
	_drop_item(type, slot_index, update_ui)
	_end_command()

func _drop_item(type: EquipmentType, slot_index: int = -1, update_ui: bool = false) -> void:
	if type < 0 or type >= EQUIPMENT_SLOT_NUMBER or (slot_index == -1 and type == EquipmentType.PLAYER_SLOT):
		return
	var item: Item
	if slot_index == -1:
		item = equipment_slots[type]
	else:
		var stored := equipment_slots[type]
		if not Item.is_live(stored) or not stored is Gear:
			return
		var gear := stored as Gear
		if slot_index < 0 or slot_index >= gear.slots.size():
			return
		item = gear.slots[slot_index]
	if Item.is_live(item):
		_drop_to_world(item)
	if update_ui:
		_notify_changes()

func drop_to_world(item: Item) -> void:
	if _command_active or _replacing_data:
		return
	_begin_command([item])
	_drop_to_world(item)
	_end_command()

func _drop_to_world(item: Item) -> void:
	if not can_accept_item(item) or not world_drop.is_valid() or not world_drop_available.is_valid() \
			or not world_drop_available.call():
		return
	if not is_instance_valid(owner):
		return
	_detach_item(item)
	_dropped_items.append(item)
	_notify_changes()

func release_broken_gear(gear: Gear) -> void:
	if _command_active or _replacing_data:
		return
	_begin_command([gear])
	_release_broken_gear(gear)
	_end_command()

func _release_broken_gear(gear: Gear) -> void:
	if gear == null or _has_capacity(gear) or not equipment_slots.has(gear):
		return
	for stored in gear.slots.duplicate():
		if Item.is_live(stored):
			_drop_to_world(stored)
	_notify_changes()

func _has_capacity(gear: Gear) -> bool:
	return gear == equipment_slots[EquipmentType.PLAYER_SLOT] or gear.durability > 0.0

func _slot_target(type: int, index: int) -> Gear:
	if type < EquipmentType.PLAYER_SLOT or type >= WEAPON_OFFSET:
		return null
	var gear := equipment_slots[type] as Gear
	if gear == null or not _has_capacity(gear) or index < 0 or index >= gear.slots.size():
		return null
	return gear

func can_manage_items() -> bool:
	return not _command_active and not _replacing_data and is_instance_valid(owner) \
		and owner is Player and not owner.is_queued_for_deletion() and owner.can_control()

func _notify_changes() -> void:
	if _mutation_depth > 0:
		return
	_sync_item_signals()
	for type in range(equipment_slots.size()):
		var item := equipment_slots[type]
		var snapshot: Array = [item]
		if item is Gear:
			snapshot.append_array(item.slots)
		if _slot_snapshots.size() <= type:
			_slot_snapshots.append([])
		if _slot_snapshots[type] != snapshot:
			_slot_snapshots[type] = snapshot
			slot_item_changed.emit(type, item)

func _sync_item_signals() -> void:
	var current: Dictionary[int, Item] = {}
	for item in _get_items(true, true):
		current[item.get_instance_id()] = item
	for id in _observed_items:
		if not current.has(id):
			_observed_items[id].changed.disconnect(_on_item_changed.bind(id))
	for id in current:
		if not _observed_items.has(id):
			current[id].changed.connect(_on_item_changed.bind(id))
	_observed_items = current

func _on_item_changed(id: int) -> void:
	if _command_active:
		return
	_begin_command()
	var item: Item = _observed_items.get(id)
	if item != null and not Item.is_live(item):
		_detach_item(item)
		if item is Gear:
			_drop_contents(item)
	_notify_changes()
	_end_command()

func _detach_item(item: Item) -> void:
	var containers := _get_items(true, true)
	for type in range(equipment_slots.size()):
		if equipment_slots[type] == item:
			equipment_slots[type] = null
			_equipment_notifications[type] = null
	for container in containers:
		if container is Gear:
			for index in range(container.slots.size()):
				if container.slots[index] == item:
					_write_gear_slot(container, index, null)
		elif container is RangedWeapon and container.round == item:
			container.round = null
	_sync_item_signals()

func _get_items(include_loaded_ammo: bool = false, include_player_slot: bool = false) -> Array[Item]:
	var items: Array[Item] = []
	var visited := {}
	for type in range(equipment_slots.size()):
		var item := equipment_slots[type]
		if not Item.is_live(item):
			continue

		_collect_item_tree(item, items, visited, include_loaded_ammo)
	if not include_player_slot:
		items.erase(equipment_slots[EquipmentType.PLAYER_SLOT])
	return items

func _collect_item_tree(item: Item, items: Array[Item], visited: Dictionary, include_loaded_ammo: bool = true) -> void:
	if not Item.is_live(item) or visited.has(item.get_instance_id()):
		return
	visited[item.get_instance_id()] = true
	items.append(item)
	if include_loaded_ammo or not item is RangedWeapon:
		for child in _contained_items(item):
			if child != null:
				_collect_item_tree(child, items, visited, include_loaded_ammo)

static func get_inventory_owner(item: Variant) -> PlayerInventory:
	if not item is Item:
		return null
	for inventory in _inventories:
		if inventory._get_items(true, true).has(item):
			return inventory
	return null

func can_accept_item(item: Variant) -> bool:
	if not item is Item or item == equipment_slots[EquipmentType.PLAYER_SLOT]:
		return false
	var foreign_items := {}
	for inventory in _inventories:
		if inventory != self:
			for stored in inventory._get_items(true, true):
				foreign_items[stored.get_instance_id()] = true
	return _can_accept_tree(item, {}, foreign_items)

func _can_accept_tree(item: Variant, visited: Dictionary, foreign_items: Dictionary) -> bool:
	if not item is Item or not Item.is_live(item) or item.resource == null or visited.has(item.get_instance_id()) \
			or foreign_items.has(item.get_instance_id()):
		return false
	visited[item.get_instance_id()] = true
	for child in _contained_items(item):
		if child != null and not _can_accept_tree(child, visited, foreign_items):
			return false
	return true

func _contains_item(container: Item, item: Item) -> bool:
	var items: Array[Item] = []
	_collect_item_tree(container, items, {})
	return items.has(item)

func _contained_items(item: Item) -> Array[Item]:
	if item is Gear:
		return item.slots
	if item is RangedWeapon and item.round != null:
		return [item.round]
	return []

func _drop_contents(gear: Gear) -> void:
	for stored in gear.slots.duplicate():
		if Item.is_live(stored):
			_drop_to_world(stored)
	for index in range(gear.slots.size()):
		_write_gear_slot(gear, index, null)
