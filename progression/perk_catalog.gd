class_name PerkCatalog
extends Resource

@export var entries: Array[PerkResource] = []
@export var layout: Array[StringName] = []

func perk(id: StringName) -> PerkResource:
	for entry in entries:
		if entry != null and entry.id == id:
			return entry
	return null

func has(id: StringName) -> bool:
	return perk(id) != null
