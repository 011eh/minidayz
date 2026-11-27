extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const CONTENT_SIZE := 16320
const SAND_RECTS: Array[Rect2i] = [Rect2i(-6, -10, 7, 292), Rect2i(271, -10, 19, 292)]
const WATER_RECTS: Array[Rect2i] = [Rect2i(-15, -10, 13, 292), Rect2i(276, -10, 15, 292)]

var _failed := false
var _world: GameWorld


func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	var config := [GameConfig.map_seed, GameConfig.level]
	GameConfig.map_seed = 1
	GameConfig.level = 0
	_world = load("res://world.tscn").instantiate() as GameWorld
	add_child(_world)
	for frame in range(120):
		if _world.is_world_ready:
			break
		await _frames(1)
	_check(_world.is_world_ready, "world becomes ready")
	if not _world.is_world_ready:
		_world.queue_free()
		await _frames(3)
		GameConfig.map_seed = config[0]
		GameConfig.level = config[1]
		return {"cases": 1, "failed": 1}
	_world.player.status.set_physics_process(false)
	_world.creature_spawner.set_physics_process(false)
	var count := 0
	var failed := 0
	var cases := {"boundary_layers": _layers, "boundary_surface_queries": _queries,
		"boundary_coastal_restore": _coasts, "boundary_creature_recycling": _creatures,
		"boundary_player_walk": _walk, "boundary_occupancy_behavior": _occupancy}
	for case_name in cases:
		if args.has("--case") and not args["--case"] in case_name:
			continue
		count += 1
		_failed = false
		await cases[case_name].call()
		for event in engine_log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, event.message)
		failed += int(_failed)
		print("CASE=%s RESULT=%s" % [case_name, "FAIL" if _failed else "PASS"])
	_world.queue_free()
	await _frames(3)
	GameConfig.map_seed = config[0]
	GameConfig.level = config[1]
	return {"cases": count, "failed": failed + int(count == 0)}


func _layers() -> void:
	var ground := _world.ground
	var sand_count := 0
	for rect in SAND_RECTS:
		sand_count += rect.get_area()
		for x in range(rect.position.x, rect.end.x):
			for y in range(rect.position.y, rect.end.y):
				var tile := ground.sand_layer.get_cell_tile_data(Vector2i(x, y))
				_check(tile != null and tile.terrain_set == 2, "both coasts contain sand")
	_check(ground.sand_layer.get_used_cells().size() == sand_count, "sand is confined to the two coasts")
	var outside_water := 0
	for cell in ground.water_layer.get_used_cells():
		if Rect2i(0, 0, 272, 272).has_point(cell):
			continue
		outside_water += 1
		_check(WATER_RECTS[0].has_point(cell) or WATER_RECTS[1].has_point(cell), "outer water stays in coastal bands")
	_check(outside_water == WATER_RECTS[0].get_area() + WATER_RECTS[1].get_area(), "all coastal water cells are present")
	for rect in WATER_RECTS:
		for x in range(rect.position.x, rect.end.x):
			for y in range(rect.position.y, rect.end.y):
				var tile := ground.water_layer.get_cell_tile_data(Vector2i(x, y))
				_check(tile != null and tile.terrain_set == 1, "both coasts contain water")
	_check(ground.north_forest.bounds_in_ground() == Rect2(-216, -359, 16802, 459), "north wall covers its boundary rectangle")
	_check(ground.south_forest.bounds_in_ground() == Rect2(-224, 16184, 16860, 622), "south wall covers its boundary rectangle")
	var camera := _world.player.get_node("Camera2D") as Camera2D
	_check(Vector2i(camera.limit_left, camera.limit_top) == Vector2i(-795, -445)
		and Vector2i(camera.limit_right, camera.limit_bottom) == Vector2i(17325, 16806), "camera includes all boundary bands")
	_check(_world.is_spawn_position_valid(_world.player.global_position), "normal spawn remains valid")
	_check(_world.creature_spawner.world_bounds == Rect2(0, 0, CONTENT_SIZE, CONTENT_SIZE), "creature recycling keeps the content rectangle")
	var backdrop := ground.get_node_or_null("BoundaryGroundLayer") as TileMapLayer
	_check(backdrop != null, "boundary has a continuous ground backing")
	if backdrop != null:
		for x in range(-14, 289):
			for y in range(-8, 281):
				if x < 0 or x >= 272 or y < 0 or y >= 272:
					_check(backdrop.get_cell_source_id(Vector2i(x, y)) >= 0, "camera exterior has no uncovered ground cells")
	for forest in [ground.north_forest, ground.south_forest]:
		_check(forest is TileMapLayer, "forest uses individual atlas tiles")
		if not forest is TileMapLayer:
			continue
		var layer := forest as TileMapLayer
		_check(layer.tile_set.tile_size == Vector2i(150, 150), "forest tiles retain the source pixel scale")
		var north: bool = forest == ground.north_forest
		for y in range(-1 if north else 0, 3 if north else 5):
			for x in range(112):
				var atlas_x := 0 if x == 0 else (2 if x == 111 else 1)
				var atlas_y := (2 if y == 2 else 1) if north else (0 if y == 0 else 1)
				_check(layer.get_cell_atlas_coords(Vector2i(x, y)) == Vector2i(atlas_x, atlas_y), "forest preserves crowns, trunks, side edges and exterior fill")
	for pair in [[ground.sand_layer, SAND_RECTS, Vector2i(10, 5)], [ground.water_layer, WATER_RECTS, Vector2i(10, 0)]]:
		for side in range(2):
			var rect: Rect2i = pair[1][side]
			for cell in [rect.position, rect.end - Vector2i.ONE, Vector2i(rect.position.x, 130), Vector2i(rect.end.x - 1, 130)]:
				var column := 1
				if side == 0 and cell.x == rect.end.x - 1:
					column = 2
				elif side == 1 and cell.x == rect.position.x:
					column = 0
				_check(pair[0].get_cell_atlas_coords(cell) == pair[2] + Vector2i(column, 1), "coasts retain only their land-facing shore edge")
	_check(ground.sand_layer.z_index < ground.north_forest.z_index
		and ground.north_forest.z_index < ground.water_layer.z_index
		and ground.water_layer.z_index < ground.south_forest.z_index, "coastal corners preserve the source layer order")


func _queries() -> void:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(20, 20)
	var ground := _world.ground
	for point in [Vector2(8000, 50), Vector2(8000, 16300), Vector2(-30, 8000), Vector2(16350, 8000)]:
		_check(ground.placement_surface_reason(shape, Transform2D(0, point)) == &"map_edge", "forest and sand refuse deployment")
		_check(ground.planting_surface_reason(point) == &"map_edge", "forest and sand refuse planting")
	for point in [Vector2(-180, 8000), Vector2(16620, 8000)]:
		_check(ground.placement_surface_reason(shape, Transform2D(0, point)) == &"water", "sea refuses deployment as water")
		_check(ground.planting_surface_reason(point) == &"water", "sea refuses planting as water")
	for point in [Vector2(8000, 55), Vector2(8000, 16280)]:
		_check(ground.placement_surface_reason(shape, Transform2D(0, point)) == &"map_edge", "whole footprint crossing a forest wall is rejected")


func _occupancy() -> void:
	var probe: Node = load("res://dev_res/verify/probe_boundary_occupancy.gd").new()
	add_child(probe)
	_check(await probe.run(_world) == 0, "covered resources remain physically reachable")
	probe.queue_free()
	var restore_probe: Node = load("res://dev_res/verify/probe_boundary_world_restore.gd").new()
	add_child(restore_probe)
	_check(await restore_probe.run(_world) == 0, "legacy edge harvesting restores safely in a rebuilt world")
	restore_probe.queue_free()


func _walk() -> void:
	var player := _world.player
	var paths := [
		[Vector2(0, 8000), &"move_left", 0, -120.0],
		[Vector2(16400, 8000), &"move_right", 0, 16560.0],
		[Vector2(8000, 240), &"move_up", 1, 52.0],
		[Vector2(8000, 16050), &"move_down", 1, 16284.0],
	]
	for path in paths:
		player.global_position = path[0]
		player.velocity = Vector2.ZERO
		Input.action_press(path[1])
		await _frames(180)
		Input.action_release(path[1])
		await _frames(2)
		var coordinate: float = player.global_position[path[2]]
		_check(absf(coordinate - path[3]) < 40.0, "player reaches the boundary through normal movement")
		var body := player.get_node("CollisionShape2D") as CollisionShape2D
		var body_bounds := body.global_transform * body.shape.get_rect()
		var edge: float = body_bounds.position[path[2]] if path[1] in [&"move_left", &"move_up"] else body_bounds.end[path[2]]
		_check(edge > path[3] - 0.01 if path[1] in [&"move_left", &"move_up"] else edge < path[3] + 0.01, "water or forest stops the player's body")
		print("BOUNDARY_WALK action=%s position=%s edge=%s" % [path[1], player.global_position, path[3]])


func _coasts() -> void:
	var player := _world.player
	var spawn := player.global_position
	var fishing := CoastalFishing.for_context(player)
	_check(fishing != null, "generated world supplies coastal fishing")
	if fishing == null:
		return
	fishing.set_physics_process(false)
	for x in [600.0, 16000.0]:
		player.global_position = Vector2(x, 8000)
		fishing.tick(20.0)
		_check(fishing.nests.size() == 1, "both generated coasts supply a fishing candidate")
		if fishing.nests.size() == 1:
			var nest := fishing.nests[0]
			_check(nest.global_position.x == (30.0 if x < 8000 else 16290.0), "coastal candidate keeps its saved shoreline coordinate")
			_check(_world.ground.planting_surface_reason(nest.global_position) == &"map_edge", "fishing candidate is on the sand band")
	var random := RandomNumberGenerator.new()
	random.seed = 67031
	var saved := {"remaining": 19.5, "rng_seed": str(random.seed), "rng_state": str(random.state),
		"nests": [{"position": [30.0, 4000.0], "present": false}, {"position": [16290.0, 9000.0], "present": true}]}
	_check(fishing.from_dict(saved) and fishing.to_dict() == saved, "existing two-shore records retain positions, depletion, timer and random state")
	var rod := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_SPINNING_FISHING_ROD) as DurabilityItem
	_check(player.inventory.store_item(rod), "store a spinning fishing rod for shoreline actions")
	for shore_x in [30.0, 16290.0]:
		for shore_y in [30.0, 16290.0]:
			var corner := saved.duplicate(true)
			corner.nests = [{"position": [shore_x, shore_y], "present": true}]
			player.global_position = Vector2(shore_x, 65.0 if shore_y < 8000.0 else 16265.0)
			var expected_offset := 0 if shore_y < 8000.0 else 2
			var generation_rng := RandomNumberGenerator.new()
			generation_rng.seed = 3107
			var selected := false
			for attempt in range(64):
				var before := generation_rng.state
				if generation_rng.randi_range(0, 2) == expected_offset:
					fishing.rng.seed = generation_rng.seed
					fishing.rng.state = before
					selected = true
					break
			_check(selected, "deterministic coastal stream supplies the outward corner offset")
			fishing.tick(20.0)
			_check(fishing.nests.size() == 1 and fishing.nests[0].global_position == Vector2(shore_x, shore_y)
				and fishing.rng.state == generation_rng.state, "twenty-second coastal generation reaches each corner with one random draw")
			var deferred := CoastalFishing.new()
			deferred.service = fishing.service
			deferred.set_physics_process(false)
			_check(deferred.from_dict(corner) and deferred.restore_status == &"pending", "corner record waits for an actual surface before entering the tree")
			fishing.service.add_child(deferred)
			_check(deferred.restore_status == &"applied" and deferred.to_dict() == corner,
				"corner deferred restore retains the full saved record on the generated surface")
			deferred.get_parent().remove_child(deferred)
			deferred.queue_free()
			_check(CoastalFishing.can_restore_on_surface(corner, _world.ground.sand_layer)
				and fishing.from_dict(corner) and fishing.to_dict() == corner, "old corner records retain their exact positions and random stream")
			if fishing.nests.size() != 1:
				continue
			var nest := fishing.nests[0]
			player.global_position = Vector2(shore_x, 65.0 if shore_y < 8000.0 else 16265.0)
			player.velocity = Vector2.ZERO
			await _frames(3)
			var body := player.get_node("CollisionShape2D") as CollisionShape2D
			var query := PhysicsShapeQueryParameters2D.new()
			query.shape = body.shape
			query.transform = body.global_transform
			query.collision_mask = PhysicsLayers.WORLD
			_check(player.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty(), "corner fishing uses a player position outside physical obstacles")
			_check(FishNest.overlapping(player).has(nest), "corner nest reaches the player's actual foot probe")
			var wear := rod.durability
			_check(nest.fish(player, rod, random), "old corner fishing starts through the real action entry")
			player.status.tick(FishNest.FISH_SECONDS)
			_check(not nest.present and rod.durability == wear - rod.resource.wear_per_use, "corner fishing completes exactly once")
			print("CORNER_FISH nest=%s actor=%s present=%s" % [nest.global_position, player.global_position, nest.present])
	player.global_position = spawn


func _creatures() -> void:
	var spawner := _world.creature_spawner
	var resource := load("res://creature/resources/zed_normal.tres") as CreatureResource
	for point in [Vector2(8000, 20), Vector2(8000, 16300)]:
		_check(spawner.spawn(resource, point, true) == null, "forest tile physics rejects spawning inside the content rectangle")
	for center in spawner.get("_forest_blocks"):
		_check(center.y - CreatureSpawner.CROW_SPREAD > 52.0
			and center.y + CreatureSpawner.CROW_SPREAD < 16284.0, "collision-exempt crow offsets stay clear of both forest walls")
	for point in [Vector2(-1, 8000), Vector2(16321, 8000), Vector2(8000, -1), Vector2(8000, 16321)]:
		_check(spawner.spawn(resource, point) == null, "creature spawning refuses positions outside the content rectangle")
		var creature := spawner.spawn(resource, _world.player.global_position, true)
		_check(creature != null, "valid player spawn also supports a creature body")
		if creature == null:
			continue
		creature.global_position = point
		creature.set_physics_process(false)
		spawner.run_check()
		await _frames(3)
		_check(not is_instance_valid(creature), "creatures crossing each content edge are removed")


func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, false, true, true).timeout


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		print("FAIL " + message)
