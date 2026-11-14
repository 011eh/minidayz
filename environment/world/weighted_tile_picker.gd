class_name WeightedTilePicker
extends RefCounted


const INVALID_TILE := Vector2i(-1, -1)

var _coords: Array[Vector2i] = []
var _cumulative: Array[float] = []
var _sum := 0.0
var _scattering_factor: float


func _init(tile_set: TileSet, source_id: int, pattern_id: int, scattering_factor: float) -> void:
	_scattering_factor = scattering_factor
	if tile_set == null or not tile_set.has_source(source_id):
		return
	var source := tile_set.get_source(source_id) as TileSetAtlasSource
	if source == null:
		return
	if pattern_id >= 0 and pattern_id < tile_set.get_patterns_count():
		var pattern := tile_set.get_pattern(pattern_id)
		for cell in pattern.get_used_cells():
			if pattern.get_cell_source_id(cell) != source_id:
				continue
			_add_tile(source, pattern.get_cell_atlas_coords(cell))
	else:
		for i in range(source.get_tiles_count()):
			_add_tile(source, source.get_tile_id(i))


func _add_tile(source: TileSetAtlasSource, coords: Vector2i) -> void:
	_sum += source.get_tile_data(coords, 0).probability
	_coords.append(coords)
	_cumulative.append(_sum)


func pick(rng: RandomNumberGenerator) -> Vector2i:
	if _coords.is_empty() or _sum <= 0.0:
		return INVALID_TILE
	var value := rng.randf_range(0, _sum + _sum * _scattering_factor)
	for i in _coords.size():
		if _cumulative[i] >= value:
			return _coords[i]
	return INVALID_TILE
