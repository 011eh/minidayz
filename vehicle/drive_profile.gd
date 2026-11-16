class_name DriveProfile
extends Resource

@export var max_speed := 0.0
@export var acceleration := 0.0
@export var deceleration := 0.0
@export var drift_recover_degrees := 0.0
@export var steer_degrees := 0.0

func is_valid() -> bool:
	for value in [max_speed, acceleration, deceleration, drift_recover_degrees, steer_degrees]:
		if not is_finite(value) or value < 0.0:
			return false
	return max_speed > 0.0
