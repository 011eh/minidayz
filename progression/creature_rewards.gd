class_name CreatureRewards
extends Resource

@export var experience_by_type: Dictionary[StringName, int] = {}
@export var hit_experience_by_type: Dictionary[StringName, int] = {}

func experience_for(type: CreatureResource) -> int:
	return maxi(0, experience_by_type.get(type.id, 0)) if type != null else 0

func hit_experience_for(type: CreatureResource) -> int:
	return maxi(0, hit_experience_by_type.get(type.id, 0)) if type != null else 0
