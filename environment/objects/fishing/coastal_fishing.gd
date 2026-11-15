class_name CoastalFishing
extends Node2D

signal restore_finished(succeeded: bool)

const NEST_SCENE := preload("res://environment/objects/fishing/fish_nest.tscn")
const CATCH_TABLE := preload("res://environment/objects/fishing/coast_catch.tres")
const REBUILD_SECONDS := 20.0
const EDGE_DISTANCE := 1000.0
const Y_OFFSETS := [-100.0, 0.0, 100.0]
const MAP_PIXELS := float(WorldGrid.SIZE_IN_BLOCKS * WorldGrid.BLOCK_PX)
const SHORE_HALF_TILE := WorldGrid.TILE_PX * 0.5

var service: LootProvider
var ground: Node2D
var sand_layer: TileMapLayer
var rng := RandomNumberGenerator.new()
var nests: Array[FishNest] = []
var remaining := REBUILD_SECONDS
var _world: Node
var _source_rng: RandomNumberGenerator
var _seed := 0
var _pending_restore: Dictionary = {}
var _restore_status: StringName = &"none"
var restore_status: StringName:
	get: return _restore_status

static func for_context(context: Node) -> CoastalFishing:
	if not WorldActionContext.is_live(context):
		return null
	var provider := LootProvider.service_for(context)
	if not FishNest._live(provider) or not FishNest._live(provider.world_root) \
			or not provider.world_root.is_ancestor_of(provider) \
			or (context != provider.world_root and not provider.world_root.is_ancestor_of(context)):
		return null
	for child in provider.get_children():
		if child is CoastalFishing and FishNest._live(child):
			return child
	var surface := provider.world_root.get_node_or_null(^"Ground/SandLayer") as TileMapLayer
	if surface == null or surface.tile_set == null:
		return null
	var fishing := CoastalFishing.new()
	fishing.name = "CoastalFishing"
	fishing.service = provider
	provider.add_child(fishing)
	return fishing

func _ready() -> void:
	_sync_binding()

func _physics_process(delta: float) -> void:
	tick(delta)

func _sync_binding() -> bool:
	if not FishNest._live(service) or not FishNest._live(service.world_root):
		_clear_nests()
		_world = null
		return false
	var surface := service.world_root.get_node_or_null(^"Ground/SandLayer") as TileMapLayer
	var source := service.get("rng") as RandomNumberGenerator
	if not FishNest._live(surface) or surface.tile_set == null or source == null \
			or not service.world_root.is_ancestor_of(service):
		_clear_nests()
		_world = null
		return false
	if service.world_root != _world or source != _source_rng or source.seed != _seed or surface != sand_layer:
		_clear_nests()
		_world = service.world_root
		_source_rng = source
		_seed = source.seed
		ground = surface.get_parent() as Node2D
		sand_layer = surface
		rng.seed = hash([_seed, "coastal_fish"])
		remaining = REBUILD_SECONDS
		if not _pending_restore.is_empty():
			_finish_pending_restore()
	return ground != null

func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or not FishNest._live(self) or not can_process() or not _sync_binding():
		return
	var actors := _players()
	if not _world.can_process() or not sand_layer.can_process() or not service.can_process() or actors.is_empty():
		return
	remaining -= delta
	while remaining <= 0.0:
		remaining += REBUILD_SECONDS
		_rebuild(actors)

func _players() -> Array[Node2D]:
	var result: Array[Node2D] = []
	var actors: Variant = service.get("players")
	if not actors is Array:
		return result
	for actor in actors:
		if is_instance_valid(actor) and actor is Node2D and FishNest._live(actor) and actor.can_process() \
				and WorldActionContext.belongs_to(self, actor) and LootProvider.service_for(actor) == service:
			var status := actor.get("status") as PlayerStatus
			if status != null and status.health > 0.0:
				result.append(actor)
	return result

func _rebuild(actors: Array[Node2D]) -> void:
	_clear_nests()
	for east in [false, true]:
		var nearest: Node2D
		var distance := EDGE_DISTANCE
		for actor in actors:
			var point := ground.to_local(actor.global_position)
			if point.x < 0.0 or point.x >= MAP_PIXELS or point.y < 0.0 or point.y >= MAP_PIXELS:
				continue
			var edge_distance := MAP_PIXELS - point.x if east else point.x
			if edge_distance < distance:
				distance = edge_distance
				nearest = actor
		if nearest == null:
			continue
		var half_tile := Vector2(sand_layer.tile_set.tile_size) * 0.5
		var point := ground.to_local(nearest.global_position)
		point.x = MAP_PIXELS - half_tile.x if east else half_tile.x
		point.y = clampf(point.y + Y_OFFSETS[rng.randi_range(0, Y_OFFSETS.size() - 1)], half_tile.y, MAP_PIXELS - half_tile.y)
		if _on_sand(point):
			_spawn_nest(point)

func _on_sand(map_position: Vector2) -> bool:
	var cell := sand_layer.local_to_map(sand_layer.to_local(ground.to_global(map_position)))
	return sand_layer.get_cell_tile_data(cell) != null

func _spawn_nest(map_position: Vector2, present := true) -> void:
	var nest := NEST_SCENE.instantiate() as FishNest
	nest.kind = FishNest.Kind.COAST
	nest.catch_table = CATCH_TABLE
	nest.present = present
	add_child(nest)
	nest.global_position = ground.to_global(map_position)
	nests.append(nest)

func _clear_nests() -> void:
	for nest in nests:
		if is_instance_valid(nest) and nest.get_parent() == self:
			# Leaving the tree cancels a reserved fishing action before a replacement can be used.
			remove_child(nest)
			nest.queue_free()
	nests.clear()

func to_dict() -> Dictionary:
	if not is_inside_tree() and not _pending_restore.is_empty():
		return _pending_restore.duplicate(true)
	var records: Array[Dictionary] = []
	for nest in nests:
		if is_instance_valid(nest) and not nest.is_queued_for_deletion() and nest.get_parent() == self and is_instance_valid(ground):
			var point := ground.to_local(nest.global_position)
			records.append({"position": [point.x, point.y], "present": nest.present})
	return {"remaining": remaining, "rng_seed": str(rng.seed), "rng_state": str(rng.state), "nests": records}

static func valid_record(data: Dictionary) -> bool:
	if not Item.valid_number(data.get("remaining"), 0.0, REBUILD_SECONDS) \
			or not SaveRecord.integer_text(data.get("rng_seed")) or not SaveRecord.integer_text(data.get("rng_state")) \
			or not data.get("nests") is Array or data.nests.size() > 2:
		return false
	var sides: Array[bool] = []
	for record in data.nests:
		if not record is Dictionary or not record.get("present") is bool \
				or not record.get("position") is Array or record.position.size() != 2 \
				or not Item.valid_number(record.position[0], 0.0, MAP_PIXELS) \
				or not Item.valid_number(record.position[1], 0.0, MAP_PIXELS):
			return false
		var east: bool = record.position[0] > MAP_PIXELS * 0.5
		var shore_x := MAP_PIXELS - SHORE_HALF_TILE if east else SHORE_HALF_TILE
		if sides.has(east) or not is_equal_approx(float(record.position[0]), shore_x) \
				or record.position[1] < SHORE_HALF_TILE or record.position[1] > MAP_PIXELS - SHORE_HALF_TILE:
			return false
		sides.append(east)
	return true

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	for nest in nests:
		if is_instance_valid(nest) and nest.in_use():
			return false
	if not is_inside_tree():
		_pending_restore = data.duplicate(true)
		_restore_status = &"pending"
		return true
	if not _sync_binding():
		return false
	if not _restore_applicable(data):
		return false
	_pending_restore = {}
	_apply_restore(data)
	_restore_status = &"applied"
	restore_finished.emit(true)
	return true

static func can_restore_on_surface(data: Dictionary, surface: TileMapLayer) -> bool:
	if not valid_record(data) or not WorldActionContext.is_live(surface) or surface.tile_set == null:
		return false
	var map := surface.get_parent() as Node2D
	if not WorldActionContext.is_live(map):
		return false
	for record in data.nests:
		var point := map.to_global(Vector2(record.position[0], record.position[1]))
		if surface.get_cell_tile_data(surface.local_to_map(surface.to_local(point))) == null:
			return false
	return true

func pending_restore_data() -> Dictionary:
	return _pending_restore.duplicate(true)

func retry_pending_restore() -> bool:
	if _pending_restore.is_empty() or not is_inside_tree() or not _sync_binding():
		return false
	return _restore_status == &"applied" if _pending_restore.is_empty() else _finish_pending_restore()

func _restore_applicable(data: Dictionary) -> bool:
	for nest in nests:
		if is_instance_valid(nest) and nest.in_use():
			return false
	for record in data.nests:
		if not _on_sand(Vector2(record.position[0], record.position[1])):
			return false
	return true

func _finish_pending_restore() -> bool:
	if not _restore_applicable(_pending_restore):
		_restore_status = &"failed"
		restore_finished.emit(false)
		return false
	var saved := _pending_restore
	_pending_restore = {}
	_apply_restore(saved)
	_restore_status = &"applied"
	restore_finished.emit(true)
	return true

func _apply_restore(data: Dictionary) -> void:
	_clear_nests()
	remaining = float(data.remaining)
	rng.seed = data.rng_seed.to_int()
	rng.state = data.rng_state.to_int()
	for record in data.nests:
		var point := Vector2(record.position[0], record.position[1])
		_spawn_nest(point, record.present)
