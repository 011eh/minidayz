class_name ProgressionData
extends Resource

const EXPERIENCE_BASELINE := 16

@export_storage var experience := EXPERIENCE_BASELINE
@export_storage var learned: Array[StringName] = []
@export_storage var bought_count := 0
@export_storage var passive_elapsed := 0.0
@export_storage var energy_remaining := 0.0
@export_storage var notification_shown := false

func to_dict() -> Dictionary:
	var ids: Array[String] = []
	for id in learned:
		ids.append(str(id))
	return {"experience": experience, "learned": ids, "bought_count": bought_count,
		"passive_elapsed": passive_elapsed, "energy_remaining": energy_remaining,
		"notification_shown": notification_shown}
