class_name ItemTestCatalog
extends RefCounted

const CATEGORIES := [&"number", &"tool", &"gear", &"melee", &"knife", &"main", &"pistol"]

static func table(category: StringName) -> Dictionary[int, ItemResource]:
	var result: Dictionary[int, ItemResource] = {}
	for type in ItemDatabase.get_default().matching(category):
		result[type.id] = type
	return result
