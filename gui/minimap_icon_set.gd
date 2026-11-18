class_name MinimapIconSet
extends Resource

enum Frame {
	FOREST = 0, ROAD_V = 1, ROAD_H = 2, CROSSROAD = 3, VILLAGE = 4,
	MILITARY_UPGRADED = 5, CITY = 6, WATER = 7, HOSPITAL = 8, FIRESTATION = 9,
	ROAD_H_DOWN = 10, ROAD_H_UP = 11, ROAD_V_LEFT = 12, ROAD_V_RIGHT = 13,
	SHELTER = 14, GAS_STATION_V = 16, GAS_STATION_H = 17,
	SHOOTING_RANGE = 26, MILITARY = 27,
}

const CELL_SIZE := 20
const ATLAS_STRIDE := 22
const ATLAS_MARGIN := 1

@export var atlas: Texture2D
@export var cells: Dictionary[StringName, Vector2i] = {}
@export var default_frames: PackedStringArray
@export var marker_textures: Dictionary[StringName, Texture2D] = {}
@export var marker_hotspots: Dictionary[StringName, Vector2] = {}

func frame_for(type: WorldGrid.BlockType, override_name: StringName = &"") -> int:
	var key := override_name if Frame.has(override_name) else StringName(default_frames[type])
	return Frame[key]

func region(frame: int) -> Rect2:
	var key := StringName(Frame.find_key(frame))
	return Rect2(Vector2(cells.get(key, cells[&"FOREST"])) * ATLAS_STRIDE + Vector2.ONE * ATLAS_MARGIN,
		Vector2.ONE * CELL_SIZE)

func is_valid() -> bool:
	if atlas == null or default_frames.size() != WorldGrid.BlockType.size():
		return false
	for name in Frame:
		if not cells.has(StringName(name)):
			return false
	for name in default_frames:
		if not Frame.has(name):
			return false
	return true
