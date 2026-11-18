class_name DaylightClock
extends GameClock

const NOON_HOUR := 12

func _ready() -> void:
	set_physics_process(false)

func is_night() -> bool:
	return false

func hour() -> int:
	return NOON_HOUR

func minute() -> int:
	return 0
