@tool
class_name BreachWaveTable
extends Resource

@export var waves: Array[BreachWave] = []

func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if waves.size() != 6:
		errors.append("Breach wave table requires six waves")
	for wave in waves:
		if wave == null:
			errors.append("Breach wave table contains an empty wave")
		else:
			errors.append_array(wave.validation_errors())
	return errors
