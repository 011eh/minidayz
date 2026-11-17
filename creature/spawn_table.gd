class_name SpawnTable
extends Resource


@export var rules: Array[SpawnRule] = []

func find(frame: int, subtype: int) -> SpawnRule:
	for rule in rules:
		if rule.frame == frame and rule.subtype == subtype:
			return rule
	return null
