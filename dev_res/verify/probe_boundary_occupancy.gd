extends Node

const EDGE_BAND := 150.0
const PENETRATION_EPSILON := 0.001
const BERRY_KEYS := ["Block_1_0/Slots/BerryBush", "Block_8_0/Slots/BerryBush", "Block_10_0/Slots/BerryBush"]


func run(world: GameWorld) -> int:
	world.player.set_physics_process(false)
	world.player.status.set_physics_process(false)
	world.creature_spawner.set_physics_process(false)
	world.loot_service.respawn_timer.stop()
	var ground: Ground = world.ground
	var failed := await _physical_footprints(world)
	for key in BERRY_KEYS:
		if not world.persistent_nodes.node_for(key) is BerryBush:
			print("FAIL missing stable berry target " + key)
			failed += 1
	for key in world.persistent_nodes.to_dict():
		var node := world.persistent_nodes.node_for(key) as Node2D
		if node == null:
			continue
		var point := ground.to_local(node.global_position)
		var covered := ground.north_forest.contains_ground_point(point) or ground.south_forest.contains_ground_point(point)
		var edge_berry: bool = node is BerryBush and (key in BERRY_KEYS or point.y < EDGE_BAND
			or point.y > CoastalFishing.MAP_PIXELS - EDGE_BAND)
		if not covered and not edge_berry:
			continue
		if node is BerryBush:
			var plant := node as BerryBush
			var restored := plant.from_dict({"has_berries": false}) and not plant.has_berries
			var empty_nodes := world.persistent_nodes.to_dict()
			restored = restored and world.persistent_nodes.from_dict(empty_nodes) \
				and world.persistent_nodes.to_dict() == empty_nodes and world.persistent_nodes.node_for(key) == plant
			var random := RandomNumberGenerator.new()
			random.seed = 4731
			for cycle in range(16):
				plant.refill(random)
				if plant.has_berries:
					break
			var refilled := plant.has_berries
			var actor_y := maxf(point.y + 20.0, 65.0) if point.y < CoastalFishing.MAP_PIXELS * 0.5 \
				else minf(point.y - 20.0, 16265.0)
			world.player.global_position = ground.to_global(Vector2(point.x, actor_y))
			world.player.velocity = Vector2.ZERO
			await _frames(3)
			var body := world.player.get_node("CollisionShape2D") as CollisionShape2D
			var query := PhysicsShapeQueryParameters2D.new()
			query.shape = body.shape
			query.transform = body.global_transform
			query.collision_mask = PhysicsLayers.WORLD
			var blocked: bool = not world.player.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()
			var reachable: bool = world.player.get_node("DetectionArea/ReachArea").overlaps_area(plant.get_node("InteractionArea"))
			var started := plant.harvest(world.player)
			var resumed := await _resume_harvest(world, plant, key) if started else false
			print("FOREST_BERRY key=%s point=%s covered=%s restored_empty=%s refilled=%s actor=%s blocked=%s reachable=%s started=%s depleted=%s" % [key, point, covered, restored, refilled, world.player.global_position, blocked, reachable, started, not plant.has_berries])
			failed += int(covered or not restored or not refilled or blocked or not reachable or not started or not resumed or plant.has_berries)
		elif node is LootPoint:
			var drop: Vector2 = world.loot_service.find_drop_position(node.global_position, world.entities)
			var drop_covered := ground.north_forest.contains_ground_point(drop) or ground.south_forest.contains_ground_point(drop)
			print("FOREST_LOOT key=%s anchor=%s drop=%s covered=%s" % [key, point, drop, drop_covered])
			failed += int(drop_covered)
		else:
			var body := node.get_node_or_null("Shape") as CollisionShape2D
			var bounds := body.global_transform * body.shape.get_rect() if body != null else Rect2(point, Vector2.ZERO)
			var inside_forest := bounds.end.y > 16284.0
			print("FOREST_OBSTACLE key=%s anchor=%s physical_bounds=%s inside_forest=%s" % [key, point, bounds, inside_forest])
			failed += int(inside_forest)
	print("OCCUPANCY_FAILURES=%d" % failed)
	return failed


func _physical_footprints(world: GameWorld) -> int:
	var failed := 0
	var bodies := world.ground.locations_root.find_children("*", "PhysicsBody2D", true, false)
	for node in bodies:
		var body := node as PhysicsBody2D
		if _body_overlaps_forest(world, body):
			print("FOREST_BODY path=%s position=%s" % [world.ground.locations_root.get_path_to(body), body.global_position])
			failed += 1
	var fixture := StaticBody2D.new()
	fixture.position = world.ground.to_global(Vector2(8000, 200))
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(20, 20)
	shape.shape = rectangle
	shape.position = Vector2(0, -170)
	fixture.add_child(shape)
	add_child(fixture)
	await _frames(2)
	var point := world.ground.to_local(fixture.global_position)
	var root_covered := world.ground.north_forest.contains_ground_point(point) \
		or world.ground.south_forest.contains_ground_point(point)
	var shape_covered := _body_overlaps_forest(world, fixture)
	failed += int(root_covered or not shape_covered)
	shape.position = Vector2(0, -138)
	await _frames(2)
	var tangent_clear := not _body_overlaps_forest(world, fixture)
	failed += int(not tangent_clear)
	fixture.free()
	print("FOREST_FOOTPRINTS bodies=%d root_counterexample=%s shape_detected=%s tangent_clear=%s errors=%d" % [
		bodies.size(), not root_covered, shape_covered, tangent_clear, failed])
	return failed


func _body_overlaps_forest(world: GameWorld, body: PhysicsBody2D) -> bool:
	var query := PhysicsShapeQueryParameters2D.new()
	query.collision_mask = PhysicsLayers.WORLD
	for owner_id in body.get_shape_owners():
		if body.is_shape_owner_disabled(owner_id):
			continue
		query.transform = body.global_transform * body.shape_owner_get_transform(owner_id)
		for index in range(body.shape_owner_get_shape_count(owner_id)):
			query.shape = body.shape_owner_get_shape(owner_id, index)
			query.exclude = []
			var hits := body.get_world_2d().direct_space_state.intersect_shape(query, 128)
			if hits.size() == 128:
				print("FAIL forest footprint query reached its result limit " + str(body.get_path()))
				return true
			var forest_hit := false
			var excluded: Array[RID] = []
			for hit in hits:
				if hit.collider == world.ground.north_forest or hit.collider == world.ground.south_forest:
					forest_hit = true
				else:
					excluded.append(hit.rid)
			if forest_hit:
				query.exclude = excluded
				var contacts := body.get_world_2d().direct_space_state.collide_shape(query, 128)
				if contacts.size() == 256:
					print("FAIL forest contact query reached its result limit " + str(body.get_path()))
					return true
				for pair in range(0, contacts.size(), 2):
					if contacts[pair].distance_squared_to(contacts[pair + 1]) > PENETRATION_EPSILON * PENETRATION_EPSILON:
						return true
	return false


func _resume_harvest(world: GameWorld, plant: BerryBush, key: String) -> bool:
	world.player.status.tick(1.0)
	var saved := world.to_dict()
	var captured := not saved.is_empty()
	if captured:
		captured = saved.player.status.action.get("target") == "template/" + key \
			and saved.player.status.action.get("remaining") == HarvestablePlant.HARVEST_SECONDS - 1.0
	world.player.status.cancel_action()
	if not captured:
		print("FOREST_HARVEST_RESTORE key=%s captured=false error=%s" % [key, world.save_error])
		return false
	var restored: bool = world.persistent_nodes.from_dict(saved.nodes) \
		and world.persistent_nodes.to_dict() == saved.nodes \
		and world.player.from_dict(saved.player, world.world_actions.resolve.bind(world, float(saved.player.status.values.thirst)))
	var events: Array = []
	var on_harvest := func(_actor: Node, item_id: int, quantity: int) -> void: events.append([item_id, quantity])
	plant.harvested.connect(on_harvest)
	var reserved: bool = restored and world.player.status.action_runner.active and not plant.can_harvest()
	world.player.status.tick(1.999)
	var waiting := events.is_empty() and plant.has_berries
	world.player.status.tick(0.001)
	world.player.status.tick(1.0)
	var completed := events.size() == 1 and not plant.has_berries and not world.player.status.action_runner.active
	plant.harvested.disconnect(on_harvest)
	print("FOREST_HARVEST_RESTORE key=%s captured=%s restored=%s reserved=%s waiting=%s completed_once=%s" % [
		key, captured, restored, reserved, waiting, completed])
	return captured and restored and reserved and waiting and completed


func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().process_frame
