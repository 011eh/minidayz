class_name WorldEvents
extends RefCounted

var _restoring := false

func to_dict(world: GameWorld, player_record: Dictionary, node_records: Dictionary) -> Dictionary:
	if _restoring or not _available(world) or world.bunker_host.transitioning or not world.airdrop_system.can_save() \
			or not WorldActionContext.is_live(world.player) or not SaveRecord.vector(player_record.get("position")):
		return {}
	var state := world.world_state.to_dict()
	var map := world.minimap_state.to_dict()
	var drops := world.airdrop_system.to_dict()
	if not WorldState.valid_record(state) or not world.minimap_state.valid_record(map) \
			or not world.airdrop_system.valid_record(drops):
		return {}
	if world.world_state.in_bunker:
		var entrance := world.get_node_or_null(world.world_state.entrance_path) as BunkerEntrance
		var key := WorldObjects.key_for(entrance, world)
		if not WorldActionContext.is_live(world.bunker_host.bunker) \
				or not world.bunker_host.bunker.is_ancestor_of(world.player) \
				or world.world_state.bunker_depth != world.ground.level \
				or not WorldActionContext.is_live(entrance) or world.persistent_nodes.node_for(key) != entrance \
				or not node_records.get(key) is Dictionary:
			return {}
		var record: Dictionary = node_records[key]
		if record.get("kind") != "bunker_entrance" or record.get("removed") != false \
				or not record.get("state") is Dictionary or not BunkerEntrance.valid_record(record.state):
			return {}
		var closed := record.duplicate(true)
		closed.state = {"discovered": entrance.discovered, "reopen_remaining": BunkerEntrance.REOPEN_SECONDS, "clock_error": 0.0}
		# A visit is ephemeral; normalize only copied records while the live player remains underground.
		player_record["position"] = state.surface_position.duplicate()
		node_records[key] = closed
		state.bunker_depth = 0
		state.entrance_path = ""
	var events := {"world_state": state, "minimap": map, "airdrop": drops}
	if WorldActionContext.is_live(world.island_boat):
		var boat_record := world.island_boat.to_dict()
		if not IslandBoat.valid_record(boat_record):
			return {}
		events["boat"] = boat_record
	if WorldActionContext.is_live(world.arrival_boat):
		var arrival_record := world.arrival_boat.to_dict()
		if not ArrivalBoat.valid_record(arrival_record) or world.ground.level <= 0 \
				or int(arrival_record.level) != world.ground.level - GameWorld.PREVIOUS_LEVEL_OFFSET:
			return {}
		events["arrival_boat"] = arrival_record
	return events

func can_restore(world: GameWorld, data: Dictionary) -> bool:
	if _restoring or not _available(world) or world.world_state.in_bunker or world.bunker_host.transitioning \
			or not SaveRecord.json_value(data) or not data.get("world_state") is Dictionary \
			or not data.get("minimap") is Dictionary or not data.get("airdrop") is Dictionary \
			or not world.world_state.can_restore(data.world_state) or data.world_state.bunker_depth != 0 \
			or not world.minimap_state.can_restore(data.minimap) or not world.airdrop_system.can_restore(data.airdrop):
		return false
	if data.has("boat"):
		if not data.boat is Dictionary or not IslandBoat.valid_record(data.boat):
			return false
		if not WorldActionContext.is_live(world.island_boat) \
				and (world.island_travel_enabled or world.ground.level >= GameWorld.LAST_LEVEL):
			return false
	if data.has("arrival_boat") and (not data.arrival_boat is Dictionary \
			or not ArrivalBoat.valid_record(data.arrival_boat) or world.ground.level <= 0 \
			or int(data.arrival_boat.level) != world.ground.level - GameWorld.PREVIOUS_LEVEL_OFFSET):
		return false
	if not data.world_state.entrance_path.is_empty():
		return world.get_node_or_null(NodePath(data.world_state.entrance_path)) is BunkerEntrance
	return true

func from_dict(world: GameWorld, data: Dictionary) -> bool:
	if not can_restore(world, data):
		return false
	_restoring = true
	var restored := world.airdrop_system.from_dict(data.airdrop, true) \
		and world.world_state.from_dict(data.world_state) and world.minimap_state.from_dict(data.minimap)
	if restored and data.has("boat") and WorldActionContext.is_live(world.island_boat):
		restored = world.island_boat.restore_state(data.boat)
	elif restored and WorldActionContext.is_live(world.island_boat):
		# A legacy world record has no departure-boat state. Reset the generated
		# boat so replaying that record cannot inherit a previous live-world state.
		restored = world.island_boat.restore_state({"repaired": false, "discovered": false})
	if restored and data.has("arrival_boat"):
		var arrival := world.arrival_boat
		if not WorldActionContext.is_live(arrival):
			arrival = preload("res://events/arrival_boat.tscn").instantiate() as ArrivalBoat
			arrival.name = &"ArrivalBoat"
			world.entities.add_child(arrival)
		arrival.setup(int(data.arrival_boat.level), Vector2(data.arrival_boat.position[0], data.arrival_boat.position[1]))
		world.arrival_boat = arrival
	elif restored and WorldActionContext.is_live(world.arrival_boat):
		world.arrival_boat.queue_free()
		world.arrival_boat = null
	_restoring = false
	return restored

static func _available(world: GameWorld) -> bool:
	return WorldActionContext.is_live(world) and (world.is_world_ready or world.is_world_prepared) and not world.restore_failed \
		and WorldActionContext.is_live(world.world_state) and WorldActionContext.is_live(world.minimap_state) \
		and WorldActionContext.is_live(world.airdrop_system) and WorldActionContext.is_live(world.bunker_host)
