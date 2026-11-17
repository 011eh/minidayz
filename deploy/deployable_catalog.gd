class_name DeployableCatalog
extends Resource

@export var entries: Array[DeployableResource] = []

func matching(items: Array[Item]) -> Array[DeployableResource]:
	var result: Array[DeployableResource] = []
	for entry in entries:
		if entry != null and entry.matches(items):
			result.append(entry)
	return result

func for_key(key: StringName) -> DeployableResource:
	for entry in entries:
		if entry != null and entry.key == key:
			return entry
	return null
