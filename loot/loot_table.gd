@tool
class_name LootTable
extends Resource

const FOOD := &"food"
const HOUSEHOLD := &"household"
const CLOTHING := &"clothing"
const GENERAL := &"general"
const TOOLS := &"tools"
const MEDICAL := &"medical"
const LARGE_GENERAL := &"large_general"
const POLICE_AMMO := &"police_ammo"
const ADVANCED_MILITARY := &"advanced_military"
const FARM := &"farm"
const MILITARY := &"military"
const POLICE_EQUIPMENT := &"police_equipment"
const LARGE_HOUSEHOLD := &"large_household"
const SUPERMARKET := &"supermarket"
const RARE_MILITARY := &"rare_military"
const SMALL_MISC := &"small_misc"
const VENDING := &"vending"
const ARMORY := &"armory"
const GUN_RACK := &"gun_rack"
const HOUSEHOLD_VARIANT := &"household_variant"
const ELITE_MILITARY := &"elite_military"
const BUNKER_SUPPLIES := &"bunker_supplies"
const BUNKER_EQUIPMENT := &"bunker_equipment"
const BUNKER_SPECIAL := &"bunker_special"
const VEHICLE_CIVILIAN := &"vehicle_civilian"
const VEHICLE_UTILITY := &"vehicle_utility"
const VEHICLE_POLICE := &"vehicle_police"
const HUNTER_WEAPONS := &"hunter_weapons"
const HUNTER_SUPPLIES := &"hunter_supplies"
const HUNTER_MEAT := &"hunter_meat"

@export var pools: Dictionary[StringName, LootPool] = {}
@export var item_rules: Array[LootSpawnRule] = []

func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	for key in pools:
		var pool := pools[key]
		if pool == null or pool.key != key:
			errors.append("战利品注册表键与池键不一致：" + key)
	for file in DirAccess.get_files_at("res://loot/pools"):
		if not file.ends_with(".tres"):
			continue
		var path := "res://loot/pools/" + file
		var pool := load(path) as LootPool
		if pool == null or not pools.has(pool.key):
			errors.append("战利品池资源未登记：" + path)
	return errors

func rule_for(project_item_id: int) -> LootSpawnRule:
	for rule in item_rules:
		if rule.project_item_id == project_item_id:
			return rule
	return null

func passes_spawn_gate(pool: LootPool, rng: RandomNumberGenerator) -> bool:
	return pool != null and configured_pool(pool).passes_spawn_gate(rng)

func roll(pool: LootPool, rng: RandomNumberGenerator) -> int:
	return configured_pool(pool).roll(rng) if pool != null else -1

func roll_bundle(pool: LootPool, rng: RandomNumberGenerator) -> PackedInt32Array:
	return configured_pool(pool).roll_bundle(rng) if pool != null else PackedInt32Array()

func roll_bundle_selection(pool: LootPool, rng: RandomNumberGenerator) -> Dictionary:
	return configured_pool(pool).roll_bundle_selection(rng) if pool != null else {}

func configured_pool(pool: LootPool) -> LootPool:
	return pools.get(pool.key, pool)
