class_name SpawnOption
extends Resource


@export var creature: CreatureResource
@export var weight := 1.0
## Below this GameConfig.level the option turns into `fallback` (null = nothing spawns this time).
@export var min_level := 0
@export var fallback: CreatureResource
