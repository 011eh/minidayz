@tool
class_name BreachLocationTemplate
extends LocationTemplate

enum Layout { WILDERNESS, HORIZONTAL_ROAD, VERTICAL_ROAD, CENTER_ROAD }

const ROAD_START_TILE := 8
const ROAD_WIDTH_TILES := 2

@export var layout: Layout = Layout.WILDERNESS

func footprint_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in WorldGrid.BLOCK_SIZE_IN_TILE:
		for x in WorldGrid.BLOCK_SIZE_IN_TILE:
			var horizontal := layout in [Layout.HORIZONTAL_ROAD, Layout.CENTER_ROAD] \
				and y >= ROAD_START_TILE and y < ROAD_START_TILE + ROAD_WIDTH_TILES
			var vertical := layout in [Layout.VERTICAL_ROAD, Layout.CENTER_ROAD] \
				and x >= ROAD_START_TILE and x < ROAD_START_TILE + ROAD_WIDTH_TILES
			if horizontal or vertical:
				cells.append(Vector2i(x, y))
	return cells
