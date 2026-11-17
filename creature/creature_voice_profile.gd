class_name CreatureVoiceProfile
extends Resource

const MIN_CROWD_INTERVAL := 0.01

@export var hear_radius := 1000.0
@export var tier_thresholds := PackedInt32Array([1, 3, 6])
@export var pool_size := 12
@export var voice_caps := PackedInt32Array([12, 3, 2])
@export var group_cooldowns := PackedFloat32Array([0.15, 0.3, 0.3])
@export var volume_offsets_db := PackedFloat32Array([0.0, -2.0, -4.0])

@export_group("Crowd")
@export var crowd_groups: Array[AudioStreamRandomizer] = []
@export var crowd_polyphony := 8
@export var crowd_volume_db := -6.0
@export var crowd_silent_db := -60.0
@export var crowd_clip_volume_db := -14.0
@export var crowd_pitch := Vector2(0.94, 1.06)
@export var crowd_fade_seconds := 0.5
@export var crowd_interval := Vector2(0.16, 0.5)
@export var crowd_density_step := 0.035

func tier_for(count: int) -> int:
	for index in range(tier_thresholds.size() - 1, -1, -1):
		if count >= tier_thresholds[index]:
			return index
	return 0

func interval_for(count: int) -> float:
	if not is_finite(crowd_interval.x) or not is_finite(crowd_interval.y) or not is_finite(crowd_density_step):
		return MIN_CROWD_INTERVAL
	return maxf(MIN_CROWD_INTERVAL, maxf(crowd_interval.x,
		crowd_interval.y - max(0, count - tier_thresholds[2]) * crowd_density_step))

func has_valid_crowd_timing() -> bool:
	return is_finite(crowd_interval.x) and is_finite(crowd_interval.y) and is_finite(crowd_density_step) \
		and (crowd_interval.x >= MIN_CROWD_INTERVAL or is_equal_approx(crowd_interval.x, MIN_CROWD_INTERVAL)) \
		and crowd_interval.y >= crowd_interval.x \
		and crowd_density_step >= 0.0
