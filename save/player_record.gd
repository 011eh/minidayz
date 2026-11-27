class_name PlayerRecord
extends RefCounted

const MAX_PROJECT_ITEM_ID := 2147483647

var data: Dictionary
var inventory: InventoryData

static func prepare(record: Dictionary, catalog: PerkCatalog, diagnostic: Dictionary = {}) -> PlayerRecord:
	diagnostic.clear()
	if not SaveRecord.json_value(record) or not SaveRecord.vector(record.get("position")) \
			or not SaveRecord.vector(record.get("facing")) or not record.get("inventory") is Dictionary \
			or not record.get("status") is Dictionary or not record.get("progression") is Dictionary \
			or not record.get("fishing") is Dictionary:
		return _invalid(diagnostic, "The player position, direction or required data is invalid.")
	if not SaveRecord.integer(record.get("character_id"), CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID):
		return _invalid(diagnostic, "The character identity is invalid.")
	var held: Variant = record.get("held_slot")
	if not SaveRecord.integer(held, PlayerInventory.EquipmentType.MAIN_WEAPON, PlayerInventory.EquipmentType.MELEE_WEAPON):
		return _invalid(diagnostic, "The held equipment slot is invalid.")
	var fishing: Dictionary = record.fishing
	if not fishing.has("rng") or (fishing.rng != null and not SaveRecord.valid_rng(fishing.rng)):
		return _invalid(diagnostic, "The fishing random state is invalid.")
	var status_data: Dictionary = record.status
	if not SaveRecord.integer_text(status_data.get("survival_rng_seed")) \
			or not SaveRecord.integer_text(status_data.get("survival_rng_state")):
		return _invalid(diagnostic, "The survival random state is invalid.")
	var action: Variant = status_data.get("action")
	if not action is Dictionary:
		return _invalid(diagnostic, "The pending action format is invalid.")
	if not action.is_empty():
		if not action.get("kind") is String or action.kind.is_empty():
			return _invalid(diagnostic, "The pending action type is invalid.")
		if action.kind == "item" and (not SaveRecord.integer(action.get("id"), 0, MAX_PROJECT_ITEM_ID) \
				or not SaveRecord.number(action.get("portion"), 0.0, 1.0) or action.portion <= 0.0):
			return _invalid(diagnostic, "The pending consumption item or portion is invalid.")
	var prepared_inventory := InventoryData.from_dict(record.inventory)
	if prepared_inventory == null:
		return _invalid(diagnostic, "The inventory items could not be rebuilt.")
	if int(held) != PlayerInventory.EquipmentType.MELEE_WEAPON and prepared_inventory.equipment_slots[int(held)] == null:
		return _invalid(diagnostic, "The held equipment is no longer in the inventory.")
	var inventory_probe := PlayerInventory.new()
	var inventory_valid := inventory_probe.replace_data(prepared_inventory)
	inventory_probe.free()
	if not inventory_valid:
		return _invalid(diagnostic, "The inventory equipment or item ownership is invalid.")
	var status_probe := PlayerStatus.new()
	# World callbacks are bound only after the staged world's objects and inventory exist.
	var status_valid := status_probe.from_dict(status_data, func(_action: Dictionary) -> Dictionary:
		return {"complete": func(): pass})
	var progression_probe := PlayerProgression.new()
	progression_probe.catalog = catalog
	var progression_valid := progression_probe.from_dict(record.progression)
	progression_probe.free()
	status_probe.free()
	if not status_valid:
		return _invalid(diagnostic, "The survival state or remaining action time is invalid.")
	if not progression_valid:
		return _invalid(diagnostic, "The experience or perk state is invalid.")
	var prepared := PlayerRecord.new()
	prepared.data = record.duplicate(true)
	prepared.data.character_id = int(record.character_id)
	# Action identifiers and counts retain their declared integer type after JSON decoding.
	for key in ["project_item_id", "recipe_index", "first_id", "second_id", "quantity", "variant"]:
		if SaveRecord.integer(prepared.data.status.action.get(key)):
			prepared.data.status.action[key] = int(prepared.data.status.action[key])
	prepared.inventory = prepared_inventory
	return prepared

static func _invalid(diagnostic: Dictionary, message: String) -> PlayerRecord:
	diagnostic["message"] = message
	return null
