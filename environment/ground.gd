class_name Ground
extends Node2D

@onready var ground_layer: TileMapLayer = %GroundLayer
@onready var water_layer: TileMapLayer = $WaterLayer
@onready var sand_layer: TileMapLayer = $SandLayer
@onready var decoration_layer: TileMapLayer = %DecorationLayer
@onready var locations_root: Node2D = $Locations
@onready var north_forest: MapBoundaryForest = $NorthForest
@onready var south_forest: MapBoundaryForest = $SouthForest
@onready var _grass_base_data: PackedByteArray = ground_layer.tile_map_data

@export var map_seed: int = 0
@export_range(0, 3) var level: int = 0
@export var auto_render_decoration := true
@export var fixed_layout_scene: PackedScene
var fixed_layout: Node2D

@export_group("Location Templates")
@export var templates: BlockTemplateSet

const WATER_PATTERN_ID := 1
const WATER_PATTERN_OFFSET := Vector2i(2, 2)
const GROUND_SOURCE_ID := 0
const GRASS_PATTERN_ID := 0
const GRASS_SCATTERING_FACTOR := 32.33
const PAVEMENT_TERRAIN_SET := 0
const PAVEMENT_TERRAIN := 1
const CHECKPOINT_CHANCE := 0.2
const SAND_TERRAIN_SET := 2
const WEST_SAND := Rect2(-360, -600, 420, 17520)
const EAST_SAND := Rect2(16260, -600, 1140, 17520)
const WEST_WATER := Rect2(-900, -600, 780, 17520)
const EAST_WATER := Rect2(16560, -600, 900, 17520)
const CAMERA_BOUNDS := Rect2(-795, -445, 18120, 17251)
const SAND_ATLAS_ORIGIN := Vector2i(10, 5)
const WATER_ATLAS_ORIGIN := Vector2i(10, 0)
const SURFACE_EDGE_EPSILON := 0.001
const CHECKPOINT_ROAD_TYPES: Array[WorldGrid.BlockType] = [
	WorldGrid.BlockType.ROAD_H, WorldGrid.BlockType.ROAD_H_UP, WorldGrid.BlockType.ROAD_H_DOWN,
]

var _grass_seed := -1
var _grass_rendered_data: PackedByteArray

var grid: WorldGrid
var world_seed: int
var _pavement := PavementBuilder.new()
var _decoration_scatterer := DecorationScatterer.new()

var pavement_cells: Array[Vector2i]:
	get: return _pavement.cells()

var connection_arm_cells: Array[Vector2i]:
	get: return _pavement.connection_arm_cells()

var decoration_scatterer: DecorationScatterer:
	get:
		_decoration_scatterer.profiles = templates
		return _decoration_scatterer

func placement_surface_reason(shape: Shape2D, transform: Transform2D) -> StringName:
	if shape == null or not transform.is_finite() or not WorldActionContext.is_live(ground_layer) \
			or not WorldActionContext.is_live(water_layer):
		return &"invalid_context"
	if WorldActionContext.is_live(north_forest) and WorldActionContext.is_live(south_forest):
		var local_bounds := global_transform.affine_inverse() * transform * shape.get_rect()
		if north_forest.intersects_ground_rect(local_bounds) or south_forest.intersects_ground_rect(local_bounds):
			return &"map_edge"
	if _surface_overlay(water_layer, shape, transform):
		return &"water"
	var bounds := ground_layer.global_transform.affine_inverse() * transform * shape.get_rect()
	var first := ground_layer.local_to_map(bounds.position)
	var last := ground_layer.local_to_map(bounds.end - Vector2.ONE * SURFACE_EDGE_EPSILON)
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			var cell := Vector2i(x, y)
			var tile := ground_layer.get_cell_tile_data(cell)
			if tile == null or tile.terrain_set == SAND_TERRAIN_SET:
				return &"map_edge"
	if _surface_overlay(sand_layer, shape, transform):
		return &"map_edge"
	return &""

func _surface_overlay(layer: TileMapLayer, shape: Shape2D, transform: Transform2D) -> bool:
	if not WorldActionContext.is_live(layer):
		return false
	var bounds := layer.global_transform.affine_inverse() * transform * shape.get_rect()
	var first := layer.local_to_map(bounds.position)
	var last := layer.local_to_map(bounds.end - Vector2.ONE * SURFACE_EDGE_EPSILON)
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			if layer.get_cell_source_id(Vector2i(x, y)) >= 0:
				return true
	return false

func planting_surface_reason(position: Vector2) -> StringName:
	if not position.is_finite() or not WorldActionContext.is_live(ground_layer) or not WorldActionContext.is_live(water_layer):
		return &"invalid_context"
	if WorldActionContext.is_live(north_forest) and WorldActionContext.is_live(south_forest):
		var local_position := to_local(position)
		if north_forest.contains_ground_point(local_position) or south_forest.contains_ground_point(local_position):
			return &"map_edge"
	var water_cell := water_layer.local_to_map(water_layer.to_local(position))
	if water_layer.get_cell_source_id(water_cell) >= 0:
		return &"water"
	var cell := ground_layer.local_to_map(ground_layer.to_local(position))
	var tile := ground_layer.get_cell_tile_data(cell)
	if tile == null or tile.terrain_set == SAND_TERRAIN_SET:
		return &"map_edge"
	if WorldActionContext.is_live(sand_layer):
		var sand_cell := sand_layer.local_to_map(sand_layer.to_local(position))
		if sand_layer.get_cell_source_id(sand_cell) >= 0:
			return &"map_edge"
	return &"" if tile.has_custom_data(&"tillable") and tile.get_custom_data(&"tillable") == true else &"not_soil"


func _ready() -> void:
	regenerate()


func regenerate() -> void:
	var grid_rng := RandomNumberGenerator.new()
	if map_seed != 0:
		grid_rng.seed = map_seed
	else:
		grid_rng.randomize()
	world_seed = grid_rng.seed
	print("种子：", world_seed)
	if fixed_layout_scene != null:
		if is_instance_valid(fixed_layout):
			remove_child(fixed_layout)
			fixed_layout.queue_free()
		fixed_layout = fixed_layout_scene.instantiate()
		fixed_layout.name = &"FixedLayout"
		add_child(fixed_layout)
		fixed_layout.build_ground(self)
		return
	grid = WorldGenerator.generate(level, grid_rng)
	# 草块是稀疏覆盖，重建时恢复完整草地底图并清除上次铺设的路面。
	_generate_world()


func _generate_world() -> void:
	_render_grass_base()
	_render_water()
	_render_boundary()
	_pavement = PavementBuilder.new()
	_render_locations()
	_pavement.add_road_blocks(grid)
	_pavement.add_location_arms(grid)
	var cells := pavement_cells
	if not cells.is_empty():
		# 地形连接在引擎内部消耗全局随机，只固定同步铺路期间的候选抽取。
		var resume_seed := randi()
		seed(WorldGrid.derived_seed(world_seed, WorldGrid.RandomStream.PAVEMENT))
		ground_layer.set_cells_terrain_connect(cells, PAVEMENT_TERRAIN_SET, PAVEMENT_TERRAIN, false)
		seed(resume_seed)
	_prune_connection_arm_objects()
	if auto_render_decoration:
		decoration_scatterer.scatter(decoration_layer, grid, world_seed, pavement_cells)


func _prune_connection_arm_objects() -> void:
	var arms: Dictionary[Vector2i, bool] = {}
	for cell in connection_arm_cells:
		arms[cell] = true
	for template in locations_root.get_children():
		var container := template.get_node_or_null("Slots")
		if container == null:
			continue
		for child in container.get_children():
			if not child is Node2D or child.is_queued_for_deletion():
				continue
			var cell := ground_layer.local_to_map(ground_layer.to_local(child.global_position))
			if not arms.has(cell):
				continue
			if child is Building or child.has_meta(&"scatter_building_rect"):
				push_warning("连接臂上的建筑保留，请调整模板：%s cell=%s object=%s" % [
					template.scene_file_path, cell, child.scene_file_path])
				continue
			container.remove_child(child)
			child.queue_free()


func _render_locations() -> void:
	for child in locations_root.get_children():
		locations_root.remove_child(child)
		child.queue_free()
	if templates == null:
		return
	var errors := templates.validation_errors()
	if not errors.is_empty():
		for error in errors:
			push_error(error)
		return
	var checkpoint_block := _choose_checkpoint_block()
	var selected: Dictionary[Vector2i, LocationTemplate] = {}
	var streams: Dictionary[Vector2i, RandomNumberGenerator] = {}
	for y in range(WorldGrid.SIZE_IN_BLOCKS):
		for x in range(WorldGrid.SIZE_IN_BLOCKS):
			var block := Vector2i(x, y)
			var pool := templates.pool_for(grid.get_block(block))
			if pool == null:
				continue
			var rng := WorldGrid.rng_for(world_seed, WorldGrid.RandomStream.TEMPLATE, block)
			var scene := pool.pick(rng)
			if block == checkpoint_block:
				scene = templates.road_checkpoint
			if scene == null:
				continue
			var instance := scene.instantiate()
			var template := instance as LocationTemplate
			if template == null:
				push_warning("模板根节点不是 LocationTemplate：%s" % scene.resource_path)
				instance.free()
				continue
			template.name = "Block_%d_%d" % [x, y]
			template.position = WorldGrid.block_origin_px(block)
			locations_root.add_child(template)
			selected[block] = template
			streams[block] = rng
	# 邻居的村庄、城市变体要先选定，十字营地条件才能与实际模板一致。
	for block in selected:
		var template := selected[block]
		if template is CrossroadTemplate:
			template.camp_enabled = _can_place_crossroad_camp(block, selected)
		_pavement.add_cells(block, template.footprint_cells())
		var ground_pattern := template.get_node_or_null("GroundPattern") as TileMapLayer
		if ground_pattern != null:
			ground_layer.set_pattern(WorldGrid.block_origin_tile(block) + ground_pattern.get_used_rect().position,
				ground_pattern.get_pattern(ground_pattern.get_used_cells()))
			template.remove_child(ground_pattern)
			ground_pattern.queue_free()
		template.build(streams[block])


func _choose_checkpoint_block() -> Vector2i:
	if templates.road_checkpoint != null:
		var rng := WorldGrid.rng_for(world_seed, WorldGrid.RandomStream.CHECKPOINT)
		for block in grid.blocks_of(CHECKPOINT_ROAD_TYPES):
			if rng.randf() < CHECKPOINT_CHANCE:
				return block
	return Vector2i(-1, -1)


func _can_place_crossroad_camp(block: Vector2i, selected: Dictionary[Vector2i, LocationTemplate]) -> bool:
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var neighbor: Vector2i = block + direction
		var type := grid.get_block(neighbor)
		if type in [WorldGrid.BlockType.GAS_STATION_H, WorldGrid.BlockType.GAS_STATION_V]:
			return false
		if WorldGrid.is_road(type):
			continue
		if not WorldGrid.is_location(type) or not selected.has(neighbor) or not selected[neighbor].crossroad_camp_neighbor:
			return false
	return true


func _render_grass_base() -> void:
	if _grass_seed == world_seed and not _grass_rendered_data.is_empty():
		ground_layer.tile_map_data = _grass_rendered_data
		return
	ground_layer.tile_map_data = _grass_base_data
	var rng := WorldGrid.rng_for(world_seed, WorldGrid.RandomStream.GROUND)
	var picker := WeightedTilePicker.new(ground_layer.tile_set, GROUND_SOURCE_ID,
		GRASS_PATTERN_ID, GRASS_SCATTERING_FACTOR)
	for x in range(WorldGrid.TOTAL_SIZE_IN_TILE):
		for y in range(WorldGrid.TOTAL_SIZE_IN_TILE):
			var tile := picker.pick(rng)
			if tile != WeightedTilePicker.INVALID_TILE:
				ground_layer.set_cell(Vector2i(x, y), GROUND_SOURCE_ID, tile)

	_grass_seed = world_seed
	_grass_rendered_data = ground_layer.tile_map_data


func _render_water() -> void:
	water_layer.clear()
	var tile_set: TileSet = water_layer.tile_set
	if tile_set == null or WATER_PATTERN_ID >= tile_set.get_patterns_count():
		return
	var pattern := tile_set.get_pattern(WATER_PATTERN_ID)
	for block in grid.blocks_of([WorldGrid.BlockType.WATER]):
		water_layer.set_pattern(WorldGrid.block_origin_tile(block) + WATER_PATTERN_OFFSET, pattern)


func boundary_bounds() -> Rect2:
	return global_transform * CAMERA_BOUNDS


func _render_boundary() -> void:
	var backdrop := $BoundaryGroundLayer as TileMapLayer
	backdrop.clear()
	for x in range(-15, 291):
		for y in range(-10, 282):
			if x < 0 or x >= WorldGrid.TOTAL_SIZE_IN_TILE or y < 0 or y >= WorldGrid.TOTAL_SIZE_IN_TILE:
				backdrop.set_cell(Vector2i(x, y), GROUND_SOURCE_ID, Vector2i(5, 0))
	sand_layer.clear()
	_fill_boundary(sand_layer, WEST_SAND, SAND_ATLAS_ORIGIN, false)
	_fill_boundary(sand_layer, EAST_SAND, SAND_ATLAS_ORIGIN, true)
	_fill_boundary(water_layer, WEST_WATER, WATER_ATLAS_ORIGIN, false)
	_fill_boundary(water_layer, EAST_WATER, WATER_ATLAS_ORIGIN, true)


func _fill_boundary(layer: TileMapLayer, bounds: Rect2, atlas_origin: Vector2i, east: bool) -> void:
	var tile_size := Vector2(layer.tile_set.tile_size)
	var first := Vector2i((bounds.position / tile_size).floor())
	var end := Vector2i((bounds.end / tile_size).ceil())
	for x in range(first.x, end.x):
		var atlas_column := 1
		if east and x == first.x:
			atlas_column = 0
		elif not east and x == end.x - 1:
			atlas_column = 2
		for y in range(first.y, end.y):
			layer.set_cell(Vector2i(x, y), GROUND_SOURCE_ID, atlas_origin + Vector2i(atlas_column, 1))
