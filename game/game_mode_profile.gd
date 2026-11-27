class_name GameModeProfile
extends Resource

enum SpawnPolicy { UNCHANGED, GUNNER, WILDLIFE }

const RADIATION_TREATMENTS := {
	"res://item/res/status_item/blood_bag.tres": 75.0,
	"res://item/res/status_item/saline_bag.tres": 25.0,
	"res://item/res/status_item/whiskey.tres": 50.0,
}

@export var display_name := ""
@export var unavailable_reason := ""
@export var spawn_policy := SpawnPolicy.UNCHANGED
@export var spawn_delay_seconds := 0.0
@export var density_count := 0
@export var density_delay_seconds := 0.0
@export var skip_survival_milestones := false
@export var forced_difficulty := -1
@export var new_run_difficulty := -1
@export var casual_respawn := false
@export var radiation_enabled := false
@export var breach_enabled := false
@export var disables_survival := false

func starting_difficulty() -> int:
	return forced_difficulty if forced_difficulty >= 0 else new_run_difficulty

static func radiation_reduction_for(resource: NumberItemResource) -> float:
	if resource != null:
		for path: String in RADIATION_TREATMENTS:
			if load(path) == resource:
				return RADIATION_TREATMENTS[path]
	return 0.0

func replaces_spawn_points() -> bool:
	return spawn_policy != SpawnPolicy.UNCHANGED or breach_enabled

func replacement_frame(rng: RandomNumberGenerator) -> int:
	if spawn_policy == SpawnPolicy.GUNNER:
		return ZombieSpawnPoint.SpawnKind.SHOOTER
	if spawn_policy == SpawnPolicy.WILDLIFE:
		var candidates := [ZombieSpawnPoint.SpawnKind.WOLF, ZombieSpawnPoint.SpawnKind.WOLF,
			ZombieSpawnPoint.SpawnKind.WOLF, ZombieSpawnPoint.SpawnKind.WOLF,
			ZombieSpawnPoint.SpawnKind.DEER, ZombieSpawnPoint.SpawnKind.RABBIT]
		return candidates[rng.randi_range(0, candidates.size() - 1)]
	return ZombieSpawnPoint.SpawnKind.UNASSIGNED
