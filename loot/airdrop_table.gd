@tool
class_name AirdropTable
extends Resource

enum Tier { FOOD, SUPPLIES, EQUIPMENT, RARE_EQUIPMENT }
enum DropGroup { NORMAL, UNKNOWN_DIRECTED = 5, DEFENSE_SUPPLIES = 10, MEDICAL = 11,
	MAINTENANCE = 12, WEAPONS_AMMO = 20, ADVANCED_WEAPONS = 21, ELITE_WEAPONS = 22 }

const FOOD_BRANCHES := 2
const SUPPLIES_BRANCHES := 50
const EQUIPMENT_BRANCHES := 11
const FULL_DURABILITY := 100.0

@export var food: LootPool
@export var supplies: LootPool
@export var equipment: LootPool
@export var rare_equipment: LootPool
@export var supplies_thresholds := PackedInt32Array([40, 39, 38])
@export var equipment_thresholds := PackedInt32Array([10, 9, 8])
@export var delivery_choices: Array[AirdropBundle] = []
@export var independent_choices: Array[Array] = []

func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if not delivery_choices.is_empty() and not independent_choices.is_empty():
		errors.append("Airdrop table cannot mix bundle choices and independent choices")
		return errors
	if not delivery_choices.is_empty():
		for choice in delivery_choices:
			if choice == null:
				errors.append("Airdrop table contains an empty delivery choice")
			else:
				errors.append_array(choice.validation_errors())
		return errors
	if not independent_choices.is_empty():
		for choices in independent_choices:
			if choices.is_empty():
				errors.append("Airdrop table contains an empty independent choice set")
				continue
			for delivery_choice in choices:
				if not delivery_choice is Array or delivery_choice.size() != 1 or not delivery_choice[0] is AirdropDelivery:
					errors.append("Airdrop independent choice must contain exactly one delivery")
					continue
				errors.append_array(delivery_choice[0].validation_errors())
		return errors
	for pool in [food, supplies, equipment, rare_equipment]:
		if pool == null or pool.weighted_item_ids.is_empty():
			errors.append("Airdrop tier requires at least one project item")
			continue
		for project_item_id in pool.weighted_item_ids:
			if ItemCreator.get_resource(project_item_id) == null:
				errors.append("Airdrop tier contains an unknown project item")
		for bundle in pool.bundle_choices:
			if bundle == null or bundle.project_item_ids.is_empty():
				errors.append("Airdrop tier contains an empty bundle")
				continue
			for project_item_id in bundle.project_item_ids:
				if ItemCreator.get_resource(project_item_id) == null:
					errors.append("Airdrop bundle contains an unknown project item")
	for thresholds in [supplies_thresholds, equipment_thresholds]:
		if thresholds.size() != GameConfig.DIFFICULTY_PROFILES.size():
			errors.append("Airdrop thresholds require all difficulty levels")
	for threshold in supplies_thresholds:
		if threshold < 0 or threshold > SUPPLIES_BRANCHES:
			errors.append("Airdrop supplies threshold outside branch count")
	for threshold in equipment_thresholds:
		if threshold < 0 or threshold > EQUIPMENT_BRANCHES:
			errors.append("Airdrop equipment threshold outside branch count")
	return errors

func roll_selection(difficulty: int, rng: RandomNumberGenerator) -> Dictionary:
	if rng == null or difficulty < 0 or difficulty >= supplies_thresholds.size() \
			or difficulty >= equipment_thresholds.size():
		return {}
	var tier := _roll_tier(difficulty, rng)
	var pool: LootPool = [food, supplies, equipment, rare_equipment][tier]
	var project_item_id := pool.roll(rng) if pool != null else -1
	return {"tier": tier, "project_item_id": project_item_id,
		"full_durability": tier >= Tier.EQUIPMENT} if project_item_id >= 0 else {}

func _roll_tier(difficulty: int, rng: RandomNumberGenerator) -> Tier:
	var tier := Tier.FOOD
	if rng.randi_range(0, FOOD_BRANCHES - 1) != 0:
		tier = Tier.SUPPLIES
		if rng.randi_range(0, SUPPLIES_BRANCHES - 1) >= supplies_thresholds[difficulty]:
			tier = Tier.EQUIPMENT
			if rng.randi_range(0, EQUIPMENT_BRANCHES - 1) >= equipment_thresholds[difficulty]:
				tier = Tier.RARE_EQUIPMENT
	return tier

func roll_deliveries(difficulty: int, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if rng == null or difficulty < 0 or difficulty >= GameConfig.DIFFICULTY_PROFILES.size() \
			or not validation_errors().is_empty():
		return result
	if not delivery_choices.is_empty():
		var choice := delivery_choices[rng.randi_range(0, delivery_choices.size() - 1)]
		for delivery in choice.deliveries:
			var record := delivery.to_dict()
			if not record.get("empty", false):
				result.append(record)
		return result
	if not independent_choices.is_empty():
		for choices in independent_choices:
			var delivery: AirdropDelivery = choices[rng.randi_range(0, choices.size() - 1)][0]
			var record := delivery.to_dict()
			if not record.get("empty", false):
				result.append(record)
		return result
	var tier := _roll_tier(difficulty, rng)
	var pool: LootPool = [food, supplies, equipment, rare_equipment][tier]
	var ids := pool.roll_bundle(rng) if not pool.bundle_choices.is_empty() else PackedInt32Array([pool.roll(rng)])
	for project_item_id in ids:
		var record := {"project_item_id": project_item_id}
		if tier >= Tier.EQUIPMENT:
			record.durability = FULL_DURABILITY
		result.append(record)
	return result

func roll(difficulty: int, rng: RandomNumberGenerator) -> int:
	return roll_selection(difficulty, rng).get("project_item_id", -1)

static func crate_frame(group: int) -> int:
	if group == DropGroup.UNKNOWN_DIRECTED:
		return 1
	if group in [DropGroup.DEFENSE_SUPPLIES, DropGroup.MEDICAL, DropGroup.MAINTENANCE,
			DropGroup.WEAPONS_AMMO, DropGroup.ADVANCED_WEAPONS, DropGroup.ELITE_WEAPONS]:
		return 2
	return 0
