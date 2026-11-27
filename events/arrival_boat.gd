class_name ArrivalBoat
extends Node2D

const FIRST_ARRIVAL_LEVEL := 0
const LAST_ARRIVAL_LEVEL := 2
const RECORD_FIELD_COUNT := 2

var arrival_level := FIRST_ARRIVAL_LEVEL

func setup(arrival_level: int, point: Vector2) -> void:
	self.arrival_level = clampi(arrival_level, FIRST_ARRIVAL_LEVEL, LAST_ARRIVAL_LEVEL)
	global_position = point
	$Sprite.frame = self.arrival_level

func to_dict() -> Dictionary:
	return {"level": arrival_level, "position": [global_position.x, global_position.y]}

static func valid_record(value: Dictionary) -> bool:
	return SaveRecord.json_value(value) and value.size() == RECORD_FIELD_COUNT \
		and SaveRecord.integer(value.get("level"), FIRST_ARRIVAL_LEVEL, LAST_ARRIVAL_LEVEL) \
		and SaveRecord.vector(value.get("position"))
