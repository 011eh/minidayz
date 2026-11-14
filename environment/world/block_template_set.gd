class_name BlockTemplateSet
extends Resource


@export var pools: Dictionary[StringName, SlotPool] = {}
@export var decorations: Dictionary[StringName, DecorationProfile] = {}
@export var road_debris: DecorationProfile
@export var road_checkpoint: PackedScene


func pool_for(type: WorldGrid.BlockType) -> SlotPool:
	return pools.get(key_for(type))

func decoration_for(type: WorldGrid.BlockType) -> DecorationProfile:
	return decorations.get(key_for(type))

static func key_for(type: WorldGrid.BlockType) -> StringName:
	return StringName(WorldGrid.BlockType.find_key(type))

func validation_errors() -> PackedStringArray:
	var errors: PackedStringArray = []
	for type in WorldGrid.BlockType.values():
		var key := key_for(type)
		if not pools.has(key) or pools[key] == null:
			errors.append("缺少地块模板池：" + key)
		elif pools[key].entries.all(func(entry: PackedScene) -> bool: return entry == null):
			errors.append("地块模板池没有有效候选：" + key)
		if not decorations.has(key) or decorations[key] == null:
			errors.append("缺少地块装饰配置：" + key)
	if road_debris == null:
		errors.append("缺少道路碎屑装饰配置")
	return errors
