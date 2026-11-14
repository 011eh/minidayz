class_name DecorationScatterer
extends RefCounted


const DECO_TILE_PX := 30
const DECO_BLOCK_SIZE := WorldGrid.BLOCK_PX / DECO_TILE_PX
const DECO_TILES_PER_GROUND_TILE := WorldGrid.TILE_PX / DECO_TILE_PX
const DECO_ROAD_START := WorldGrid.ROAD_START_IN_BLOCK * DECO_TILES_PER_GROUND_TILE
const DECO_ROAD_END := WorldGrid.ROAD_END_IN_BLOCK * DECO_TILES_PER_GROUND_TILE
var profiles: BlockTemplateSet

var _grass_exclusions: Dictionary[Vector2i, bool] = {}


func scatter(layer: TileMapLayer, grid: WorldGrid, world_seed: int, pavement_cells: Array[Vector2i] = []) -> void:
	if profiles == null:
		push_error("DecorationScatterer 缺少模板与装饰配置")
		return
	layer.clear()
	_grass_exclusions.clear()
	for cell in pavement_cells:
		var block := Vector2i(cell / WorldGrid.BLOCK_SIZE_IN_TILE)
		if grid.get_block(block) in [WorldGrid.BlockType.SHOOTING_RANGE, WorldGrid.BlockType.GAS_STATION_H, WorldGrid.BlockType.GAS_STATION_V]:
			_grass_exclusions[cell] = true
	for y in range(WorldGrid.SIZE_IN_BLOCKS):
		for x in range(WorldGrid.SIZE_IN_BLOCKS):
			var rng := WorldGrid.rng_for(world_seed, WorldGrid.RandomStream.DECORATION, Vector2i(x, y))
			var type := grid.get_block(Vector2i(x, y))
			var origin := Vector2i(x, y) * DECO_BLOCK_SIZE
			if WorldGrid.is_road(type):
				_scatter_rects(layer, rng, origin, profiles.decoration_for(type), grass_scattering, road_grass_bands(type))
				_scatter_rects(layer, rng, origin, profiles.road_debris, road_debris_scattering, road_debris_bands(type))
			else:
				_scatter_band(layer, rng, origin, profiles.decoration_for(type), scattering_for(type),
					Rect2i(0, 0, DECO_BLOCK_SIZE, DECO_BLOCK_SIZE))


func source_for(type: WorldGrid.BlockType) -> int:
	return profiles.decoration_for(type).atlas_source_id

var grass_scattering: float:
	get: return scattering_for(WorldGrid.BlockType.EMPTY)

var road_debris_scattering: float:
	get: return profiles.road_debris.scattering

func scattering_for(type: WorldGrid.BlockType) -> float:
	return profiles.decoration_for(type).scattering

func road_grass_bands(type: WorldGrid.BlockType) -> Array[Rect2i]:
	var road_start := DECO_ROAD_START
	var road_end := DECO_ROAD_END
	var road_width := road_end - road_start
	var directions := WorldGrid.road_directions(type)
	# 保持四角、左、右、上、下的顺序，分带顺序决定随机数消费顺序。
	var bands: Array[Rect2i] = [
		Rect2i(0, 0, road_start, road_start),
		Rect2i(road_end, 0, DECO_BLOCK_SIZE - road_end, road_start),
		Rect2i(0, road_end, road_start, DECO_BLOCK_SIZE - road_end),
		Rect2i(road_end, road_end, DECO_BLOCK_SIZE - road_end, DECO_BLOCK_SIZE - road_end),
	]
	if Vector2i.LEFT not in directions:
		bands.append(Rect2i(0, road_start, road_start, road_width))
	if Vector2i.RIGHT not in directions:
		bands.append(Rect2i(road_end, road_start, DECO_BLOCK_SIZE - road_end, road_width))
	if Vector2i.UP not in directions:
		bands.append(Rect2i(road_start, 0, road_width, road_start))
	if Vector2i.DOWN not in directions:
		bands.append(Rect2i(road_start, road_end, road_width, DECO_BLOCK_SIZE - road_end))
	return bands


func road_debris_bands(type: WorldGrid.BlockType) -> Array[Rect2i]:
	var road_start := DECO_ROAD_START
	var road_end := DECO_ROAD_END
	var road_width := road_end - road_start
	var directions := WorldGrid.road_directions(type)
	var bands: Array[Rect2i] = []
	if Vector2i.LEFT in directions and Vector2i.RIGHT in directions:
		bands.append(Rect2i(0, road_start, DECO_BLOCK_SIZE, road_width))
	else:
		if Vector2i.LEFT in directions:
			bands.append(Rect2i(0, road_start, road_end, road_width))
		if Vector2i.RIGHT in directions:
			bands.append(Rect2i(road_start, road_start, DECO_BLOCK_SIZE - road_start, road_width))
	if Vector2i.UP in directions and Vector2i.DOWN in directions:
		bands.append(Rect2i(road_start, 0, road_width, DECO_BLOCK_SIZE))
	else:
		if Vector2i.UP in directions:
			bands.append(Rect2i(road_start, 0, road_width, road_end))
		if Vector2i.DOWN in directions:
			bands.append(Rect2i(road_start, road_start, road_width, DECO_BLOCK_SIZE - road_start))
	return bands


static func density_to_factor(density: float) -> float:
	return 1.0 / density - 1.0


func _scatter_rects(layer: TileMapLayer, rng: RandomNumberGenerator, origin: Vector2i,
		profile: DecorationProfile, scattering: float, bands: Array[Rect2i]) -> void:
	for band in bands:
		_scatter_band(layer, rng, origin, profile, scattering, band)


func _scatter_band(layer: TileMapLayer, rng: RandomNumberGenerator, origin: Vector2i,
		profile: DecorationProfile, scattering: float, band: Rect2i) -> void:
	if band.size.x <= 0 or band.size.y <= 0:
		return
	var density := clampf(scattering / 100.0, 0.0, 1.0)
	if density <= 0.0:
		return
	var source_id := profile.atlas_source_id
	var picker := WeightedTilePicker.new(layer.tile_set, source_id, -1, density_to_factor(density))
	for x in range(band.position.x, band.end.x):
		for y in range(band.position.y, band.end.y):
			var cell := origin + Vector2i(x, y)
			if profile.excludes_pavement and _grass_exclusions.has(Vector2i(cell / DECO_TILES_PER_GROUND_TILE)):
				continue
			var coords := picker.pick(rng)
			if coords != WeightedTilePicker.INVALID_TILE:
				layer.set_cell(cell, source_id, coords)
