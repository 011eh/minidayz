@tool
class_name AirdropDelivery
extends Resource

@export var project_item_id := -1
@export var number := -1
@export var durability := -1.0
@export var loaded := -1
@export var allow_empty := false

func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	var type := ItemCreator.get_resource(project_item_id)
	if allow_empty and project_item_id == -1:
		return errors
	if type == null:
		errors.append("Airdrop delivery requires a known project item")
	if number != -1 and (not type is NumberItemResource or number <= 0):
		errors.append("Airdrop number override requires a positive stack quantity")
	if durability != -1.0 and (not (type is DurabilityItemResource or type is GearResource) \
			or not is_finite(durability) or durability < 0.0 or durability > AirdropTable.FULL_DURABILITY):
		errors.append("Airdrop durability override requires a durability item and a percentage")
	if loaded != -1:
		if not type is RangedWeaponResource or loaded < 0:
			errors.append("Airdrop loaded override requires a ranged weapon and nonnegative rounds")
		elif loaded > type.mag_size or (loaded > 0 and type.ammo_types.is_empty()):
			errors.append("Airdrop loaded override exceeds the weapon magazine or lacks ammunition")
	return errors

func to_dict() -> Dictionary:
	if allow_empty and project_item_id == -1:
		return {"empty": true}
	var record := {"project_item_id": project_item_id}
	if number != -1:
		record.number = number
	if durability != -1.0:
		record.durability = durability
	if loaded != -1:
		record.loaded = loaded
	return record
