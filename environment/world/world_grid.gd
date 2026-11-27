class_name WorldGrid
extends RefCounted


enum BlockType {
	EMPTY, VILLAGE, CITY, MILITARY, HOSPITAL, FIRESTATION,
	ROAD_H, ROAD_V, ROAD_CROSS, ROAD_H_UP, ROAD_H_DOWN, ROAD_V_LEFT, ROAD_V_RIGHT,
	SECRET, WATER, MILITARY_UPGRADED, SHOOTING_RANGE, GAS_STATION_H, GAS_STATION_V,
}

enum RandomStream { TEMPLATE, DECORATION, GROUND, PAVEMENT, CHECKPOINT, EVENT_SITES }
enum Feature { NONE, HELI_WRECK, HAMMER_WRECK, BUNKER_ENTRANCE }

const SIZE_IN_BLOCKS := 16
const BLOCK_SIZE_IN_TILE := 17
const TILE_PX := 60
const BLOCK_PX := BLOCK_SIZE_IN_TILE * TILE_PX
const TOTAL_SIZE_IN_TILE := SIZE_IN_BLOCKS * BLOCK_SIZE_IN_TILE
const ROAD_WIDTH := 4
const ROAD_START_IN_BLOCK := BLOCK_SIZE_IN_TILE / 2 - 1
const ROAD_END_IN_BLOCK := ROAD_START_IN_BLOCK + ROAD_WIDTH
const LOCATION_TYPES: Array[BlockType] = [
	BlockType.VILLAGE, BlockType.CITY, BlockType.MILITARY,
	BlockType.HOSPITAL, BlockType.FIRESTATION, BlockType.MILITARY_UPGRADED,
]
const ROAD_TYPES: Array[BlockType] = [
	BlockType.ROAD_H, BlockType.ROAD_V, BlockType.ROAD_CROSS,
	BlockType.ROAD_H_UP, BlockType.ROAD_H_DOWN, BlockType.ROAD_V_LEFT, BlockType.ROAD_V_RIGHT,
	BlockType.GAS_STATION_H, BlockType.GAS_STATION_V,
]

var size_in_blocks := SIZE_IN_BLOCKS

var _blocks: Array[BlockType] = []
var _features: Array[Feature] = []


static func derived_seed(world_seed: int, stream: RandomStream, block := Vector2i.ZERO) -> int:
	if stream in [RandomStream.GROUND, RandomStream.PAVEMENT, RandomStream.CHECKPOINT, RandomStream.EVENT_SITES]:
		return hash([world_seed, stream])
	return hash([world_seed, block.x, block.y, stream])


static func rng_for(world_seed: int, stream: RandomStream, block := Vector2i.ZERO) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = derived_seed(world_seed, stream, block)
	return rng


func _init(block_count: int = SIZE_IN_BLOCKS) -> void:
	size_in_blocks = block_count
	_blocks.resize(size_in_blocks * size_in_blocks)
	_blocks.fill(BlockType.EMPTY)
	_features.resize(size_in_blocks * size_in_blocks)
	_features.fill(Feature.NONE)


func get_feature(block: Vector2i) -> Feature:
	return _features[block.y * size_in_blocks + block.x] if is_in_grid(block) else Feature.NONE


func set_feature(block: Vector2i, feature: Feature) -> void:
	if is_in_grid(block) and feature >= Feature.NONE and feature <= Feature.BUNKER_ENTRANCE:
		_features[block.y * size_in_blocks + block.x] = feature


func clear_features() -> void:
	_features.fill(Feature.NONE)


func blocks_with_feature(feature: Feature) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in size_in_blocks:
		for x in size_in_blocks:
			var block := Vector2i(x, y)
			if get_feature(block) == feature:
				result.append(block)
	return result


func feature_snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for y in size_in_blocks:
		for x in size_in_blocks:
			var block := Vector2i(x, y)
			var feature := get_feature(block)
			if feature != Feature.NONE:
				result.append({"block": block, "feature": Feature.keys()[feature]})
	return result


func get_block(block: Vector2i) -> BlockType:
	if not is_in_grid(block):
		return BlockType.EMPTY
	return _blocks[block.y * size_in_blocks + block.x]


func set_block(block: Vector2i, type: BlockType) -> void:
	if is_in_grid(block):
		_blocks[block.y * size_in_blocks + block.x] = type


func is_in_grid(block: Vector2i) -> bool:
	return block.x >= 0 and block.y >= 0 and block.x < size_in_blocks and block.y < size_in_blocks


func blocks_of(types: Array[BlockType]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(size_in_blocks):
		for x in range(size_in_blocks):
			var block := Vector2i(x, y)
			if get_block(block) in types:
				result.append(block)
	return result


static func is_location(type: BlockType) -> bool:
	return type in LOCATION_TYPES


static func is_road(type: BlockType) -> bool:
	return type in ROAD_TYPES


static func block_origin_px(block: Vector2i) -> Vector2:
	return Vector2(block) * BLOCK_PX


static func block_origin_tile(block: Vector2i) -> Vector2i:
	return block * BLOCK_SIZE_IN_TILE


static func road_directions(type: BlockType) -> Array[Vector2i]:
	match type:
		BlockType.ROAD_H, BlockType.GAS_STATION_H: return [Vector2i.LEFT, Vector2i.RIGHT]
		BlockType.ROAD_H_UP: return [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]
		BlockType.ROAD_H_DOWN: return [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]
		BlockType.ROAD_V, BlockType.GAS_STATION_V: return [Vector2i.UP, Vector2i.DOWN]
		BlockType.ROAD_V_LEFT: return [Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
		BlockType.ROAD_V_RIGHT: return [Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
		BlockType.ROAD_CROSS: return [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
		_: return []


static func road_type_for(directions: Array[Vector2i]) -> BlockType:
	var left := Vector2i.LEFT in directions
	var right := Vector2i.RIGHT in directions
	var up := Vector2i.UP in directions
	var down := Vector2i.DOWN in directions
	if left and right and up and down:
		return BlockType.ROAD_CROSS
	if left and right:
		if up:
			return BlockType.ROAD_H_UP
		if down:
			return BlockType.ROAD_H_DOWN
		return BlockType.ROAD_H
	if up and down:
		if left:
			return BlockType.ROAD_V_LEFT
		if right:
			return BlockType.ROAD_V_RIGHT
		return BlockType.ROAD_V
	return BlockType.ROAD_CROSS
