class_name EventSiteRule
extends Resource

@export var feature: WorldGrid.Feature = WorldGrid.Feature.NONE
@export var display_name: String
@export var block_types: Array[WorldGrid.BlockType] = []
@export var count_by_level: PackedInt32Array
@export var offset: Vector2

func is_valid() -> bool:
	if feature <= WorldGrid.Feature.NONE or feature > WorldGrid.Feature.BUNKER_ENTRANCE \
			or display_name.is_empty() or block_types.is_empty() or count_by_level.size() != 4 or not offset.is_finite():
		return false
	for count in count_by_level:
		if count < 0:
			return false
	for type in block_types:
		if type < WorldGrid.BlockType.EMPTY or type > WorldGrid.BlockType.GAS_STATION_V:
			return false
	return true
