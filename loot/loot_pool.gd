@tool
class_name LootPool
extends Resource

@export var key: StringName
@export var display_name: String
@export var source_description: String
@export var weighted_item_ids: PackedInt32Array = []
@export_range(0.0, 1.0) var spawn_chance := 1.0
@export var rare_military := false
@export var bundles: Array[LootBundle] = []
@export var bundle_choices: Array[LootBundle] = []

func passes_spawn_gate(rng: RandomNumberGenerator) -> bool:
	return rng != null and not weighted_item_ids.is_empty() \
		and (spawn_chance >= 1.0 or (spawn_chance > 0.0 and rng.randf() < spawn_chance))

func roll(rng: RandomNumberGenerator) -> int:
	if rng == null or weighted_item_ids.is_empty():
		return -1
	return weighted_item_ids[rng.randi_range(0, weighted_item_ids.size() - 1)]

func roll_bundle(rng: RandomNumberGenerator) -> PackedInt32Array:
	var selection := roll_bundle_selection(rng)
	return selection.get("project_item_ids", PackedInt32Array())

func roll_bundle_selection(rng: RandomNumberGenerator) -> Dictionary:
	if rng == null or bundle_choices.is_empty():
		return {}
	var bundle := bundle_choices[rng.randi_range(0, bundle_choices.size() - 1)]
	return {"project_item_ids": bundle.project_item_ids.duplicate(), "drop_offsets": bundle.drop_offsets.duplicate()}
