class_name CreatureSpawner
extends Node


signal creature_killed(creature: CreatureBody, killer: Node)
signal creature_damaged(creature: CreatureBody, info: DamageInfo, health_lost: float)
signal creature_spawned(creature: CreatureBody)

const GROUP := &"creature_spawner"
const DEFAULT_TABLE := "res://creature/spawn_tables.tres"
const BURIED := "res://creature/resources/zed_buried.tres"
const CROW := "res://creature/resources/crow.tres"
const SPAWN_MIN_DISTANCE := 1500.0
const RESPAWN_RADIUS := 2000.0
## Location loader: checks run after the player has moved this far since the last run.
const CHECK_MOVE_DISTANCE := 400.0
const POLL_INTERVAL := 1.0
const BURIED_CHANCE := 0.2
const BURIED_SPREAD := 500.0
const CROW_FORESTS := ["res://environment/location_template/wild/forest_1.tscn", "res://environment/location_template/wild/forest_2.tscn"]
const CROW_SPREAD := 300.0
const SPAWN_CLEARANCE_RADIUS := 8.0

@export var table: SpawnTable
@export var noise_bus: NoiseBus
@export var voices: CreatureVoices

var rng := RandomNumberGenerator.new()
var player: Node2D
var entities: Node2D
var world_bounds := Rect2()
## Per point instance id: {point: WeakRef, alive: Array[CreatureBody], spent: bool}
var _points := {}
## Horizontal road block centres and whether the player is currently within their load radius.
var _road_blocks: Array[Vector2] = []
var _road_loaded: Array[bool] = []
## Forest location centres and whether each is currently loaded (within 2000 px).
var _forest_blocks: Array[Vector2] = []
var _forest_loaded: Array[bool] = []
var _last_check_position := Vector2.INF
var _poll_left := 0.0
var _peak_alive := 0
var checks_run := 0
var perception_radius_query: Callable

func perception_radius_for(creature: CreatureBody, target: Node2D) -> float:
	var radius := creature.resource.detection_radius
	if perception_radius_query.is_valid():
		var value: Variant = perception_radius_query.call(creature, target)
		if (value is float or value is int) and is_finite(float(value)) and float(value) >= 0.0:
			radius = float(value)
	return radius

func _enter_tree() -> void:
	add_to_group(GROUP)

func _physics_process(delta: float) -> void:
	tick(delta)

## Binds the world. `grid` and `locations` are optional (tests): with them buried roads and forest
## crows are set up; `bounds` is the map rectangle in global coordinates.
func bind(world_entities: Node2D, world_player: Node2D, bounds: Rect2, seed_value: int, grid: WorldGrid = null,
		locations: Node = null, grid_origin := Vector2.ZERO) -> void:
	if table == null:
		table = load(DEFAULT_TABLE)
	entities = world_entities
	player = world_player
	if voices == null:
		voices = CreatureVoices.new()
		voices.name = "CreatureVoices"
		get_parent().add_child(voices)
	voices.bind(player, hash([seed_value, "voices"]))
	world_bounds = bounds
	rng.seed = seed_value
	_points.clear()
	_road_blocks.clear()
	_road_loaded.clear()
	_forest_blocks.clear()
	_forest_loaded.clear()
	_last_check_position = Vector2.INF
	_poll_left = 0.0
	if grid != null:
		for block in grid.blocks_of([WorldGrid.BlockType.ROAD_H]):
			_road_blocks.append(grid_origin + WorldGrid.block_origin_px(block) + Vector2.ONE * WorldGrid.BLOCK_PX * 0.5)
			_road_loaded.append(false)
	if locations != null:
		for node in locations.get_children():
			if node is LocationTemplate and node.scene_file_path in CROW_FORESTS:
				_forest_blocks.append(node.global_position + Vector2.ONE * WorldGrid.BLOCK_PX * 0.5)
				_forest_loaded.append(false)
	refresh_points()

## Switches the tracked player and retargets every live creature (GameWorld.bind_player).
func set_player(value: Node2D) -> void:
	player = value
	if is_instance_valid(voices):
		voices.set_listener(value)
	for creature in creatures():
		creature.target = value

## Registers every spawn point under the world (call again after adding points).
func refresh_points() -> void:
	var root := entities.get_parent() if entities != null else null
	if root == null:
		return
	for node in get_tree().get_nodes_in_group(&"zombie_spawn_point"):
		if node is ZombieSpawnPoint and root.is_ancestor_of(node) and not _points.has(node.get_instance_id()):
			_points[node.get_instance_id()] = {"point": weakref(node), "alive": [] as Array[CreatureBody], "spent": false}

func tick(delta: float) -> void:
	if not _player_alive() or delta <= 0.0 or not is_finite(delta):
		return
	_poll_left -= delta
	if _poll_left > 0.0:
		return
	_poll_left += POLL_INTERVAL
	if _last_check_position == Vector2.INF or player.global_position.distance_to(_last_check_position) > CHECK_MOVE_DISTANCE:
		run_check()

## One Zed_check pass: recycle, clear the map edge, refill the spawn ring, load road blocks.
func run_check() -> void:
	if not _player_alive() or entities == null:
		return
	checks_run += 1
	_last_check_position = player.global_position
	var origin := player.global_position
	for creature in creatures():
		var distance := creature.global_position.distance_to(origin)
		if world_bounds.has_area() and not world_bounds.has_point(creature.global_position):
			creature.kill()
		elif creature.resource.recycle_distance > 0.0:
			if distance > creature.resource.recycle_distance:
				creature.remove_quietly()
		elif distance > RESPAWN_RADIUS and not creature.persistent:
			creature.remove_quietly()
	for corpse in get_tree().get_nodes_in_group(&"creature_corpse"):
		if entities.is_ancestor_of(corpse) and corpse.global_position.distance_to(origin) > RESPAWN_RADIUS:
			corpse.queue_free()
	_fill_points(origin)
	_load_roads(origin)
	_load_forests(origin)
	_peak_alive = maxi(_peak_alive, creatures().size())

func _fill_points(origin: Vector2) -> void:
	var per_base := GameConfig.zed_per_base()
	for id in _points.keys():
		var entry: Dictionary = _points[id]
		var point := entry.point.get_ref() as ZombieSpawnPoint
		if point == null or not point.is_inside_tree():
			_points.erase(id)
			continue
		if entry.spent:
			continue
		var distance := point.global_position.distance_to(origin)
		if distance <= SPAWN_MIN_DISTANCE or distance > RESPAWN_RADIUS:
			continue
		var rule := table.find(point.frame, point.subtype)
		if rule == null or (rule.requires_hordes and not GameConfig.hordes_enabled()):
			continue
		_prune(entry)
		var missing: int = rule.target_count(per_base) - entry.alive.size()
		for index in range(missing):
			var resource := rule.pick(rng, GameConfig.level)
			if resource == null:
				continue
			var creature := spawn(resource, point.global_position + rule.offset(rng), rule.persistent or not _recyclable(resource))
			if creature != null:
				creature.home = point
				creature.can_wander = rule.idle_walk
				entry.alive.append(creature)
		if rule.one_shot:
			entry.spent = true

func _load_roads(origin: Vector2) -> void:
	for index in range(_road_blocks.size()):
		var inside := _road_blocks[index].distance_to(origin) <= RESPAWN_RADIUS
		if inside and not _road_loaded[index] and rng.randf() < BURIED_CHANCE:
			var at := _road_blocks[index] + Vector2(rng.randf_range(-BURIED_SPREAD, BURIED_SPREAD), rng.randf_range(-BURIED_SPREAD, BURIED_SPREAD))
			spawn(load(BURIED), at, false)
		_road_loaded[index] = inside

func _load_forests(origin: Vector2) -> void:
	for index in range(_forest_blocks.size()):
		var inside := _forest_blocks[index].distance_to(origin) <= RESPAWN_RADIUS
		if inside and not _forest_loaded[index] and rng.randi_range(1, 3) == 1:
			spawn(load(CROW), _forest_blocks[index] + _crow_offset(), false)
			if rng.randi_range(1, 2) == 1:
				spawn(load(CROW), _forest_blocks[index] + _crow_offset(), false)
		_forest_loaded[index] = inside

func _crow_offset() -> Vector2:
	return Vector2(rng.randf_range(-CROW_SPREAD, CROW_SPREAD), rng.randf_range(-CROW_SPREAD, CROW_SPREAD))

func _recyclable(resource: CreatureResource) -> bool:
	return resource.distance_recyclable

func spawn(resource: CreatureResource, at: Vector2, persistent := false, setup_seed := -1) -> CreatureBody:
	return _spawn(resource, at, persistent, setup_seed, false)

func restore(resource: CreatureResource, at: Vector2, setup_seed: int) -> CreatureBody:
	if not WorldActionContext.belongs_to(self, entities) or setup_seed < 0:
		return null
	return _spawn(resource, at, true, setup_seed, true)

func _spawn(resource: CreatureResource, at: Vector2, persistent: bool, setup_seed: int, restore_pose: bool) -> CreatureBody:
	if resource == null or not at.is_finite() or not is_instance_valid(entities) or not entities.is_inside_tree():
		return null
	if world_bounds.has_area() and not world_bounds.has_point(at):
		return null
	if resource.collides_at_spawn and not restore_pose and _blocked(at):
		return null
	if resource.scene == null:
		push_error("生物资源 %s 缺少家族场景" % resource.id)
		return null
	var creature := resource.scene.instantiate() as CreatureBody
	if restore_pose and _blocked_pose(creature, at):
		creature.free()
		return null
	if setup_seed >= 0:
		creature.rng.seed = setup_seed
		creature.setup(resource)
	else:
		creature.setup(resource, rng)
	creature.bind_services(self, noise_bus, voices)
	creature.damaged.connect(_on_creature_damaged.bind(creature))
	creature.persistent = persistent
	creature.target = player
	entities.add_child(creature)
	creature.global_position = at
	creature_spawned.emit(creature)
	return creature

func _blocked_pose(creature: CreatureBody, at: Vector2) -> bool:
	var pose := entities.global_transform * creature.transform
	pose.origin = at
	for child in creature.get_children():
		if not child is CollisionShape2D or child.disabled or child.shape == null:
			continue
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = child.shape
		query.transform = pose * child.transform
		query.collision_mask = PhysicsLayers.WORLD
		if not entities.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
			return true
	return false

func _blocked(at: Vector2) -> bool:
	var shape := CircleShape2D.new()
	shape.radius = SPAWN_CLEARANCE_RADIUS
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, at)
	query.collision_mask = PhysicsLayers.WORLD
	return not entities.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func _on_creature_damaged(info: DamageInfo, health_lost: float, creature: CreatureBody) -> void:
	creature_damaged.emit(creature, info, health_lost)

func report_kill(creature: CreatureBody, killer: Node) -> void:
	forget(creature)
	creature_killed.emit(creature, killer)

func forget(creature: CreatureBody) -> void:
	for entry in _points.values():
		entry.alive.erase(creature)

func _prune(entry: Dictionary) -> void:
	for index in range(entry.alive.size() - 1, -1, -1):
		var creature: CreatureBody = entry.alive[index]
		if not is_instance_valid(creature) or creature.is_dead:
			entry.alive.remove_at(index)

func creatures() -> Array[CreatureBody]:
	var result: Array[CreatureBody] = []
	if entities == null:
		return result
	for node in get_tree().get_nodes_in_group(&"creatures"):
		if node is CreatureBody and not node.is_dead and entities.is_ancestor_of(node):
			result.append(node)
	return result

## Live creatures counted for one point (by instance id of the point).
func alive_at(point: ZombieSpawnPoint) -> int:
	var entry: Dictionary = _points.get(point.get_instance_id(), {})
	if entry.is_empty():
		return 0
	_prune(entry)
	return entry.alive.size()

func metrics() -> Dictionary:
	return {"alive": creatures().size(), "peak_alive": _peak_alive, "points": _points.size(), "checks": checks_run}

func _player_alive() -> bool:
	if not is_instance_valid(player) or not player.is_inside_tree():
		return false
	var status = player.get(&"status")
	return status == null or status.health > 0.0
