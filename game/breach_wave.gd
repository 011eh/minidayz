@tool
class_name BreachWave
extends Resource


@export var normal_count := 0
@export var fast_count := 0
@export var army_count := 0
@export var shooter_count := 0

func total(multiplier: int) -> int:
	return maxi(0, roundi(float(normal_count + fast_count + army_count + shooter_count) * multiplier))

func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	for value in [normal_count, fast_count, army_count, shooter_count]:
		if value < 0:
			errors.append("Breach wave counts cannot be negative")
	return errors
