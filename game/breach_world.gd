class_name BreachWorld
extends Node2D

const GRID_SIZE := 3
const TILE_PX := 60
const BLOCK_TILES := 17
const BLOCK_PX := TILE_PX * BLOCK_TILES
const MAP_SIZE := Vector2(BLOCK_PX * GRID_SIZE, BLOCK_PX * GRID_SIZE)
const WILDERNESS_TYPE := 0 # Wilderness location type.
const CENTER_TYPE := 99 # Breach center location type.
const NORTH_SOUTH_TYPE := 101 # Breach vertical road location type.
const EAST_WEST_TYPE := 100 # Breach horizontal road location type.
const CENTER_POSITION := Vector2(BLOCK_PX * 1.5, BLOCK_PX * 1.5)
const PLAYER_SPAWN_OFFSET := Vector2(-23, -21)
const SUPPLY_DROP_OFFSET := Vector2(69, 0)
const WEAPON_DROP_OFFSET := Vector2(-80, 0)
const NORTH_SPAWN_OFFSET := Vector2(9, -941)
const WEST_SPAWN_OFFSET := Vector2(-1016, 0)
const SOUTH_SPAWN_OFFSET := Vector2(10, 887)
const EAST_SPAWN_OFFSET := Vector2(898, 0)
const TD_ZONE_GROUP := &"td_zone"
const CELL_FILL := Color(0.12, 0.18, 0.14, 0.0)
const WILDERNESS_TEMPLATE := preload("res://game/breach_location_wilderness.tscn")
const CENTER_TEMPLATE := preload("res://game/breach_location_center.tscn")
const NORTH_SOUTH_TEMPLATE := preload("res://game/breach_location_vertical.tscn")
const EAST_WEST_TEMPLATE := preload("res://game/breach_location_horizontal.tscn")
const BOUNDARY_THICKNESS := 60.0
const CELL_BORDER := Color(0.72, 0.84, 0.62, 0.55)
const SPAWN_MARKER := Color(0.82, 0.28, 0.22, 0.85)
const MAP_BORDER_WIDTH := 5.0
const CELL_BORDER_WIDTH := 2.0
const SPAWN_MARKER_RADIUS := 16.0

var td_zone := Rect2(Vector2.ZERO, MAP_SIZE)
var location_types: Array[int] = []
var spawn_positions: Array[Vector2] = []
var button_position := CENTER_POSITION
@export var debug_draw_layout := false:
	set(value):
		debug_draw_layout = value
		queue_redraw()
@onready var wave_button: BreachWaveButton = $WaveButton

func _ready() -> void:
	z_index = -1
	add_to_group(TD_ZONE_GROUP)
	build()

func build() -> void:
	location_types.clear()
	spawn_positions.clear()
	for y in GRID_SIZE:
		for x in GRID_SIZE:
			var kind := WILDERNESS_TYPE
			if x == 1:
				kind = CENTER_TYPE if y == 1 else NORTH_SOUTH_TYPE
			elif y == 1:
				kind = EAST_WEST_TYPE
			location_types.append(kind)
	spawn_positions = [CENTER_POSITION + NORTH_SPAWN_OFFSET, CENTER_POSITION + WEST_SPAWN_OFFSET,
		CENTER_POSITION + SOUTH_SPAWN_OFFSET, CENTER_POSITION + EAST_SPAWN_OFFSET]
	if not has_node("Boundary"):
		_build_boundary()
	queue_redraw()

func build_ground(ground: Ground) -> void:
	ground.grid = WorldGrid.new(GRID_SIZE)
	ground._render_grass_base()
	ground.water_layer.clear()
	ground.sand_layer.clear()
	ground.decoration_layer.clear()
	for cell in ground.ground_layer.get_used_cells():
		if cell.x < 0 or cell.y < 0 or cell.x >= GRID_SIZE * BLOCK_TILES or cell.y >= GRID_SIZE * BLOCK_TILES:
			ground.ground_layer.erase_cell(cell)
	for child in ground.locations_root.get_children():
		ground.locations_root.remove_child(child)
		child.queue_free()
	ground._pavement = PavementBuilder.new()
	for y in GRID_SIZE:
		for x in GRID_SIZE:
			var block := Vector2i(x, y)
			var kind := location_types[y * GRID_SIZE + x]
			var scene: PackedScene = WILDERNESS_TEMPLATE
			match kind:
				CENTER_TYPE:
					scene = CENTER_TEMPLATE
					ground.grid.set_block(block, WorldGrid.BlockType.ROAD_CROSS)
				NORTH_SOUTH_TYPE:
					scene = NORTH_SOUTH_TEMPLATE
					ground.grid.set_block(block, WorldGrid.BlockType.ROAD_V)
				EAST_WEST_TYPE:
					scene = EAST_WEST_TEMPLATE
					ground.grid.set_block(block, WorldGrid.BlockType.ROAD_H)
			var template := scene.instantiate() as LocationTemplate
			template.name = "Block_%d_%d" % [x, y]
			template.position = WorldGrid.block_origin_px(block)
			ground.locations_root.add_child(template)
			ground._pavement.add_cells(block, template.footprint_cells())
			template.build(WorldGrid.rng_for(ground.world_seed, WorldGrid.RandomStream.TEMPLATE, block))
	var resume_seed := randi()
	seed(WorldGrid.derived_seed(ground.world_seed, WorldGrid.RandomStream.PAVEMENT))
	ground.ground_layer.set_cells_terrain_connect(ground.pavement_cells, Ground.PAVEMENT_TERRAIN_SET, Ground.PAVEMENT_TERRAIN, false)
	seed(resume_seed)
	if ground.auto_render_decoration:
		_scatter_wilderness_decoration(ground)

func _scatter_wilderness_decoration(ground: Ground) -> void:
	var profile := ground.templates.decoration_for(WorldGrid.BlockType.EMPTY)
	var picker := WeightedTilePicker.new(ground.decoration_layer.tile_set, profile.atlas_source_id, -1,
		DecorationScatterer.density_to_factor(profile.scattering / 100.0))
	for block in ground.grid.blocks_of([WorldGrid.BlockType.EMPTY]):
		var rng := WorldGrid.rng_for(ground.world_seed, WorldGrid.RandomStream.DECORATION, block)
		var origin := block * DecorationScatterer.DECO_BLOCK_SIZE
		for x in DecorationScatterer.DECO_BLOCK_SIZE:
			for y in DecorationScatterer.DECO_BLOCK_SIZE:
				var coordinates := picker.pick(rng)
				if coordinates != WeightedTilePicker.INVALID_TILE:
					ground.decoration_layer.set_cell(origin + Vector2i(x, y), profile.atlas_source_id, coordinates)

func _build_boundary() -> void:
	var body := StaticBody2D.new()
	body.name = &"Boundary"
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	add_child(body)
	var rectangles: Array[Rect2] = [
		Rect2(-BOUNDARY_THICKNESS, -BOUNDARY_THICKNESS, MAP_SIZE.x + 2.0 * BOUNDARY_THICKNESS, BOUNDARY_THICKNESS),
		Rect2(-BOUNDARY_THICKNESS, MAP_SIZE.y, MAP_SIZE.x + 2.0 * BOUNDARY_THICKNESS, BOUNDARY_THICKNESS),
		Rect2(-BOUNDARY_THICKNESS, 0.0, BOUNDARY_THICKNESS, MAP_SIZE.y),
		Rect2(MAP_SIZE.x, 0.0, BOUNDARY_THICKNESS, MAP_SIZE.y),
	]
	for index in rectangles.size():
		var rectangle := rectangles[index]
		var collision := CollisionShape2D.new()
		collision.name = "Edge%d" % index
		var shape := RectangleShape2D.new()
		shape.size = rectangle.size
		collision.shape = shape
		collision.position = rectangle.get_center()
		body.add_child(collision)

func _draw() -> void:
	if not debug_draw_layout:
		return
	for y in GRID_SIZE:
		for x in GRID_SIZE:
			var cell := Rect2(Vector2(x * BLOCK_PX, y * BLOCK_PX), Vector2(BLOCK_PX, BLOCK_PX))
			draw_rect(cell, CELL_FILL, true)
			draw_rect(cell, CELL_BORDER, false, CELL_BORDER_WIDTH)
	draw_rect(Rect2(Vector2.ZERO, MAP_SIZE), CELL_BORDER, false, MAP_BORDER_WIDTH)
	for spawn in spawn_positions:
		draw_circle(spawn, SPAWN_MARKER_RADIUS, Color(0.18, 0.03, 0.02, 0.6))
		draw_arc(spawn, SPAWN_MARKER_RADIUS, 0.0, TAU, 20, SPAWN_MARKER, CELL_BORDER_WIDTH)

func contains_position(value: Vector2) -> bool:
	return value.is_finite() and td_zone.has_point(to_local(value))

func center_global() -> Vector2:
	return to_global(CENTER_POSITION)

func player_spawn_global() -> Vector2:
	return to_global(CENTER_POSITION + PLAYER_SPAWN_OFFSET)

func spawn_positions_global() -> Array[Vector2]:
	var result: Array[Vector2] = []
	for position in spawn_positions:
		result.append(to_global(position))
	return result

func to_dict() -> Dictionary:
	return {"zone": [td_zone.position.x, td_zone.position.y, td_zone.size.x, td_zone.size.y]}

static func valid_record(data: Dictionary) -> bool:
	if data.size() != 1 or not data.get("zone") is Array or data.zone.size() != 4:
		return false
	for value in data.zone:
		if not SaveRecord.number(value, 0.0, MAP_SIZE.x):
			return false
	return data.zone[0] == 0.0 and data.zone[1] == 0.0 \
		and data.zone[2] == MAP_SIZE.x and data.zone[3] == MAP_SIZE.y
