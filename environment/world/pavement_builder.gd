class_name PavementBuilder
extends RefCounted


const BLOCK_SIZE_IN_TILE := WorldGrid.BLOCK_SIZE_IN_TILE
const ROAD_WIDTH := WorldGrid.ROAD_WIDTH
const ROAD_START_IN_BLOCK := WorldGrid.ROAD_START_IN_BLOCK
const ROAD_END_IN_BLOCK := WorldGrid.ROAD_END_IN_BLOCK
const LOCATION_ARMS := {
	Vector2i.UP: Rect2i(ROAD_START_IN_BLOCK, 0, ROAD_WIDTH, ROAD_END_IN_BLOCK),
	Vector2i.DOWN: Rect2i(ROAD_START_IN_BLOCK, ROAD_START_IN_BLOCK, ROAD_WIDTH, BLOCK_SIZE_IN_TILE - ROAD_START_IN_BLOCK),
	Vector2i.LEFT: Rect2i(0, ROAD_START_IN_BLOCK, ROAD_END_IN_BLOCK, ROAD_WIDTH),
	Vector2i.RIGHT: Rect2i(ROAD_START_IN_BLOCK, ROAD_START_IN_BLOCK, BLOCK_SIZE_IN_TILE - ROAD_START_IN_BLOCK, ROAD_WIDTH),
}

var _cells: Dictionary[Vector2i, bool] = {}
var _connection_arm_cells: Dictionary[Vector2i, bool] = {}


func add_road_blocks(grid: WorldGrid) -> void:
	for block in grid.blocks_of(WorldGrid.ROAD_TYPES):
		_add_road_cells_for_type(block, grid.get_block(block))


func add_cells(block: Vector2i, local_cells: Array[Vector2i]) -> void:
	var origin := WorldGrid.block_origin_tile(block)
	for cell in local_cells:
		_cells[origin + cell] = true


func add_location_arms(grid: WorldGrid) -> void:
	for block in grid.blocks_of(WorldGrid.LOCATION_TYPES):
		for direction: Vector2i in LOCATION_ARMS:
			var neighbor := block + direction
			if not grid.is_in_grid(neighbor) or not WorldGrid.is_road(grid.get_block(neighbor)):
				continue
			_add_arm(block, direction, LOCATION_ARMS[direction])


func cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	result.assign(_cells.keys())
	return result


func connection_arm_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	result.assign(_connection_arm_cells.keys())
	return result


func _add_road_cells_for_type(block: Vector2i, type: WorldGrid.BlockType) -> void:
	var directions := WorldGrid.road_directions(type)
	var horizontal := Vector2i.LEFT in directions and Vector2i.RIGHT in directions
	var vertical := Vector2i.UP in directions and Vector2i.DOWN in directions
	if horizontal:
		_add_road_rect(block, 0, ROAD_START_IN_BLOCK, BLOCK_SIZE_IN_TILE, ROAD_END_IN_BLOCK)
	if vertical:
		_add_road_rect(block, ROAD_START_IN_BLOCK, 0, ROAD_END_IN_BLOCK, BLOCK_SIZE_IN_TILE)
	if horizontal and not vertical:
		if Vector2i.UP in directions:
			_add_road_rect(block, ROAD_START_IN_BLOCK, 0, ROAD_END_IN_BLOCK, ROAD_END_IN_BLOCK, true)
		if Vector2i.DOWN in directions:
			_add_road_rect(block, ROAD_START_IN_BLOCK, ROAD_START_IN_BLOCK, ROAD_END_IN_BLOCK, BLOCK_SIZE_IN_TILE, true)
	if vertical and not horizontal:
		if Vector2i.LEFT in directions:
			_add_road_rect(block, 0, ROAD_START_IN_BLOCK, ROAD_END_IN_BLOCK, ROAD_END_IN_BLOCK, true)
		if Vector2i.RIGHT in directions:
			_add_road_rect(block, ROAD_START_IN_BLOCK, ROAD_START_IN_BLOCK, BLOCK_SIZE_IN_TILE, ROAD_END_IN_BLOCK, true)


func _add_road_rect(block: Vector2i, x0: int, y0: int, x1: int, y1: int, connection_arm := false) -> void:
	var origin := WorldGrid.block_origin_tile(block)
	for y in range(y0, y1):
		for x in range(x0, x1):
			var cell := origin + Vector2i(x, y)
			if connection_arm and not _cells.has(cell):
				_connection_arm_cells[cell] = true
			_cells[cell] = true


func _add_arm(block: Vector2i, direction: Vector2i, arm: Rect2i) -> void:
	var origin := WorldGrid.block_origin_tile(block)
	var depth: int = arm.size.y if direction.x == 0 else arm.size.x
	for d in depth:
		var slice := _arm_slice(arm, direction, d)
		var touched := false
		for y in range(slice.position.y, slice.end.y):
			for x in range(slice.position.x, slice.end.x):
				var cell := origin + Vector2i(x, y)
				touched = touched or _cells.has(cell)
				# 接口接触到的既有足迹不是新增连接臂，保留足迹内原本允许的对象。
				if not _cells.has(cell):
					_connection_arm_cells[cell] = true
				_cells[cell] = true
		if touched:
			return


# 切片从贴着邻居的边界向地块内部推进；下、右方向从矩形远端倒数。
func _arm_slice(arm: Rect2i, direction: Vector2i, depth: int) -> Rect2i:
	if direction.y < 0:
		return Rect2i(arm.position.x, arm.position.y + depth, arm.size.x, 1)
	if direction.y > 0:
		return Rect2i(arm.position.x, arm.end.y - 1 - depth, arm.size.x, 1)
	if direction.x < 0:
		return Rect2i(arm.position.x + depth, arm.position.y, 1, arm.size.y)
	return Rect2i(arm.end.x - 1 - depth, arm.position.y, 1, arm.size.y)
