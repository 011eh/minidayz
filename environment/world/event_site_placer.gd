class_name EventSitePlacer
extends RefCounted

const DEFAULT_PROFILE: EventSiteProfile = preload("res://environment/world/event_sites.tres")

static func place(grid: WorldGrid, level: int, rng: RandomNumberGenerator,
		profile: EventSiteProfile = DEFAULT_PROFILE) -> bool:
	if grid == null or rng == null or profile == null or not profile.is_valid():
		return false
	var level_index := level if level >= 0 and level < 4 else 0
	grid.clear_features()
	for rule in profile.rules:
		var candidates := grid.blocks_of(rule.block_types)
		for index in range(candidates.size() - 1, -1, -1):
			if grid.get_feature(candidates[index]) != WorldGrid.Feature.NONE:
				candidates.remove_at(index)
		var target := rule.count_by_level[level_index]
		if target > candidates.size():
			push_warning("Special location candidates exhausted: %s expected=%d available=%d" % [
				rule.display_name, target, candidates.size()])
		for index in mini(target, candidates.size()):
			var picked := rng.randi_range(0, candidates.size() - 1)
			grid.set_feature(candidates[picked], rule.feature)
			candidates.remove_at(picked)
	return true
