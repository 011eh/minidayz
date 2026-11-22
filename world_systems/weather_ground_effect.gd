class_name WeatherGroundEffect
extends AnimatedSprite2D

const ANIMATION_SPEED := 18.0
const RAIN_LIFETIME := 1.0
const SNOW_LIFETIME := 4.0
const TIME_EPSILON := 0.000000001
var age := 0.0
var snow := false

func setup(frames: SpriteFrames, is_snow: bool) -> void:
	sprite_frames = frames
	snow = is_snow
	modulate.a = 0.0 if snow else 1.0

func advance(seconds: float) -> bool:
	age += seconds
	frame = int(age * ANIMATION_SPEED + TIME_EPSILON) % sprite_frames.get_frame_count(animation)
	modulate.a = clampf(age / 2.0 if age <= 2.0 else (SNOW_LIFETIME - age) / 2.0, 0.0, 1.0) if snow \
		else clampf((RAIN_LIFETIME - age) / 0.5, 0.0, 1.0)
	return age + TIME_EPSILON < (SNOW_LIFETIME if snow else RAIN_LIFETIME)
