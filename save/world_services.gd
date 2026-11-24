class_name WorldServices
extends RefCounted

var _restoring := false
var _suspended_ticks: Array[WeakRef] = []
var _timer: WeakRef
var _timer_paused := false
var _world: WeakRef

func to_dict(world: GameWorld) -> Dictionary:
	if _restoring or not _available(world):
		return {}
	var services := _children(world.loot_service)
	if not services.valid or (services.environment == null and _requires_environment(world)):
		return {}
	var data := {"loot": world.loot_service.to_dict(),
		"environment": services.environment.to_dict() if services.environment != null else null,
		"coastal": services.coastal.to_dict() if services.coastal != null else null,
		"deployment": {"seeded": world._deployment_rng_seeded, "rng": SaveRecord.rng_to_dict(world._deployment_rng)}}
	return data if valid_record(data) else {}

static func valid_record(data: Dictionary) -> bool:
	if not SaveRecord.json_value(data) or not data.has_all(["loot", "environment", "coastal", "deployment"]) \
			or not data.loot is Dictionary or not LootService.valid_record(data.loot) \
			or not data.deployment is Dictionary or not data.deployment.get("seeded") is bool \
			or not SaveRecord.valid_rng(data.deployment.get("rng")):
		return false
	if data.environment != null and (not data.environment is Dictionary \
			or not EnvironmentRefresh.valid_record(data.environment) or data.environment.cycles > data.loot.cycles):
		return false
	return data.coastal == null or (data.coastal is Dictionary and CoastalFishing.valid_record(data.coastal))

func can_restore(world: GameWorld, data: Dictionary) -> bool:
	if _restoring or not _available(world) or not valid_record(data) or world.loot_service._restoring \
			or (data.environment == null and _requires_environment(world)) \
			or (_world != null and _world.get_ref() != world):
		return false
	var services := _children(world.loot_service)
	if not services.valid or (services.environment != null and services.environment._syncing):
		return false
	if services.coastal != null:
		for nest in services.coastal.nests:
			if is_instance_valid(nest) and nest.in_use():
				return false
	return data.coastal == null or CoastalFishing.can_restore_on_surface(data.coastal,
		world.ground.get_node_or_null(^"SandLayer") as TileMapLayer)

func from_dict(world: GameWorld, data: Dictionary, defer_activation := false) -> bool:
	if not can_restore(world, data):
		return false
	var record := data.duplicate(true)
	_restoring = true
	var services := _children(world.loot_service)
	# Restore the shared source first; dependent services cache its identity and seed.
	var restored := world.loot_service.from_dict(record.loot)
	if restored and record.environment != null:
		var refresh := services.environment as EnvironmentRefresh
		if refresh == null:
			refresh = EnvironmentRefresh.for_context(world)
		restored = refresh != null and refresh.from_dict(record.environment)
	elif restored and services.environment != null:
		_remove(services.environment)
	if restored and record.coastal != null:
		var coastal := services.coastal as CoastalFishing
		if coastal == null:
			coastal = CoastalFishing.new()
			coastal.name = "CoastalFishing"
			coastal.service = world.loot_service
			restored = coastal.from_dict(record.coastal)
			if restored:
				world.loot_service.add_child(coastal)
				restored = WorldActionContext.is_live(coastal) and _available(world) and coastal.restore_status == &"applied"
			else:
				coastal.free()
		else:
			restored = coastal.from_dict(record.coastal)
	elif restored and services.coastal != null:
		_remove(services.coastal)
	restored = restored and _available(world)
	if restored:
		SaveRecord.restore_rng(world._deployment_rng, record.deployment.rng)
		world._deployment_rng_seeded = record.deployment.seeded
		if defer_activation:
			_suspend_ticks(world)
	_restoring = false
	return restored

func suspend_ticks(world: GameWorld) -> void:
	if not _restoring:
		_suspend_ticks(world)

func _suspend_ticks(world: GameWorld) -> void:
	if not _available(world) or (_world != null and _world.get_ref() != world):
		return
	if _timer == null:
		_world = weakref(world)
		_timer = weakref(world.loot_service.respawn_timer)
		_timer_paused = world.loot_service.respawn_timer.paused
	world.loot_service.respawn_timer.paused = true
	var nodes: Array[Node] = [world.loot_service]
	for child in world.loot_service.get_children():
		if child is EnvironmentRefresh or child is CoastalFishing:
			nodes.append(child)
	for node in nodes:
		if node.is_physics_processing() and not _suspended_ticks.any(func(reference): return reference.get_ref() == node):
			_suspended_ticks.append(weakref(node))
			node.set_physics_process(false)

func resume_ticks() -> bool:
	if _restoring or _timer == null or _world == null:
		return false
	var world := _world.get_ref() as GameWorld
	var timer := _timer.get_ref() as Timer
	if not _available(world) or not WorldActionContext.is_live(timer) \
			or timer != world.loot_service.respawn_timer:
		return false
	for reference in _suspended_ticks:
		var node := reference.get_ref() as Node
		if WorldActionContext.is_live(node) and world.loot_service.is_ancestor_of(node):
			node.set_physics_process(true)
	world.loot_service.set_physics_process(_suspended_ticks.any(func(reference): return reference.get_ref() == world.loot_service))
	timer.paused = _timer_paused
	_suspended_ticks.clear()
	_timer = null
	_world = null
	return true

static func _children(service: LootService) -> Dictionary:
	var result := {"valid": true, "environment": null, "coastal": null}
	for child in service.get_children():
		if not WorldActionContext.is_live(child):
			continue
		var key := "environment" if child is EnvironmentRefresh else ("coastal" if child is CoastalFishing else "")
		if not key.is_empty():
			if result[key] != null or child.service != service:
				result.valid = false
			result[key] = child
	return result

static func _remove(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.queue_free()

static func _requires_environment(world: GameWorld) -> bool:
	for node in world.get_tree().get_nodes_in_group(EnvironmentRefresh.REFILL_GROUP):
		if WorldActionContext.is_live(node) and world.is_ancestor_of(node) and LootProvider.service_for(node) == world.loot_service:
			return true
	return false

static func _available(world: GameWorld) -> bool:
	return WorldActionContext.is_live(world) and (world.is_world_ready or world.is_world_prepared) and not world.restore_failed \
		and WorldActionContext.is_live(world.ground) and world.is_ancestor_of(world.ground) \
		and WorldActionContext.is_live(world.entities) and world.is_ancestor_of(world.entities) \
		and WorldActionContext.is_live(world.loot_service) and world.loot_service.world_root == world \
		and world.is_ancestor_of(world.loot_service) and world.loot_service.entities_root == world.entities \
		and WorldActionContext.is_live(world.loot_service.respawn_timer) \
		and world.loot_service.is_ancestor_of(world.loot_service.respawn_timer) \
		and LootProvider.service_for(world) == world.loot_service
