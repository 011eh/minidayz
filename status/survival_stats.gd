class_name SurvivalStats
extends Resource

const NO_BLEED_TIMEOUT := -1.0

@export_storage var health := 0.0
@export_storage var hunger := 100.0
@export_storage var thirst := 100.0
@export_storage var temperature := 100.0
@export_storage var radiation := 0.0
@export_storage var is_sick := false
@export_storage var is_bleeding := false
@export_storage var bleed_remaining := 0.0

func to_dict() -> Dictionary:
	return {"health": health, "hunger": hunger, "thirst": thirst, "temperature": temperature,
		"radiation": radiation, "is_sick": is_sick, "is_bleeding": is_bleeding, "bleed_remaining": bleed_remaining}

static func from_dict(data: Dictionary) -> SurvivalStats:
	for key in ["health", "hunger", "thirst", "temperature", "radiation"]:
		if not Item.valid_number(data.get(key), 0.0, 100.0):
			return null
	if not data.get("is_sick") is bool or not data.get("is_bleeding") is bool:
		return null
	if not Item.valid_number(data.get("bleed_remaining"), 0.0, 60.0) \
			and not (data.is_bleeding and data.get("bleed_remaining") == NO_BLEED_TIMEOUT):
		return null
	var values := SurvivalStats.new()
	for key in values.to_dict():
		values.set(key, data[key])
	return values
