class_name EventSiteProfile
extends Resource

@export var rules: Array[EventSiteRule] = []

func is_valid() -> bool:
	var used: Dictionary[WorldGrid.Feature, bool] = {}
	for rule in rules:
		if rule == null or not rule.is_valid() or used.has(rule.feature):
			return false
		used[rule.feature] = true
	return not rules.is_empty()

func rule_for(feature: WorldGrid.Feature) -> EventSiteRule:
	for rule in rules:
		if rule != null and rule.feature == feature:
			return rule
	return null
