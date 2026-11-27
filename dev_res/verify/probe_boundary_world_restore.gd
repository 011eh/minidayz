extends Node

const LEGACY_TARGETS := {
	"Block_1_0/Slots/BerryBush": 1.975067,
	"Block_8_0/Slots/BerryBush": 4.743469,
	"Block_10_0/Slots/BerryBush": 13.71579,
}


func run(source: GameWorld) -> int:
	var failed := 0
	var parent := source.get_parent()
	var actor_position := source.player.global_position
	for key in LEGACY_TARGETS:
		_freeze(source)
		var plant := source.persistent_nodes.node_for(key) as BerryBush
		if plant == null:
			print("FAIL missing legacy harvest target " + key)
			failed += 1
			continue
		var position := plant.global_position
		plant.global_position = source.ground.to_global(Vector2(source.ground.to_local(position).x, LEGACY_TARGETS[key]))
		source.player.global_position = plant.global_position + Vector2(0, 20)
		source.player.velocity = Vector2.ZERO
		plant.from_dict({"has_berries": false})
		await _frames(3)
		var empty := source.to_dict()
		plant.from_dict({"has_berries": true})
		var started := plant.harvest(source.player)
		if started:
			source.player.status.tick(1.0)
		var active := source.to_dict() if started else {}
		source.player.status.cancel_action()
		plant.global_position = position
		var saved: bool = not empty.is_empty() and not active.is_empty() \
			and active.player.status.action.get("target") == "template/" + key \
			and active.player.status.action.get("remaining") == HarvestablePlant.HARVEST_SECONDS - 1.0
		print("LEGACY_HARVEST_CAPTURE key=%s captured=%s" % [key, saved])
		if not saved:
			failed += 1
			continue
		parent.remove_child(source)
		for record in [empty, active]:
			var harvesting: bool = record == active
			failed += int(not await _rebuild(record, key, harvesting))
		parent.add_child(source)
		await _frames(3)
	source.player.global_position = actor_position
	print("BOUNDARY_WORLD_RESTORE_FAILURES=%d" % failed)
	return failed


func _rebuild(record: Dictionary, key: String, harvesting: bool) -> bool:
	record = JSON.parse_string(JSON.stringify(record, "", true, true))
	var world := load("res://world.tscn").instantiate() as GameWorld
	world.world_ready.connect(_freeze.bind(world))
	var prepared := world.from_dict(record)
	if not prepared:
		print("BOUNDARY_WORLD_RESTORE key=%s active=%s prepared=false" % [key, harvesting])
		world.free()
		return false
	add_child(world)
	for frame in range(120):
		if world.is_world_prepared or world.restore_failed:
			break
		await _frames(1)
	var ready: bool = world.is_world_prepared and not world.restore_failed and await world.finish_start()
	var plant := world.persistent_nodes.node_for(key) as BerryBush
	var retained: bool = ready and plant != null and _same_json(world.persistent_nodes.to_dict(), record.nodes)
	if ready and not retained:
		var actual := world.persistent_nodes.to_dict()
		for node_key in record.nodes:
			if not _same_json(actual.get(node_key), record.nodes[node_key]):
				print("BOUNDARY_RESTORE_STATE key=%s expected=%s actual=%s" % [node_key, record.nodes[node_key], actual.get(node_key)])
	var actor_clear := false
	var plant_clear := false
	var completed := not harvesting
	if retained:
		var body := world.player.get_node("CollisionShape2D") as CollisionShape2D
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = body.shape
		query.transform = body.global_transform
		query.collision_mask = PhysicsLayers.WORLD
		actor_clear = world.player.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()
		var point := world.ground.to_local(plant.global_position)
		plant_clear = not world.ground.north_forest.contains_ground_point(point) \
			and not world.ground.south_forest.contains_ground_point(point)
		if harvesting:
			var events: Array = []
			plant.harvested.connect(func(_actor: Node, _project_item_id: int, _quantity: int) -> void: events.append(true))
			var reserved := world.player.status.action_runner.active and not plant.can_harvest()
			world.player.status.tick(1.999)
			var waiting := events.is_empty() and plant.has_berries
			world.player.status.tick(0.001)
			world.player.status.tick(1.0)
			completed = reserved and waiting and events.size() == 1 and not plant.has_berries \
				and not world.player.status.action_runner.active
	print("BOUNDARY_WORLD_RESTORE key=%s active=%s ready=%s stable_states=%s actor_clear=%s plant_clear=%s completed_once=%s error=%s" % [
		key, harvesting, ready, retained, actor_clear, plant_clear, completed, world.startup_error])
	world.queue_free()
	await _frames(3)
	return ready and retained and actor_clear and plant_clear and completed


func _same_json(left: Variant, right: Variant) -> bool:
	return JSON.stringify(_normalize_numbers(left), "", true, true) == JSON.stringify(_normalize_numbers(right), "", true, true)


func _normalize_numbers(value: Variant) -> Variant:
	if value is int or value is float:
		return float(value)
	if value is Array:
		var array: Array = []
		for child in value:
			array.append(_normalize_numbers(child))
		return array
	if value is Dictionary:
		var dictionary := {}
		for key in value:
			dictionary[key] = _normalize_numbers(value[key])
		return dictionary
	return value


func _freeze(world: GameWorld) -> void:
	world._suspend_player_ticks(world.player)
	world.persistent_nodes.suspend_ticks()
	world.surface_services.suspend_ticks(world)
	world.airdrop_system.set_physics_process(false)
	world.vehicle_spawner.set_physics_process(false)
	world.creature_spawner.set_physics_process(false)
	for node in world.entities.get_children():
		if node is CreatureBody or node is DrivableVehicle:
			node.set_physics_process(false)


func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().process_frame
