class_name WorldGenerator
extends RefCounted


const LEVEL_PROFILES = [
	preload("res://environment/world/levels/level_0.tres"),
	preload("res://environment/world/levels/level_1.tres"),
	preload("res://environment/world/levels/level_2.tres"),
	preload("res://environment/world/levels/level_3.tres"),
]
const WATER_CHANCE_DENOMINATOR := 9

var _grid: WorldGrid
var _rng: RandomNumberGenerator


static func generate(level: int, rng: RandomNumberGenerator) -> WorldGrid:
	# 隐式自身构造避免显式类引用使世界脚本在退出时滞留。
	var generator := new()
	generator._grid = WorldGrid.new()
	generator._rng = rng
	var profile: LevelProfile = profile_for(level)
	generator._place_type(WorldGrid.BlockType.VILLAGE, profile.village_count)
	generator._place_type(WorldGrid.BlockType.MILITARY, profile.military_count)
	generator._place_type(WorldGrid.BlockType.CITY, profile.city_count)
	generator._place_type(WorldGrid.BlockType.HOSPITAL, profile.hospital_count)
	generator._place_type(WorldGrid.BlockType.FIRESTATION, profile.firestation_count)
	generator._generate_roads()
	generator._generate_water_blocks()
	generator._generate_secret_place(profile.secret_count)
	generator._upgrade_military(level)
	generator._place_shooting_range(level)
	generator._place_gas_stations(profile.gas_station_total)
	EventSitePlacer.place(generator._grid, level, WorldGrid.rng_for(rng.seed, WorldGrid.RandomStream.EVENT_SITES))
	return generator._grid


func _place_gas_stations(count: int) -> void:
	var candidates := _grid.blocks_of([WorldGrid.BlockType.ROAD_H, WorldGrid.BlockType.ROAD_V])
	for index in range(mini(count, candidates.size())):
		var picked := _rng.randi_range(0, candidates.size() - 1)
		var block := candidates[picked]
		var type := WorldGrid.BlockType.GAS_STATION_H if _grid.get_block(block) == WorldGrid.BlockType.ROAD_H else WorldGrid.BlockType.GAS_STATION_V
		_grid.set_block(block, type)
		candidates.remove_at(picked)


func _place_shooting_range(level: int) -> void:
	if level < 1:
		return
	var candidates := _grid.blocks_of([WorldGrid.BlockType.EMPTY, WorldGrid.BlockType.WATER])
	if not candidates.is_empty():
		_grid.set_block(candidates[_rng.randi_range(0, candidates.size() - 1)], WorldGrid.BlockType.SHOOTING_RANGE)


func _upgrade_military(level: int) -> void:
	var candidates := _grid.blocks_of([WorldGrid.BlockType.MILITARY])
	for index in range(mini(level, candidates.size())):
		var picked := _rng.randi_range(0, candidates.size() - 1)
		_grid.set_block(candidates[picked], WorldGrid.BlockType.MILITARY_UPGRADED)
		candidates.remove_at(picked)


func _place_type(type: WorldGrid.BlockType, count: int) -> void:
	var placed := 0
	var attempts := 0
	var max_attempts := count * 500 + 1000
	while placed < count and attempts < max_attempts:
		attempts += 1
		var block := Vector2i(
			_rng.randi_range(0, WorldGrid.SIZE_IN_BLOCKS - 1),
			_rng.randi_range(0, WorldGrid.SIZE_IN_BLOCKS - 1)
		)
		if _is_neighborhood_clear(block):
			_grid.set_block(block, type)
			placed += 1
	if placed < count:
		push_warning("地点落子未放满：%s 目标 %d 实放 %d" % [WorldGrid.BlockType.keys()[type], count, placed])


func _is_neighborhood_clear(center: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if _grid.get_block(center + Vector2i(dx, dy)) != WorldGrid.BlockType.EMPTY:
				return false
	return true


func _generate_roads() -> void:
	for y in range(WorldGrid.SIZE_IN_BLOCKS):
		var pair := _first_two_connectable(Vector2i(0, y), Vector2i.RIGHT)
		if pair.x == -1 or pair.y == -1:
			continue
		for x in range(pair.x + 1, pair.y):
			var block := Vector2i(x, y)
			if _grid.get_block(block) == WorldGrid.BlockType.EMPTY:
				_grid.set_block(block, WorldGrid.BlockType.ROAD_H)

	for x in range(WorldGrid.SIZE_IN_BLOCKS):
		var pair := _first_two_connectable(Vector2i(x, 0), Vector2i.DOWN)
		if pair.x == -1 or pair.y == -1:
			continue
		for y in range(pair.x + 1, pair.y):
			var block := Vector2i(x, y)
			var type := _grid.get_block(block)
			if type == WorldGrid.BlockType.ROAD_H:
				_grid.set_block(block, WorldGrid.BlockType.ROAD_CROSS)
			elif type == WorldGrid.BlockType.EMPTY:
				_grid.set_block(block, WorldGrid.BlockType.ROAD_V)

	_normalize_road_junction_types()


func _first_two_connectable(origin: Vector2i, direction: Vector2i) -> Vector2i:
	var first := -1
	var second := -1
	for offset in range(WorldGrid.SIZE_IN_BLOCKS):
		if WorldGrid.is_location(_grid.get_block(origin + direction * offset)):
			if first == -1:
				first = offset
			elif second == -1:
				second = offset
				break
	return Vector2i(first, second)


func _normalize_road_junction_types() -> void:
	for block in _grid.blocks_of(WorldGrid.ROAD_TYPES):
		var directions := WorldGrid.road_directions(_grid.get_block(block))
		for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if WorldGrid.is_location(_grid.get_block(block + direction)) and direction not in directions:
				directions.append(direction)
		_grid.set_block(block, WorldGrid.road_type_for(directions))


func _generate_water_blocks() -> void:
	for block in _grid.blocks_of([WorldGrid.BlockType.EMPTY]):
		if _rng.randi_range(1, WATER_CHANCE_DENOMINATOR) == 1:
			_grid.set_block(block, WorldGrid.BlockType.WATER)


func _generate_secret_place(count: int) -> void:
	for _i in range(count):
		var candidates: Array[Vector2i] = []
		for y in range(1, WorldGrid.SIZE_IN_BLOCKS - 1):
			for x in range(1, WorldGrid.SIZE_IN_BLOCKS - 1):
				var center := Vector2i(x, y)
				if _is_neighborhood_clear(center):
					candidates.append(center)
		if candidates.is_empty():
			break
		var pick := candidates[_rng.randi_range(0, candidates.size() - 1)]
		_grid.set_block(pick, WorldGrid.BlockType.SECRET)

static func profile_for(level: int) -> LevelProfile:
	return LEVEL_PROFILES[level] if level >= 0 and level < LEVEL_PROFILES.size() else LEVEL_PROFILES[0]
