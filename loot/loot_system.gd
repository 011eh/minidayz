class_name LootService
extends LootProvider

const RESPAWN_TIME := 1480.0
const RESPAWN_DISTANCE := 1000.0
const REGION_RESPAWN_DISTANCE := 2000.0
const CULL_DISTANCE := 1500.0
const CULL_SHELTER_GROUP := &"loot_cull_shelter"
const SEED_SALT := 0x4C4F4F54
const WORLD_ENTITY_MASK := 2
const DROP_CLEARANCE := 12.0
const DROP_SEARCH_STEP := 4
const DROP_SEARCH_RADIUS := 96

@export var table: LootTable = preload("res://loot/loot_tables.tres")
@export var entities_root: Node
@export var players: Array[Node2D] = []
var rng := RandomNumberGenerator.new()
var farmer_perk_active := false
var respawn_timer := Timer.new()
var _points: Dictionary[LootPoint, bool] = {}
var _ground_count := 0
var _elapsed := 0.0
var _cycles := 0
var peak_ground_items := 0
var pending_restore: Dictionary = {}
var restore_failed := false
var _restoring := false

func _init() -> void:
	respawn_timer.wait_time = RESPAWN_TIME
	respawn_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	respawn_timer.timeout.connect(_on_respawn_timeout)
	add_child(respawn_timer)

func _enter_tree() -> void:
	add_to_group(&"loot_service")
	get_tree().node_added.connect(_on_node_added)
	_sync_ground_count()

func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_node_added)
	_clear_ground_count()

func _ready() -> void:
	respawn_timer.start()

func _physics_process(_delta: float) -> void:
	respawn_timer.paused = not _active() or _players_for().is_empty()

func bind_world(root: Node, entities: Node, values: Array[Node2D], map_seed: int, random: RandomNumberGenerator = null) -> void:
	if not _live(root) or not _live(entities) or not (root == entities or root.is_ancestor_of(entities)):
		return
	world_root = root
	entities_root = entities
	set_players(values)
	rng = random if random != null else RandomNumberGenerator.new()
	if random == null:
		rng.seed = map_seed ^ SEED_SALT
	_elapsed = 0.0
	_cycles = 0
	peak_ground_items = 0
	if is_inside_tree():
		_sync_ground_count()
		respawn_timer.start(RESPAWN_TIME)

func set_players(values: Array[Node2D]) -> void:
	players.clear()
	if not _live(world_root):
		return
	for player in values:
		if _live(player) and (world_root == player or world_root.is_ancestor_of(player)):
			players.append(player)

func unbind_world() -> void:
	_clear_ground_count()
	world_root = null
	entities_root = null
	players.clear()
	_points.clear()
	respawn_timer.stop()

func owns_context(context: Node) -> bool:
	return LootProvider.service_for(context) == self

func _active() -> bool:
	return _live(world_root) and world_root.is_inside_tree() and world_root.can_process() \
		and _live(entities_root) and entities_root.is_inside_tree() and entities_root.can_process()

func _can_spawn(context: Node) -> bool:
	return _active() and (context == null or (_live(context) and context.can_process() and owns_context(context)))

func register_point(point: LootPoint) -> void:
	if not _live(point) or not owns_context(point):
		return
	if _points.has(point):
		return
	_points[point] = true
	point.bind_service(self)
	var key := WorldObjects.key_for(point, world_root)
	if pending_restore.has(key):
		var record: Variant = pending_restore[key]
		if not record is Dictionary or not point.from_dict(record):
			restore_failed = true
			return
	elif not point.requires_search:
		point.revealed = true
	call_deferred("_spawn_initial", point)

func unregister_point(point: LootPoint) -> void:
	_points.erase(point)

func _spawn_initial(point: Variant) -> void:
	if not restore_failed and _live(point) and point is LootPoint and _points.has(point) and point.is_inside_tree() \
			and point.can_process() and point.spawn_on_ready and not point.requires_search and not point._initial_spawn_done:
		point.respawn(rng)

func roll(pool: LootPool, random: RandomNumberGenerator = null) -> int:
	return table.roll(pool, random if random != null else rng) if table != null else -1

func passes_spawn_gate(pool: LootPool, random: RandomNumberGenerator) -> bool:
	return table != null and table.passes_spawn_gate(pool, random)

func rng_for(_context: Node) -> RandomNumberGenerator:
	return rng

func can_spawn_for(context: Node) -> bool:
	return _active() and _live(context) and context.can_process() and owns_context(context)

func spawn_at(pos: Vector2, pool: LootPool, context: Node = null, random: RandomNumberGenerator = null) -> WorldItem:
	if not _can_spawn(context):
		return null
	var spawn_rng: RandomNumberGenerator = random if random != null else rng
	var project_item_id := roll(pool, spawn_rng)
	return spawn_item_at(pos, project_item_id, context, spawn_rng) if project_item_id >= 0 else null

func spawn_item_at(pos: Vector2, project_item_id: int, context: Node = null, random: RandomNumberGenerator = null, apply_loot_values := true) -> WorldItem:
	if not _can_spawn(context) or not pos.is_finite() or ItemCreator.get_resource(project_item_id) == null:
		return null
	var instance := ItemCreator.create_item_from_id(project_item_id)
	if instance == null:
		return null
	if apply_loot_values:
		apply_spawn_values(instance, random if random != null else rng)
	var item := WorldItem.create(instance)
	entities_root.add_child(item)
	item.global_position = find_drop_position(pos, entities_root as Node2D)
	register_ground_item(item)
	return item

func find_drop_position(pos: Vector2, context: Node2D) -> Vector2:
	if context == null or not context.is_inside_tree():
		return pos
	var shape := CircleShape2D.new()
	shape.radius = DROP_CLEARANCE
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.collision_mask = WORLD_ENTITY_MASK
	query.transform.origin = pos
	var space := context.get_world_2d().direct_space_state
	if space.intersect_shape(query, 1).is_empty():
		return pos
	for radius in range(DROP_SEARCH_STEP, DROP_SEARCH_RADIUS + 1, DROP_SEARCH_STEP):
		for direction in [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2.UP,
				Vector2(1, 1).normalized(), Vector2(-1, 1).normalized(), Vector2(1, -1).normalized(), Vector2(-1, -1).normalized()]:
			query.transform.origin = pos + direction * radius
			if space.intersect_shape(query, 1).is_empty():
				return query.transform.origin
	return pos

func apply_spawn_values(item: Item, random: RandomNumberGenerator) -> void:
	if item == null or random == null or table == null:
		return
	var rule := table.rule_for(item.get_item_id())
	if rule == null:
		return
	if item is DurabilityItem and rule.durability != null:
		item.durability = _sample(rule.durability, random)
	if item is NumberItem:
		if item.is_water_container() and rule.water != null:
			item.water_remaining = _sample(rule.water, random)
		elif item.is_portioned_food() and rule.food != null:
			item.food_remaining = _sample(rule.food, random)
		elif rule.number != null:
			item.number = maxi(1, _sample(rule.number, random))
			if farmer_perk_active:
				item.number += rule.farmer_bonus
	if item is RangedWeapon and rule.loaded != null and random.randf() < rule.loaded_chance:
		var amount := mini(_sample(rule.loaded, random), item.get_resource().mag_size)
		if amount > 0:
			var ammo := ItemCreator.create_from_resource(item.get_resource().ammo_types[0]) as NumberItem
			ammo.number = amount
			item.round = ammo

func _sample(spec: LootSample, random: RandomNumberGenerator) -> int:
	return spec.sample(random)

func register_ground_item(item: WorldItem) -> void:
	if _belongs_to_entities(item):
		item.add_to_group(WorldItem.GROUND_GROUP)
		_track_ground_item(item)

func unregister_ground_item(item: WorldItem) -> void:
	if _belongs_to_entities(item):
		_untrack_ground_item(item)
		item.remove_from_group(WorldItem.GROUND_GROUP)

func _on_node_added(node: Node) -> void:
	if node is WorldItem and is_ground_item(node):
		_track_ground_item(node)

func _track_ground_item(item: WorldItem) -> void:
	var exiting := _untrack_ground_item.bind(item)
	if not item.tree_exiting.is_connected(exiting):
		item.tree_exiting.connect(exiting)
		_ground_count += 1
		_update_peak()

func _untrack_ground_item(item: WorldItem) -> void:
	var exiting := _untrack_ground_item.bind(item)
	if item.tree_exiting.is_connected(exiting):
		item.tree_exiting.disconnect(exiting)
		_ground_count -= 1

func _clear_ground_count() -> void:
	if is_inside_tree():
		for item in get_tree().get_nodes_in_group(WorldItem.GROUND_GROUP):
			if item is WorldItem:
				_untrack_ground_item(item)
	_ground_count = 0

func _sync_ground_count() -> void:
	_clear_ground_count()
	for item in _ground_items():
		_track_ground_item(item)

func _belongs_to_entities(item: WorldItem) -> bool:
	return _live(item) and item.is_inside_tree() and owns_context(item) \
		and _live(entities_root) and entities_root.is_ancestor_of(item) \
		and Item.is_live(item.instance)

func is_ground_item(item: WorldItem) -> bool:
	return _belongs_to_entities(item) and item.is_in_group(WorldItem.GROUND_GROUP)

func _ground_items() -> Array[WorldItem]:
	var items: Array[WorldItem] = []
	if is_inside_tree():
		for item in get_tree().get_nodes_in_group(WorldItem.GROUND_GROUP):
			if item is WorldItem and is_ground_item(item):
				items.append(item)
	return items

func _update_peak() -> void:
	peak_ground_items = maxi(peak_ground_items, _ground_count)

func _on_respawn_timeout() -> void:
	var overshoot := maxf(0.0, respawn_timer.wait_time - respawn_timer.time_left)
	tick(RESPAWN_TIME - _elapsed + overshoot)

func tick(delta: float) -> void:
	if _restoring or not is_finite(delta) or delta <= 0.0 or not _active():
		return
	var active_players := _players_for()
	if active_players.is_empty():
		return
	_elapsed += delta
	while _elapsed >= RESPAWN_TIME:
		_elapsed -= RESPAWN_TIME
		_cycles += 1
		_refresh(active_players)
	if is_inside_tree():
		respawn_timer.start(RESPAWN_TIME - _elapsed)

func _refresh(active_players: Array[Node2D]) -> void:
	var items := _ground_items()
	peak_ground_items = maxi(peak_ground_items, items.size())
	for item in items:
		if item.can_process() and not item.instance.resource.cull_exempt and not _is_sheltered(item) \
				and _nearest_distance(item.global_position, active_players) >= CULL_DISTANCE:
			unregister_ground_item(item)
			item.queue_free()
	for point in get_tree().get_nodes_in_group(&"loot_point"):
		if not _points.has(point) or not _live(point) or not point.is_inside_tree() or not point.can_process() or not point.revealed \
				or not point.periodic_respawn or not owns_context(point):
			continue
		var search := point.get_search() as SearchableInteraction
		if point.requires_search and search != null and search.get_container() is Vehicle:
			if search.can_process() and _nearest_distance(search.global_position, active_players) > REGION_RESPAWN_DISTANCE:
				search.reset_search()
			continue
		var rare: bool = point.pool != null and point.pool.rare_military
		var respawn_pos: Vector2 = point.global_position if rare else _container_position(point)
		if _nearest_distance(respawn_pos, active_players) > (RESPAWN_DISTANCE if rare else REGION_RESPAWN_DISTANCE):
			point.respawn(rng)

func _container_position(point: LootPoint) -> Vector2:
	return point.container.global_position if is_instance_valid(point.container) else point.global_position

func _is_sheltered(item: WorldItem) -> bool:
	var area := item.get_node_or_null(^"InteractionArea") as Area2D
	if area == null:
		return false
	for shelter in get_tree().get_nodes_in_group(CULL_SHELTER_GROUP):
		if shelter is Area2D and _live(shelter) and shelter.can_process() and owns_context(shelter) and shelter.overlaps_area(area):
			return true
	return false

func _nearest_distance(pos: Vector2, active_players: Array[Node2D]) -> float:
	var nearest := INF
	for player in active_players:
		nearest = minf(nearest, pos.distance_to(player.global_position))
	return nearest

func _players_for() -> Array[Node2D]:
	var result: Array[Node2D] = []
	for player in players:
		if _live(player) and player.is_inside_tree() and player.can_process() and owns_context(player):
			result.append(player)
	return result

func metrics(context: Node = null) -> Dictionary:
	if context != null and not owns_context(context):
		return {"points": 0, "ground_items": 0, "peak_ground_items": 0, "cycles": 0}
	var point_count := 0
	for point in _points:
		if _live(point) and point.is_inside_tree() and owns_context(point):
			point_count += 1
	var count := _ground_items().size()
	peak_ground_items = maxi(peak_ground_items, count)
	return {"points": point_count, "ground_items": count, "peak_ground_items": peak_ground_items, "cycles": _cycles}

func to_dict() -> Dictionary:
	return {"elapsed": _elapsed, "cycles": _cycles, "rng": SaveRecord.rng_to_dict(rng),
		"timer": {"remaining": respawn_timer.time_left, "period": respawn_timer.wait_time,
			"stopped": respawn_timer.is_stopped()}}

static func valid_record(data: Dictionary) -> bool:
	var timer: Variant = data.get("timer")
	if not SaveRecord.number(data.get("elapsed"), 0.0, RESPAWN_TIME) or data.elapsed == RESPAWN_TIME \
			or not SaveRecord.integer(data.get("cycles")) or not SaveRecord.valid_rng(data.get("rng")) \
			or not timer is Dictionary or not timer.get("stopped") is bool \
			or not SaveRecord.number(timer.get("period"), 0.0, RESPAWN_TIME) or timer.period == 0.0 \
			or not SaveRecord.number(timer.get("remaining"), 0.0, timer.period):
		return false
	return timer.remaining == 0.0 if timer.stopped else timer.remaining > 0.0

func from_dict(data: Dictionary) -> bool:
	if _restoring or not is_inside_tree() or not valid_record(data):
		return false
	_restoring = true
	_elapsed = float(data.elapsed)
	_cycles = int(data.cycles)
	SaveRecord.restore_rng(rng, data.rng)
	respawn_timer.stop()
	if not data.timer.stopped:
		respawn_timer.start(float(data.timer.remaining))
	respawn_timer.wait_time = float(data.timer.period)
	_restoring = false
	return true

func _live(value: Variant) -> bool:
	return is_instance_valid(value) and not value.is_queued_for_deletion()
