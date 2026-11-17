@tool
class_name ZombieSpawnPoint
extends Marker2D

enum SpawnKind { CIVILIAN = 0, MILITARY = 1, UNASSIGNED = 2, WOLF = 3, DEER = 4, HORDE = 5, RABBIT = 6, EVENT_NEAR = 7, EVENT_FAR = 8, SHOOTER = 9 }
enum MilitaryVariant { STANDARD = 0, TANK_BRANCH = 1, FIXED_PATROL = 2 }
const EVENT_HORDE_VARIANT := 5

@export_range(0.0, 1.0, 0.01) var spawn_chance := 1.0
@export var frame_candidates: Array[SpawnKind] = []
@export var subtype: MilitaryVariant = MilitaryVariant.STANDARD
var frame: int = -1


func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group(&"zombie_spawn_point")


func apply_spawn_rng(rng: RandomNumberGenerator) -> void:
	if spawn_chance <= 0.0 or (spawn_chance < 1.0 and rng.randf() >= spawn_chance):
		var parent := get_parent()
		if parent != null:
			parent.remove_child(self)
		queue_free()
		return
	if not frame_candidates.is_empty():
		frame = frame_candidates[rng.randi_range(0, frame_candidates.size() - 1)]


func _get_configuration_warnings() -> PackedStringArray:
	if frame_candidates.is_empty():
		return ["缺少僵尸刷新点（`t207`）的动画帧候选。"]
	return []

func to_dict() -> Dictionary:
	return {"frame": frame, "subtype": subtype}

static func valid_record(data: Dictionary) -> bool:
	return data.size() == 2 and SaveRecord.integer(data.get("frame"), -1, SpawnKind.SHOOTER) \
		and SaveRecord.integer(data.get("subtype"), MilitaryVariant.STANDARD, EVENT_HORDE_VARIANT)

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	frame = int(data.frame)
	subtype = int(data.subtype)
	return true
