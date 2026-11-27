class_name MapBoundaryForest
extends TileMapLayer

const TILE_PIXELS := 150
const COLUMN_COUNT := 112
const FILL_ROW := 1
const CROWN_ROW := 0
const TRUNK_ROW := 2

@export var size := Vector2(16802, 459)
@export var faces_south := true


func _ready() -> void:
	var first_row := -1 if faces_south else 0
	var last_row := 3 if faces_south else 5
	for y in range(first_row, last_row):
		var atlas_y := FILL_ROW
		if faces_south and y == last_row - 1:
			atlas_y = TRUNK_ROW
		elif not faces_south and y == first_row:
			atlas_y = CROWN_ROW
		for x in range(COLUMN_COUNT):
			var atlas_x := 1
			if x == 0:
				atlas_x = 0
			elif x == COLUMN_COUNT - 1:
				atlas_x = 2
			set_cell(Vector2i(x, y), 0, Vector2i(atlas_x, atlas_y))


func bounds_in_ground() -> Rect2:
	return transform * Rect2(Vector2.ZERO, size)


func contains_ground_point(point: Vector2) -> bool:
	var local_point := transform.affine_inverse() * point
	var cell := local_to_map(local_point)
	var tile := get_cell_tile_data(cell)
	if tile == null:
		return false
	var offset := map_to_local(cell)
	for index in range(tile.get_collision_polygons_count(0)):
		if Geometry2D.is_point_in_polygon(local_point - offset, tile.get_collision_polygon_points(0, index)):
			return true
	return false


func intersects_ground_rect(bounds: Rect2) -> bool:
	var local_bounds := transform.affine_inverse() * bounds
	var corners := PackedVector2Array([local_bounds.position,
		Vector2(local_bounds.end.x, local_bounds.position.y), local_bounds.end,
		Vector2(local_bounds.position.x, local_bounds.end.y)])
	var first := local_to_map(local_bounds.position)
	var last := local_to_map(local_bounds.end)
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			var cell := Vector2i(x, y)
			var tile := get_cell_tile_data(cell)
			if tile == null:
				continue
			for index in range(tile.get_collision_polygons_count(0)):
				var polygon := tile.get_collision_polygon_points(0, index)
				for vertex in range(polygon.size()):
					polygon[vertex] += map_to_local(cell)
				if not Geometry2D.intersect_polygons(corners, polygon).is_empty():
					return true
	return false
