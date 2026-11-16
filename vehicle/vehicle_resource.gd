class_name VehicleResource
extends Resource

@export var key: StringName
@export var display_name: StringName
@export var max_health := 0.0
@export var max_fuel := 0.0
@export var spawn_fuel_choices: Array[float] = []
@export var spawn_damage_choices: Array[float] = []
@export var forward: DriveProfile
@export var reverse: DriveProfile
@export var stalled: DriveProfile
@export var fuel_per_second_forward := 0.0
@export var fuel_per_second_reverse := 0.0
@export var wreck_fraction := 0.0
@export var respawn_seconds := 0.0
@export var direction_texture: Texture2D
@export var direction_columns := 1
@export var direction_rows := 1
@export var direction_first_degrees := 0.0
@export var body_size := Vector2.ZERO
@export var body_offset := Vector2.ZERO
@export var engine_start: AudioStream
@export var engine_idle: AudioStream
@export var engine_stop: AudioStream

func is_valid() -> bool:
	if key == &"" or display_name == &"" or forward == null or reverse == null or stalled == null:
		return false
	if not forward.is_valid() or not reverse.is_valid() or not stalled.is_valid():
		return false
	for value in [max_health, max_fuel, respawn_seconds, fuel_per_second_forward, fuel_per_second_reverse]:
		if not is_finite(value) or value <= 0.0:
			return false
	if not is_finite(wreck_fraction) or wreck_fraction <= 0.0 or wreck_fraction >= 1.0:
		return false
	if spawn_fuel_choices.is_empty() or spawn_damage_choices.is_empty():
		return false
	for value in spawn_fuel_choices:
		if not is_finite(value) or value < 0.0 or value > max_fuel:
			return false
	for value in spawn_damage_choices:
		if not is_finite(value) or value < 0.0 or value >= max_health:
			return false
	return direction_texture != null and direction_columns > 0 and direction_rows > 0 \
		and is_finite(direction_first_degrees) and body_size.is_finite() and body_offset.is_finite() \
		and body_size.x > 0.0 and body_size.y > 0.0

func initial_values(rng: RandomNumberGenerator) -> Dictionary:
	if not is_valid() or rng == null:
		return {}
	return {
		"health": max_health - spawn_damage_choices[rng.randi_range(0, spawn_damage_choices.size() - 1)],
		"fuel": spawn_fuel_choices[rng.randi_range(0, spawn_fuel_choices.size() - 1)],
	}
