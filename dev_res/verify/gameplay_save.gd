extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT := "res://dev_res/verify/out/save/"
const WIDE_SEED := -9223372036854775807
## 本项目物品 id 78：MRE Ration 1；id 79：MRE Ration 2。
const PROJECT_MRE_RATION_1 := 78
const PROJECT_MRE_RATION_2 := 79
## 本项目物品 id 47：Energy Drink。
const PROJECT_ENERGY_DRINK := 47

var _failed := false
var _name := ""

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	var entries := {
		"json_precise_atomic_file_replacement": _json_file,
		"json_nested_integer_and_float_numbers_have_stable_file_encoding": _json_numeric_round_trips,
		"json_invalid_values_and_cycles_preserve_file": _json_rejection,
		"json_missing_corrupt_and_non_object_files": _json_bad_files,
		"json_small_clock_compensations_have_stable_file_encoding": _json_small_floats,
		"json_invalid_precision_metadata_preserves_original_file": _json_precision_rejection,
		"config_complete_notification_and_atomic_rejection": _config,
		"clock_midnight_and_milestone_continuation": _clock,
		"clock_invalid_cursor_and_reentrant_restore": _clock_rejection,
		"weather_random_continuation_and_boundary": _weather,
		"weather_invalid_deadlines_and_reentrant_restore": _weather_rejection,
		"decimal_integer_boundaries_and_rng_validation": _integer_boundaries,
		"player_and_dropped_nested_items_two_file_round_trips": _player_round_trips,
		"player_idle_facing_and_weapon_pose_after_restore": _player_facing,
		"player_invalid_aggregate_preserves_live_data": _player_rejection,
		"player_consumption_continues_once_without_second_cost": _player_consumption,
		"ground_item_origin_and_fishing_random_stream": _ground_and_fishing,
		"loot_restored_search_and_initial_spawn_order": _loot_restore_order,
		"loot_timer_and_environment_random_continuation": _loot_clock_stream,
		"world_objects_stable_keys_and_atomic_invalid_records": _world_object_records,
		"world_objects_removed_nodes_stay_removed": _world_object_removal,
		"generated_world_nodes_restore_before_initial_loot": _generated_world_restore,
		"generated_world_invalid_state_reports_startup_failure": _generated_world_rejection,
		"harvest_and_special_site_nodes_two_file_round_trips": _harvest_node_round_trips,
		"crop_growth_cleanup_and_random_state_after_json": _crop_json_states,
		"pond_restore_before_tree_preserves_absence_and_random_stream": _pond_json_state,
		"pond_check_period_remainders_stay_restorable_after_time_steps": _pond_period,
		"coastal_json_records_validate_both_shores_before_commit": _coastal_json_state,
		"removed_parent_requires_removed_children_and_pending_free": _parent_removal,
		"template_structures_restore_silently_with_cleanup_and_deletion": _structure_records,
		"runtime_factories_and_full_transforms_two_file_round_trips": _runtime_round_trips,
		"runtime_invalid_factory_identity_state_and_pose_are_atomic": _runtime_rejection,
		"shrapnel_restores_unfired_batches_and_random_stream_without_replay": _shrapnel_restore,
		"runtime_planter_perks_and_unfinished_arming_rebind_to_player": _runtime_planter,
		"runtime_identity_continues_and_pending_triggers_refuse_snapshot": _runtime_identity,
		"runtime_ruins_idle_fire_and_finished_burst_file_round_trips": _runtime_terminal_states,
		"vehicle_player_driver_and_two_type_file_round_trips": _vehicle_round_trips,
		"vehicle_invalid_records_reject_before_any_creation": _vehicle_rejection,
		"vehicle_respawn_remainder_and_random_stream_continue_after_json": _vehicle_respawn_json,
		"vehicle_blocked_retry_and_unstarted_records_preserve_state": _vehicle_retry_json,
		"airdrop_all_groups_and_lifecycle_two_file_round_trips": _airdrop_round_trips,
		"airdrop_invalid_records_and_notification_reentry_are_atomic": _airdrop_rejection,
		"airdrop_shared_reclaim_and_fade_boundaries_after_json": _airdrop_boundaries,
		"airdrop_restored_contact_waits_for_activation_and_rolls_once": _airdrop_restored_contact,
		"event_components_validate_before_notify_and_preserve_discoveries": _event_components,
		"world_events_two_file_round_trips_and_invalid_aggregate": _world_event_round_trips,
		"bunker_surface_snapshot_preserves_all_three_live_visits": _bunker_surface_snapshot,
		"dropped_factory_nested_items_two_file_round_trips": _dropped_round_trips,
		"dropped_invalid_record_group_rejects_before_publication": _dropped_rejection,
		"dropped_action_materials_validate_all_records_before_publication": _dropped_action_rejection,
		"dropped_restore_notifications_cannot_reenter_factory": _dropped_reentry,
		"dropped_identity_follows_pickup_world_boundary_and_parent_lifetime": _dropped_lifetime,
		"dropped_capture_rejects_shared_cycles_and_inventory_owned_items": _dropped_live_rejection,
		"surface_services_complete_two_file_round_trips_and_random_continuation": _surface_round_trips,
		"surface_services_invalid_records_shores_and_reentry_preserve_state": _surface_rejection,
		"surface_services_lazy_state_and_deferred_timer_resume": _surface_activation,
		"complete_world_all_registered_states_two_file_round_trips": _complete_world_round_trips,
		"complete_world_invalid_preparation_and_staged_failure": _complete_world_rejection,
		"complete_world_consumption_restores_once_without_new_cost": _complete_world_consumption,
		"complete_world_harvest_uses_stable_target_and_resumes_reservation": _complete_world_harvest,
		"complete_world_driving_round_trip_preserves_driver_association": _complete_world_driving,
		"complete_world_bunker_snapshot_reloads_at_closed_surface_entrance": _complete_world_bunker,
		"complete_world_runtime_lighting_and_ground_source_policy": _complete_world_lighting,
	}
	var work_cases: Node = load("res://dev_res/verify/gameplay_saved_work.gd").new()
	add_child(work_cases)
	work_cases.register(self, entries)
	var slot_cases: Node = load("res://dev_res/verify/gameplay_save_slots.gd").new()
	add_child(slot_cases)
	slot_cases.register(self, entries)
	var stats_cases: Node = load("res://dev_res/verify/gameplay_stats.gd").new()
	add_child(stats_cases)
	stats_cases.register(self, entries)
	if args.has("--list"):
		var listed := 0
		for name in entries:
			if args.has("--case") and not args["--case"] in name:
				continue
			print("REGISTERED_CASE=" + name)
			listed += 1
		work_cases.free()
		slot_cases.free()
		stats_cases.free()
		return {"cases": listed, "failed": 0}
	var stats_before := Stats.to_dict()
	var config_before := GameConfig.to_dict()
	var clock_before := TimeSystem.to_dict()
	var weather_before := WeatherSystem.to_dict()
	var clock_processing_before := TimeSystem.is_physics_processing()
	var count := 0
	var failed := 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	for name in entries:
		if args.has("--case") and not args["--case"] in name:
			continue
		count += 1
		_name = name
		_failed = false
		await entries[name].call()
		for event in engine_log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "ENGINE " + event.message)
		failed += int(_failed)
		print("CASE=%s RESULT=%s" % [name, "FAIL" if _failed else "PASS"])
	GameConfig.from_dict(config_before)
	TimeSystem.from_dict(clock_before)
	WeatherSystem.from_dict(weather_before)
	Stats.bind_world(null)
	Stats.from_dict(stats_before)
	TimeSystem.set_physics_process(clock_processing_before)
	work_cases.free()
	slot_cases.free()
	stats_cases.free()
	return {"cases": count, "failed": failed + int(count == 0)}

func _check(value: bool, message: String) -> void:
	if not value:
		_failed = true
		print("FAIL %s %s" % [_name, message])

func _dropped_fixture(offset := Vector2.ZERO) -> Dictionary:
	var host := Node2D.new()
	host.position = offset
	add_child(host)
	var entities := Node2D.new()
	host.add_child(entities)
	var player := _new_player(entities)
	var service := LootService.new()
	host.add_child(service)
	service.bind_world(host, entities, [player], WIDE_SEED)
	service.set_physics_process(false)
	service.respawn_timer.stop()
	var baseline := WorldItem.create(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_WATER_BOTTLE))
	entities.add_child(baseline)
	baseline.global_position = Vector2(2200, 1700)
	return {"host": host, "entities": entities, "player": player, "service": service,
		"baseline": baseline, "registry": DroppedItems.new()}

func _dropped_populate(fixture: Dictionary) -> void:
	var data := _nested_inventory()
	for slot in [PlayerInventory.EquipmentType.BACKPACK, PlayerInventory.EquipmentType.MAIN_WEAPON]:
		var item: Item = data.equipment_slots[slot]
		_check(fixture.player.item_drop_target.drop_item(item, Vector2(123.125 + slot * 32, 456.5)), "drop independent complete item instance")
	var nodes: Array[WorldItem] = []
	for node in fixture.entities.get_children():
		if node is WorldItem and node.source == WorldItem.Source.PLAYER:
			nodes.append(node)
	_check(nodes.size() == 2, "one nested Mountain Backpack and one loaded M4 Carbine are dropped")
	for index in nodes.size():
		nodes[index].persistent_id = str(index + 1).repeat(WorldItem.PERSISTENT_ID_BYTES * 2)
	_check(fixture.registry.capture(fixture.entities, fixture.service), "capture player drops in the actual entities boundary")

func _dropped_round_trips() -> void:
	var fixture := _dropped_fixture()
	_dropped_populate(fixture)
	var expected: Dictionary = fixture.registry.to_dict()
	_check(expected.items.size() == 2 and fixture.baseline.persistent_id.is_empty(), "service baseline is excluded and receives no persistent identity")
	for iteration in range(2):
		var path := OUTPUT + "dropped-factory-%d.json" % iteration
		_check(JsonStore.write_record(path, expected) == OK, "write complete independent dropped item trees")
		var bytes := FileAccess.get_file_as_bytes(path)
		fixture.host.free()
		var loaded := JsonStore.read_record(path)
		_check(loaded.error == OK, "read dropped trees after releasing their old scene")
		if loaded.error != OK: return
		fixture = _dropped_fixture(Vector2(10, -20))
		var random_before: Dictionary = SaveRecord.rng_to_dict(fixture.service.rng)
		_check(fixture.registry.from_dict(loaded.data, fixture.entities, fixture.service), "trusted factory restores the complete group")
		var inventory := InventoryData.new()
		for record in expected.items:
			var node: WorldItem = fixture.registry.node_for(record.persistent_id)
			_check(node != null and node.source == WorldItem.Source.PLAYER \
				and node.global_position == Vector2(record.position[0], record.position[1]), "stable identity and global position survive translated parents")
			if node == null: continue
			var slot := PlayerInventory.EquipmentType.BACKPACK if node.instance is Gear else PlayerInventory.EquipmentType.MAIN_WEAPON
			inventory.equipment_slots[slot] = node.instance
			_check(PlayerInventory.get_inventory_owner(node.instance) == null and not fixture.player.inventory.contains_instance(node.instance), "restored ground instance has no inventory owner")
		_assert_nested_inventory(inventory)
		_check(fixture.service.metrics().ground_items == 3 and fixture.service.metrics().peak_ground_items == 3 \
			and SaveRecord.rng_to_dict(fixture.service.rng) == random_before \
			and fixture.baseline.source == WorldItem.Source.SERVICE and fixture.baseline.persistent_id.is_empty(),
			"factory adds exactly two nodes without rerolling or duplicating the service baseline")
		var actual: Dictionary = fixture.registry.to_dict()
		_check(_canonical(actual) == _canonical(expected) and JsonStore.write_record(path, actual) == OK \
			and FileAccess.get_file_as_bytes(path) == bytes, "all quantities, portions, nested slots, ammunition and identities retain identical bytes")
		_check(fixture.registry.capture(fixture.entities, fixture.service) and fixture.registry.capture(fixture.entities, fixture.service) \
			and fixture.service.metrics().ground_items == 3 and _canonical(fixture.registry.to_dict()) == _canonical(expected), "repeated captures are idempotent and do not register another node")
		print("DROPPED_SAVE_ROUND=%d PLAYER_ITEMS=2 SERVICE_ITEMS=1 RNG_UNCHANGED=true BYTES_IDENTICAL=true" % (iteration + 1))
	fixture.host.free()

func _dropped_rejection() -> void:
	var source := _dropped_fixture()
	_dropped_populate(source)
	var expected: Dictionary = source.registry.to_dict()
	source.host.free()
	var fixture := _dropped_fixture()
	var children_before: Array = fixture.entities.get_children()
	var metrics_before: Dictionary = fixture.service.metrics()
	var rng_before: Dictionary = SaveRecord.rng_to_dict(fixture.service.rng)
	for mutation in ["missing_items", "items_not_array", "extra_group_key", "not_record", "missing_field", "extra_field", "empty_identity",
		"short_identity", "uppercase_identity", "signed_identity", "non_hex_identity", "duplicate_identity", "service_source", "invalid_source", "fractional_source",
		"invalid_position", "overflow_position", "missing_item", "unknown_project_item", "invalid_quantity", "invalid_water",
		"shared_root", "shared_nested_item", "shared_loaded_ammo", "cyclic_item", "player_pocket"]:
		var bad := expected.duplicate(true)
		match mutation:
			"missing_items": bad.erase("items")
			"items_not_array": bad["items"] = {}
			"extra_group_key": bad["unknown"] = true
			"not_record":
				var records: Array = [bad.items[0], null]
				bad["items"] = records
			"missing_field": bad.items[1].erase("position")
			"extra_field": bad.items[1]["scene"] = "res://unknown_scene.tscn"
			"empty_identity": bad.items[1].persistent_id = ""
			"short_identity": bad.items[1].persistent_id = "123"
			"uppercase_identity": bad.items[1].persistent_id = "A".repeat(WorldItem.PERSISTENT_ID_BYTES * 2)
			"signed_identity": bad.items[1].persistent_id = "-" + "1".repeat(WorldItem.PERSISTENT_ID_BYTES * 2 - 1)
			"non_hex_identity": bad.items[1].persistent_id = "z".repeat(WorldItem.PERSISTENT_ID_BYTES * 2)
			"duplicate_identity": bad.items[1].persistent_id = bad.items[0].persistent_id
			"service_source": bad.items[1].source = WorldItem.Source.SERVICE
			"invalid_source": bad.items[1].source = -1
			"fractional_source": bad.items[1].source = 0.5
			"invalid_position": bad.items[1].position = [1.0]
			"overflow_position": bad.items[1].position = [1e300, 0.0]
			"missing_item": bad.items[1].erase("item")
			"unknown_project_item": bad.items[1].item.id = PlayerRecord.MAX_PROJECT_ITEM_ID
			"invalid_quantity": bad.items[0].item.slots[0].slots[0].number = 0
			"invalid_water": bad.items[0].item.slots[0].slots[0].water_remaining = 101.0
			"shared_root": bad.items[1]["item"] = bad.items[0].item
			"shared_nested_item": bad.items[0].item.slots[0].slots[1] = bad.items[0].item.slots[0].slots[0]
			"shared_loaded_ammo": bad.items[0].item.slots[2] = bad.items[1].item.round
			"cyclic_item": bad.items[0].item.slots[0].slots[0] = bad.items[0].item
			"player_pocket": bad.items[1]["item"] = {"type": "player_pocket"}
		_check(not fixture.registry.from_dict(bad, fixture.entities, fixture.service), "invalid dropped group refused: " + mutation)
		_check(fixture.entities.get_children() == children_before and fixture.service.metrics() == metrics_before \
			and SaveRecord.rng_to_dict(fixture.service.rng) == rng_before, "no publication, peak count or RNG changes for " + mutation)
		if mutation == "cyclic_item": bad.items[0].item.slots[0].slots[0] = null
	var foreign := _dropped_fixture()
	_check(not fixture.registry.from_dict(expected, fixture.entities, foreign.service) \
		and fixture.entities.get_children() == children_before, "a different world's service cannot restore these entities")
	foreign.host.free()
	_check(fixture.registry.from_dict(expected, fixture.entities, fixture.service), "valid group still restores after every invalid attempt")
	var populated: Array = fixture.entities.get_children()
	_check(not fixture.registry.from_dict(expected, fixture.entities, fixture.service) and fixture.entities.get_children() == populated, "factory requires an empty player-drop population and never duplicates a load")
	fixture.host.free()

func _dropped_action_rejection() -> void:
	var source := _dropped_fixture()
	_dropped_populate(source)
	var matches := ItemCreator.create_from_resource(CampfireProvider.MATCHES) as NumberItem
	matches.number = 3
	var material := WorldItem.create(matches)
	source.entities.add_child(material)
	material.global_position = source.player.global_position
	var sources := {"item": source.player.inventory.item_actions.describe_item_source(matches)}
	_check(not sources.item.is_empty() and source.registry.capture(source.entities, source.service, sources),
		"capture exact service action material alongside unrelated player drops")
	var expected: Dictionary = source.registry.to_dict()
	_check(expected.get("action_items", []).size() == 1 and expected.items.size() == 2,
		"only the necessary service stack enters action materials")
	if not expected.has("action_items"):
		source.host.free()
		return
	source.host.free()
	var fixture := _dropped_fixture()
	var children: Array = fixture.entities.get_children()
	var metrics: Dictionary = fixture.service.metrics()
	var random: Dictionary = SaveRecord.rng_to_dict(fixture.service.rng)
	for mutation in ["empty_actions", "actions_not_array", "missing_identity", "extra_field", "wrong_source",
		"missing_item", "changed_quantity", "unreferenced_identity", "duplicate_action", "duplicate_cross_group",
		"shared_cross_group_item", "invalid_position", "overflow_position", "missing_required_material", "unknown_project_item"]:
		var bad := expected.duplicate(true)
		var action_sources := sources.duplicate(true)
		match mutation:
			"empty_actions": bad.action_items = []
			"actions_not_array": bad.action_items = {}
			"missing_identity": bad.action_items[0].erase("persistent_id")
			"extra_field": bad.action_items[0]["unknown"] = true
			"wrong_source": bad.action_items[0].source = WorldItem.Source.PLAYER
			"missing_item": bad.action_items[0].erase("item")
			"changed_quantity": bad.action_items[0].item.number = 2
			"unreferenced_identity": bad.action_items[0].persistent_id = "a".repeat(WorldItem.PERSISTENT_ID_BYTES * 2)
			"duplicate_action": bad.action_items.append(bad.action_items[0].duplicate(true))
			"duplicate_cross_group": bad.items.append(bad.action_items[0].duplicate(true))
			"shared_cross_group_item": bad.items[0].item = bad.action_items[0].item
			"invalid_position": bad.action_items[0].position = [0.0]
			"overflow_position": bad.action_items[0].position = [1e300, 0.0]
			"missing_required_material": bad.erase("action_items")
			"unknown_project_item":
				bad.action_items[0].item.id = PlayerRecord.MAX_PROJECT_ITEM_ID
				action_sources.item.item_state.id = PlayerRecord.MAX_PROJECT_ITEM_ID
		_check(not fixture.registry.from_dict(bad, fixture.entities, fixture.service, action_sources),
			"invalid action material group is rejected: " + mutation)
		_check(fixture.entities.get_children() == children and fixture.service.metrics() == metrics \
			and SaveRecord.rng_to_dict(fixture.service.rng) == random and fixture.registry.to_dict().is_empty(),
			"failed action material load publishes nothing and preserves counts, registry and random stream: " + mutation)
	_check(not fixture.registry.from_dict(expected, fixture.entities, fixture.service),
		"service material cannot load without an active action reference")
	_check(fixture.registry.from_dict(expected, fixture.entities, fixture.service, sources),
		"valid mixed player and service group still restores after all rejected records")
	var restored: WorldItem = fixture.registry.node_for(sources.item.persistent_id)
	_check(restored != null and restored.source == WorldItem.Source.SERVICE and restored.instance.number == 3 \
		and fixture.registry.to_dict() == expected and SaveRecord.rng_to_dict(fixture.service.rng) == random,
		"restored material keeps its identity, service origin and three matches without random draws")
	_check(fixture.registry.capture(fixture.entities, fixture.service) and not fixture.registry.to_dict().has("action_items") \
		and fixture.registry.to_dict().items.size() == 2,
		"ending the action reference excludes its service stack while retaining both player drops")
	fixture.host.free()

func _dropped_reentry() -> void:
	var source := _dropped_fixture()
	_dropped_populate(source)
	var expected: Dictionary = source.registry.to_dict()
	source.host.free()
	var fixture := _dropped_fixture()
	var published: Array = []
	var listener := func(node: Node):
		if node is WorldItem and fixture.entities.is_ancestor_of(node):
			published.append(node)
			_check(fixture.registry.to_dict().is_empty() and not fixture.registry.capture(fixture.entities, fixture.service) \
				and not fixture.registry.from_dict(expected, fixture.entities, fixture.service) \
				and fixture.registry.node_for(node.persistent_id) == null, "publication listener cannot snapshot, capture, resolve or nest a restore")
	get_tree().node_added.connect(listener)
	_check(fixture.registry.from_dict(expected, fixture.entities, fixture.service), "publish validated nodes while the group is guarded")
	get_tree().node_added.disconnect(listener)
	_check(published.size() == 2 and _canonical(fixture.registry.to_dict()) == _canonical(expected) \
		and fixture.service.metrics().ground_items == 3, "one automatic registration for each fully prepared node")
	fixture.host.free()

func _dropped_lifetime() -> void:
	var fixture := _dropped_fixture()
	_check(fixture.baseline.collect(fixture.player.inventory), "pick up the service Water Bottle")
	var bottle: Item = fixture.player.inventory.find_item(ItemTestIds.PROJECT_WATER_BOTTLE)
	fixture.player.inventory.drop_to_world(bottle)
	_check(fixture.registry.capture(fixture.entities, fixture.service), "capture picked then redropped service Water Bottle as a player drop")
	var saved: Dictionary = fixture.registry.to_dict()
	_check(saved.items.size() == 1 and saved.items[0].source == WorldItem.Source.PLAYER \
		and DroppedItems.valid_id(saved.items[0].persistent_id), "conversion has one canonical stable ground identity")
	var id: String = saved.items[0].persistent_id
	var node: WorldItem = fixture.registry.node_for(id)
	_check(node != null and node.instance == bottle, "persistent identity resolves the original instance")
	var foreign := _dropped_fixture()
	fixture.entities.remove_child(node)
	foreign.entities.add_child(node)
	_check(fixture.registry.node_for(id) == null and fixture.registry.to_dict().items.is_empty(), "migrated node is absent from the original world's identity table")
	foreign.entities.remove_child(node)
	fixture.entities.add_child(node)
	var parent := Node2D.new()
	fixture.entities.add_child(parent)
	fixture.entities.remove_child(node)
	parent.add_child(node)
	_check(fixture.registry.node_for(id) == node, "identity does not depend on parent node name or path")
	parent.queue_free()
	_check(fixture.registry.node_for(id) == null and fixture.registry.to_dict().items.is_empty(), "queued parent invalidates its still-live descendant before physical deletion")
	foreign.host.free()
	fixture.host.free()

func _dropped_live_rejection() -> void:
	var fixture := _dropped_fixture()
	_dropped_populate(fixture)
	var expected: Dictionary = fixture.registry.to_dict()
	var bag_node: WorldItem = fixture.registry.node_for(expected.items[0].persistent_id)
	var weapon_node: WorldItem = fixture.registry.node_for(expected.items[1].persistent_id)
	var bag := bag_node.instance as Gear
	var nested := bag.slots[0] as Gear
	var original_child: Item = nested.slots[1]
	nested.slots[1] = nested.slots[0]
	_check(not fixture.registry.capture(fixture.entities, fixture.service) and fixture.registry.to_dict().is_empty(), "shared nested live item refuses serialization")
	nested.slots[1] = original_child
	bag.slots[2] = bag
	_check(not fixture.registry.capture(fixture.entities, fixture.service), "cyclic live item tree is rejected before dictionary serialization")
	bag.slots[2] = null
	var duplicate := WorldItem.create(weapon_node.instance)
	duplicate.source = WorldItem.Source.PLAYER
	fixture.entities.add_child(duplicate)
	_check(not fixture.registry.capture(fixture.entities, fixture.service) and duplicate.persistent_id.is_empty(), "shared ground instance fails before assigning a new identity")
	fixture.entities.remove_child(duplicate)
	duplicate.free()
	duplicate = WorldItem.create(ItemCreator.from_dict(weapon_node.instance.to_dict()))
	duplicate.source = WorldItem.Source.PLAYER
	duplicate.persistent_id = weapon_node.persistent_id
	fixture.entities.add_child(duplicate)
	_check(not fixture.registry.capture(fixture.entities, fixture.service), "different live instances cannot claim the same persistent identity")
	fixture.entities.remove_child(duplicate)
	duplicate.free()
	var ammo_node := WorldItem.create((weapon_node.instance as RangedWeapon).round)
	ammo_node.source = WorldItem.Source.PLAYER
	fixture.entities.add_child(ammo_node)
	_check(not fixture.registry.capture(fixture.entities, fixture.service), "loaded ammunition cannot also appear as a separate ground instance")
	fixture.entities.remove_child(ammo_node)
	ammo_node.free()
	_check(fixture.registry.capture(fixture.entities, fixture.service) \
		and _canonical(fixture.registry.to_dict()) == _canonical(expected), "failed captures preserve the original identities and complete recoverable item state")
	_check(fixture.player.inventory.store_item(original_child), "give the player a nested source item for foreign-ownership preflight")
	_check(not fixture.registry.capture(fixture.entities, fixture.service), "ground trees cannot duplicate a child already owned by an inventory")
	fixture.host.free()

func _freeze_complete_world(world: GameWorld) -> void:
	world._suspend_player_ticks(world.player)
	world.persistent_nodes.suspend_ticks()
	world.surface_services.suspend_ticks(world)
	world.airdrop_system.set_physics_process(false)
	world.vehicle_spawner.set_physics_process(false)
	world.creature_spawner.set_physics_process(false)
	for node in world.entities.get_children():
		if node is CreatureBody or node is DrivableVehicle:
			node.set_physics_process(false)

func _complete_world(record: Dictionary = {}) -> GameWorld:
	TimeSystem.set_physics_process(false)
	if record.is_empty():
		GameConfig.map_seed = 1
		GameConfig.level = 3
	else:
		_check(GameConfig.from_dict(record.config), "restore configuration before world generation")
	var world := load("res://world.tscn").instantiate() as GameWorld
	world.world_ready.connect(_freeze_complete_world.bind(world))
	if not record.is_empty():
		_check(world.from_dict(record.world), "prepare copied full world before entering tree")
	add_child(world)
	for frame in range(90):
		if world.is_world_ready or world.is_world_prepared or world.restore_failed: break
		await _frames(1)
	if not record.is_empty() and not world.restore_failed:
		_check(world.is_world_prepared and not world.is_world_ready and not world.player.input_enabled,
			"generation does not publish ready or input before the full restore")
		_check(GameConfig.from_dict(record.config) and TimeSystem.from_dict(record.clock) and WeatherSystem.from_dict(record.weather),
			"restore density and time/weather after world object preparation")
		_check(await world.finish_start(), "finish restores player and driver before enabling clocks and contacts")
	_check(world.is_world_ready and not world.restore_failed, "full world reaches ready state")
	return world

func _complete_snapshot(world: GameWorld) -> Dictionary:
	return {"config": GameConfig.to_dict(), "clock": TimeSystem.to_dict(), "weather": WeatherSystem.to_dict(), "world": world.to_dict()}

func _complete_world_round_trips() -> void:
	var world := await _complete_world()
	_check(world.player.inventory.replace_data(_nested_inventory()), "full world has recursive inventory and loaded weapon")
	world.player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
	var status: Dictionary = world.player.status.to_dict()
	status.values = {"health": 61.5, "hunger": 71.25, "thirst": 22.5, "temperature": 55.0,
		"radiation": 37.5, "is_sick": true, "is_bleeding": true, "bleed_remaining": 14.25}
	status.status_remaining = 0.75
	status.infection_remaining = 3.5
	status.vitamin_remaining = 6.25
	status.vitamin_elapsed = 1.5
	_check(world.player.status.from_dict(status), "independent injury and active status fractions")
	var progression := {"experience": 816, "learned": ["runner", "metabolism", "eye", "farmer"],
		"bought_count": 2, "passive_elapsed": 9.5, "energy_remaining": 4.25, "notification_shown": true}
	_check(world.player.progression.from_dict(progression), "independent six progression fields")
	world.player.last_direction = Vector2(-0.6, 0.8)
	_check(world.surface_services.from_dict(world, _surface_record(), true), "full world includes all surface service streams and deadlines")
	var runtime_fixture := _runtime_fixture()
	var runtime: Dictionary = runtime_fixture.registry.to_dict()
	runtime_fixture.host.free()
	_check(world.runtime_objects.from_dict(runtime, world.entities, world.player), "full world includes all trusted runtime factories")
	var bag: Item = _nested_inventory().equipment_slots[PlayerInventory.EquipmentType.BACKPACK]
	_check(world.player.item_drop_target.drop_item(bag, Vector2(8700.25, 9300.5)), "full world includes recursive dropped gear and independent portions")
	var nodes := world.persistent_nodes.to_dict()
	var changed := {}
	for key in nodes:
		var entry: Dictionary = nodes[key]
		if changed.has(entry.kind): continue
		match entry.kind:
			"door": entry.state.opened = true
			"search": entry.state = {"searched": true, "used": true}
			"tree": entry.state = {"hp": 1, "felled": false}
			"berry_bush": entry.state.has_berries = false
			"water_pump": entry.state.water = 37.5
			_: continue
		changed[entry.kind] = key
	_check(changed.size() == 5 and world.persistent_nodes.from_dict(nodes), "full world includes changed doors, searches, trees, berries and pumps")
	_check(world.minimap_state.from_dict(_all_scanned_wrecks(world)), "full world includes all radio discoveries")
	world.airdrop_system.drop(Vector2(8300.25, 8100.5), AirdropTable.DropGroup.NORMAL)
	var vehicle := world.vehicle_spawner.vehicles()[0]
	var vehicle_state := vehicle.to_dict()
	vehicle_state.health = 77.5
	vehicle_state.fuel = 19.25
	_check(vehicle.from_dict(vehicle_state), "full world includes independent vehicle damage and fuel")
	TimeSystem.reset_run(1439, 7)
	TimeSystem.advance(1.625)
	WeatherSystem.set_weather(true, GameWeather.Precipitation.RAIN)
	GameConfig._density = GameConfig.SurvivalDensity.MID
	var expected := _complete_snapshot(world)
	_check(not expected.world.is_empty(), "full world snapshot is restorable: " + world.save_error)
	var path := OUTPUT + "complete_world.json"
	_check(JsonStore.write_record(path, expected) == OK, "write full world file before release")
	var bytes := FileAccess.get_file_as_bytes(path)
	for round_index in range(2):
		world.bind_player(null)
		world.free()
		await _frames(2)
		var loaded := JsonStore.read_record(path)
		_check(loaded.error == OK, "read full world after actual scene release")
		world = await _complete_world(loaded.data)
		var actual := _complete_snapshot(world)
		_check(actual == expected, "every full world field equals the saved nondefault record")
		_assert_nested_inventory(world.player.inventory.data)
		_check(world.player.status.to_dict() == status and world.player.progression.to_dict() == progression \
			and world.player.movement_speed() == 135.0, "independent injury, progression and active speed survive full world load")
		_check(GameConfig._density == GameConfig.SurvivalDensity.MID and TimeSystem.day_count == 8 \
			and TimeSystem.total_minutes == 0 and WeatherSystem.is_raining, "saved density, midnight and rain are not reinitialized")
		_check(actual.world.runtime == runtime and actual.world.dropped.items.size() == 1 \
			and actual.world.nodes == nodes and actual.world.events.minimap.scanned_wrecks.size() == 10,
			"runtime factories, full dropped tree, templates and discoveries survive both loads")
		_check(JsonStore.write_record(path, actual) == OK and FileAccess.get_file_as_bytes(path) == bytes,
			"full world file remains byte identical")
		print("COMPLETE_WORLD_ROUND=%d ALL_FIELDS_EQUAL=true BYTES_IDENTICAL=true" % (round_index + 1))
	world.player.progression.tick(4.249)
	_check(world.player.movement_speed() == 135.0, "aggregate drink boost remains before deadline")
	world.player.progression.tick(0.001)
	_check(world.player.movement_speed() == 110.0, "aggregate drink boost expires at its saved deadline")
	world.bind_player(null)
	world.free()
	await _frames(2)

func _complete_world_rejection() -> void:
	var source := await _complete_world()
	var expected := _complete_snapshot(source)
	var prepared := load("res://world.tscn").instantiate() as GameWorld
	for mutation in ["seed", "level", "player", "section", "service"]:
		var bad: Dictionary = expected.world.duplicate(true)
		match mutation:
			"seed": bad.seed = "999"
			"level": bad.level = 1
			"player": bad.player.position = [1e39, 0.0]
			"section": bad.runtime = []
			"service": bad.services.loot.rng.state = "9223372036854775808"
		_check(not prepared.from_dict(bad) and prepared.pending_nodes.is_empty() and not prepared.deferred_start,
			"invalid full record does not prepare or mutate the active world " + mutation)
	_check(_complete_snapshot(source) == expected and not source.from_dict(expected.world), "active world rejects aggregate replacement")
	var bad: Dictionary = expected.world.duplicate(true)
	bad.runtime.objects = [{"id": "runtime_1", "factory": "unregistered"}]
	_check(prepared.from_dict(bad), "defer map-dependent validation to temporary world")
	var failures: Array[String] = []
	var readies: Array[bool] = []
	prepared.world_failed.connect(func(message): failures.append(message))
	prepared.world_ready.connect(func(): readies.append(true))
	add_child(prepared)
	for frame in range(90):
		if prepared.restore_failed: break
		await _frames(1)
	_check(prepared.restore_failed and failures.size() == 1 and readies.is_empty() and not prepared.player.input_enabled,
		"invalid runtime aggregate reports failure without ready or gameplay input")
	_check(source.player.status.to_dict() == expected.world.player.status, "failed staging leaves original player intact")
	prepared.bind_player(null)
	prepared.free()
	source.bind_player(null)
	source.free()
	await _frames(2)

func _complete_world_consumption() -> void:
	var world := await _complete_world()
	var status: Dictionary = world.player.status.to_dict()
	status.values.health = 45.0
	status.action = {"kind": "item", "id": PROJECT_ENERGY_DRINK, "intent": PlayerStatus.ItemUseKind.CONSUME,
		"portion": 1.0, "remaining": 0.125, "interrupt_on_hit": false}
	_check(world.player.status.from_dict(status), "save an already paid consumption near completion")
	var expected := _complete_snapshot(world)
	world.bind_player(null)
	world.free()
	await _frames(2)
	world = await _complete_world(expected)
	var notifications: Array = []
	world.player.status.consumption_finished.connect(func(project_item_id, _portion): notifications.append(project_item_id))
	var inventory := world.player.inventory.data.to_dict()
	world.player.status.tick(0.124)
	_check(notifications.is_empty() and world.player.status.action_runner.active, "loaded consumption keeps the saved remainder")
	world.player.status.tick(0.001)
	world.player.status.tick(0.125)
	_check(notifications == [PROJECT_ENERGY_DRINK] and not world.player.status.action_runner.active \
		and world.player.inventory.data.to_dict() == inventory, "loaded consumption completes exactly once with no repeated inventory cost")
	world.bind_player(null)
	world.free()
	await _frames(2)

func _complete_world_harvest() -> void:
	var world := await _complete_world()
	var plant: BerryBush
	for key in world.persistent_nodes.to_dict():
		var node := world.persistent_nodes.node_for(key)
		if node is BerryBush:
			plant = node
			break
	_check(plant != null, "actual generated world contains a berry harvest target")
	plant.has_berries = true
	world.player.global_position = plant.global_position
	await _frames(3)
	_check(plant.harvest(world.player), "start a real timed harvest before save")
	world.player.status.tick(1.0)
	var expected := _complete_snapshot(world)
	_check(not expected.world.is_empty() and expected.world.player.status.action.target.begins_with("template/"),
		"harvest saves a stable template key instead of an absolute scene path")
	world.bind_player(null)
	world.free()
	await _frames(2)
	world = await _complete_world(expected)
	var key: String = expected.world.player.status.action.target
	plant = world.world_actions.target_for(key, world) as BerryBush
	var events: Array = []
	plant.harvested.connect(func(_actor, id, quantity): events.append([id, quantity]))
	_check(world.player.status.action_runner.active and not plant.can_harvest(), "load restores target reservation without starting a new action")
	world.player.status.tick(1.999)
	_check(events.is_empty() and plant.has_berries, "restored harvest does not complete before its saved deadline")
	world.player.status.tick(0.001)
	world.player.status.tick(1.0)
	_check(events.size() == 1 and not plant.has_berries and not world.player.status.action_runner.active,
		"restored harvest applies one yield and one resource cost")
	world.bind_player(null)
	world.free()
	await _frames(2)

func _complete_world_driving() -> void:
	var world := await _complete_world()
	var car := world.vehicle_spawner.vehicles()[0]
	world.player.global_position = car.global_position
	_check(car.enter(world.player), "enter the actual generated vehicle before saving")
	var expected := _complete_snapshot(world)
	_check(not expected.world.is_empty() and expected.world.vehicles.driver_spawn_id == String(car.spawn_id), "full snapshot saves the driving association")
	var path := OUTPUT + "complete_driving.json"
	_check(JsonStore.write_record(path, expected) == OK, "write full driving world")
	var bytes := FileAccess.get_file_as_bytes(path)
	for round_index in range(2):
		world.bind_player(null)
		world.free()
		await _frames(2)
		world = await _complete_world(JsonStore.read_record(path).data)
		car = world.vehicle_spawner.vehicle_for(StringName(expected.world.vehicles.driver_spawn_id))
		_check(world.player.is_driving() and world.player.vehicle == car and car.driver == world.player,
			"new player and new trusted vehicle restore the same association")
		var actual := _complete_snapshot(world)
		_check(actual == expected and JsonStore.write_record(path, actual) == OK and FileAccess.get_file_as_bytes(path) == bytes,
			"driving full world survives release and remains byte identical")
	world.bind_player(null)
	world.free()
	await _frames(2)

func _complete_world_bunker() -> void:
	var world := await _complete_world()
	var entrance: BunkerEntrance
	for site in world.event_sites:
		if site is BunkerEntrance: entrance = site
	world.player.global_position = entrance.global_position
	await _frames(4)
	entrance.request_entry(world.player)
	world.bunker_host.dialog.button_action()
	for frame in range(120):
		if not world.bunker_host.transitioning: break
		await _frames(1)
	_check(world.world_state.in_bunker and not world.bunker_host.transitioning, "full world snapshot starts in an actual bunker visit")
	var player_before := world.player.to_dict()
	var state_before := world.world_state.to_dict()
	var surface := world.world_state.surface_position
	var key := WorldObjects.key_for(entrance, world)
	var expected := _complete_snapshot(world)
	_check(not expected.world.is_empty() and expected.world.player.position == [surface.x, surface.y] \
		and expected.world.events.world_state.bunker_depth == 0 and expected.world.nodes[key].state.reopen_remaining == BunkerEntrance.REOPEN_SECONDS,
		"full snapshot normalizes only saved player position and entrance closure")
	_check(world.player.to_dict() == player_before and world.world_state.to_dict() == state_before and not world.entities.can_process(),
		"full save leaves the live underground visit and surface pause intact")
	var path := OUTPUT + "complete_bunker.json"
	_check(JsonStore.write_record(path, expected) == OK, "write full normalized bunker file")
	var bytes := FileAccess.get_file_as_bytes(path)
	world.bind_player(null)
	world.free()
	await _frames(2)
	world = await _complete_world(JsonStore.read_record(path).data)
	entrance = world.persistent_nodes.node_for(key) as BunkerEntrance
	_check(not world.world_state.in_bunker and world.bunker_host.bunker == null and world.player.global_position == surface \
		and world.entities.can_process() and entrance.reopen_remaining == BunkerEntrance.REOPEN_SECONDS,
		"load creates a surface player beside the closed entrance with surface services active")
	var actual := _complete_snapshot(world)
	_check(actual == expected and JsonStore.write_record(path, actual) == OK and FileAccess.get_file_as_bytes(path) == bytes,
		"normalized complete bunker file remains byte identical")
	world.bind_player(null)
	world.free()
	await _frames(2)

func _complete_world_lighting() -> void:
	for source_kind in ["inventory", "player_ground", "service_ground"]:
		var world := await _complete_world()
		var fire := load("res://deploy/campfire.tscn").instantiate() as Campfire
		fire.position = world.entities.to_local(world.player.global_position)
		world.entities.add_child(fire)
		fire.set_physics_process(false)
		var matches := ItemCreator.create_from_resource(CampfireProvider.MATCHES) as NumberItem
		matches.number = 3
		if source_kind == "inventory":
			_check(world.player.inventory.store_item(matches), "store matches for lighting")
		elif source_kind == "player_ground":
			_check(world.player.item_drop_target.drop_item(matches, world.player.global_position), "drop player-owned matches for lighting")
		else:
			var ground_item := WorldItem.create(matches)
			world.entities.add_child(ground_item)
			ground_item.global_position = world.player.global_position
		await _frames(3)
		var service := world.player.inventory.item_actions
		var provider := service._find_provider(&"campfire_lighting") as CampfireProvider
		provider.execute(matches, service.create_context(world.inventory_ui), [fire])
		_check(world.player.status.action_runner.active, "start real lighting using " + source_kind)
		world.player.status.tick(1.0)
		var expected := _complete_snapshot(world)
		if source_kind == "service_ground":
			_check(not expected.world.is_empty(), "active lighting retains its exact service ground material in the snapshot")
			if expected.world.is_empty():
				world.bind_player(null)
				world.free()
				await _frames(2)
				continue
		_check(not expected.world.is_empty() and expected.world.player.status.action.target.begins_with("runtime/"),
			"runtime lighting saves a stable target and exact source")
		world.bind_player(null)
		world.free()
		await _frames(2)
		world = await _complete_world(expected)
		fire = world.world_actions.target_for(expected.world.player.status.action.target, world) as Campfire
		service = world.player.inventory.item_actions
		matches = service.resolve_item_source(expected.world.player.status.action.sources.item) as NumberItem
		_check(world.player.status.action_runner.active and matches != null and matches.number == 3 \
			and not world.player.has_node(^"LightingSound"), "restored lighting resumes without paying matches or replaying the start sound")
		world.player.status.tick(1.999)
		_check(matches.number == 3 and fire.burn_remaining == 0.0, "lighting waits for the saved remainder")
		world.player.status.tick(0.001)
		world.player.status.tick(1.0)
		_check(matches.number == 2 and fire.burn_remaining == Campfire.BURN_SECONDS \
			and not world.player.status.action_runner.active, "loaded lighting consumes one match and ignites exactly once")
		world.bind_player(null)
		world.free()
		await _frames(2)

func _airdrop_fixture(all_groups := true) -> Dictionary:
	var host := Node2D.new()
	host.position = Vector2(130, 270)
	add_child(host)
	var actor := _new_player(host)
	actor.global_position = Vector2(-4000, -3000)
	var service := LootService.new()
	host.add_child(service)
	service.bind_world(host, host, [actor], 42)
	service.respawn_timer.stop()
	var system := AirdropSystem.new()
	host.add_child(system)
	system.setup(service, 42)
	system.set_physics_process(false)
	if all_groups:
		for group in AirdropTable.DropGroup.values():
			_check(system.register_table(group, AirdropSystem.DEFAULT_TABLE), "register a trusted table for every crate appearance")
	return {"host": host, "player": actor, "service": service, "system": system}

func _airdrop_record() -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = WIDE_SEED
	random.randi()
	var ages := [1.5, 3.125, 303.25, 610.75, 310.0, 4.5, 680.125, 100.0]
	var crates: Array = []
	var groups: Array = AirdropTable.DropGroup.values()
	for index in groups.size():
		crates.append({"crate_id": index + 1, "group": groups[index], "position": [1520.125 + index * 750.0, 2630.5 + index * 60.0],
			"age": ages[index], "age_error": 0.0, "opened": index == 4, "fading": index in [4, 5],
			"fade_remaining": 0.625 if index == 4 else (0.75 if index == 5 else 1.0)})
	return {"next_id": 9, "rng_seed": str(random.seed), "rng_state": str(random.state), "crates": crates,
		"elapsed": 721.25, "elapsed_error": 0.0, "last_reclaim": 660.0}

func _canonical(data: Dictionary) -> String:
	return JSON.stringify(data, "", true, true)

func _json_small_floats() -> void:
	var record := {"clock_error": 3.4694469519536142e-18, "negative_error": -3.4694469519536142e-18,
		"nested": [{"remainder": 4.25, "error": 1.7347234759768071e-18}], "wide_seed": str(WIDE_SEED)}
	var before := record.duplicate(true)
	var path := OUTPUT + "small-clock-original.json"
	_check(JsonStore.write_record(path, record) == OK and record == before, "stable encoding does not mutate the live record")
	var bytes := FileAccess.get_file_as_bytes(path)
	for iteration in range(3):
		var loaded := JsonStore.read_record(path)
		_check(loaded.error == OK and loaded.data.clock_error == before.clock_error \
			and loaded.data.negative_error == before.negative_error and loaded.data.nested[0].error == before.nested[0].error \
			and loaded.data.nested[0].remainder == 4.25 and loaded.data.wide_seed == str(WIDE_SEED),
			"exact binary compensation, remainder and wide seed survive the decimal parser")
		path = OUTPUT + "small-clock-restored-%d.json" % iteration
		_check(JsonStore.write_record(path, loaded.data) == OK and FileAccess.get_file_as_bytes(path) == bytes,
			"tiny positive and negative compensation files remain byte identical through every read and rewrite")

func _json_precision_rejection() -> void:
	var path := OUTPUT + "precision-protected.json"
	var record := {"clock_error": 3.4694469519536142e-18, "nested": [{"value": -3.4694469519536142e-18}]}
	_check(JsonStore.write_record(path, record) == OK, "write finite precision metadata source")
	var bytes := FileAccess.get_file_as_bytes(path)
	_check(JsonStore.write_record(path, {JsonStore.FLOAT_BITS_KEY: []}) == ERR_INVALID_DATA \
		and FileAccess.get_file_as_bytes(path) == bytes, "caller cannot claim the reserved encoding metadata key")
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(parsed.has(JsonStore.FLOAT_BITS_KEY) and parsed[JsonStore.FLOAT_BITS_KEY].size() == 2,
		"metadata is emitted only for the two decimal parsing mismatches")
	for mutation in ["not_array", "empty", "not_record", "extra_key", "short_bits", "non_hex", "uppercase_bits",
		"infinite_bits", "missing_path", "empty_path", "negative_index", "fractional_index", "duplicate", "wrong_value", "wrong_type"]:
		var bad := parsed.duplicate(true)
		var entries: Array = []
		entries.append_array(bad[JsonStore.FLOAT_BITS_KEY])
		bad[JsonStore.FLOAT_BITS_KEY] = entries
		match mutation:
			"not_array": bad[JsonStore.FLOAT_BITS_KEY] = {}
			"empty": entries.clear()
			"not_record": entries[0] = []
			"extra_key": entries[0]["extra"] = true
			"short_bits": entries[0].bits = "00"
			"non_hex": entries[0].bits = "gggggggggggggggg"
			"uppercase_bits": entries[0].bits = entries[0].bits.to_upper()
			"infinite_bits": entries[0].bits = JsonStore._double_hex(INF)
			"missing_path": entries[0].path = ["missing"]
			"empty_path": entries[0].path = []
			"negative_index": entries[0].path = ["nested", -1, "value"]
			"fractional_index": entries[0].path = ["nested", 0.5, "value"]
			"duplicate": entries.append(entries[0].duplicate(true))
			"wrong_value": entries[0].bits = JsonStore._double_hex(1.0)
			"wrong_type": entries[0].path = ["nested"]
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(bad, "", true, true))
		file.close()
		var bad_bytes := FileAccess.get_file_as_bytes(path)
		var result := JsonStore.read_record(path)
		_check(result.error != OK and FileAccess.get_file_as_bytes(path) == bad_bytes,
			"bad precision metadata is rejected without changing the corrupt source file " + mutation + " error=" + str(result.error))
	_check(JsonStore.write_record(path, record) == OK and FileAccess.get_file_as_bytes(path) == bytes \
		and JsonStore.read_record(path).data == record, "valid exact record replaces corrupt metadata without changing gameplay fields")

func _airdrop_round_trips() -> void:
	var expected := _airdrop_record()
	var path := OUTPUT + "airdrop-original.json"
	_check(JsonStore.write_record(path, expected) == OK, "write independent eight-group record")
	var bytes := FileAccess.get_file_as_bytes(path)
	for round_index in range(2):
		var fixture := _airdrop_fixture()
		var notices: Array = []
		fixture.system.crates_changed.connect(func(): notices.append("snapshot"))
		fixture.system.crate_landed.connect(func(_crate): notices.append("landed"))
		var loaded := JsonStore.read_record(path)
		_check(loaded.error == OK and fixture.system.from_dict(loaded.data, true), "restore every lifecycle before activation")
		await _frames(3)
		_check(_canonical(fixture.system.to_dict()) == _canonical(expected) and notices == ["snapshot"],
			"complete state, global positions, seed, random stream and clocks survive startup without event replay")
		_check(fixture.system.crates.size() == 8 and fixture.system.crates[0].global_position == Vector2(1520.125, 2630.5) \
			and fixture.system.crates[0].age == 1.5 and fixture.system.crates[4].opened \
			and fixture.system.crates[4].fade_remaining == 0.625 and fixture.system.crates[5].fading \
			and not fixture.system.crates[5].opened, "independent expected descent, partial opening and reclaim fade")
		fixture.system.tick(40.0)
		_check(fixture.system.drop(Vector2.ZERO) == null and _canonical(fixture.system.to_dict()) == _canonical(expected),
			"pending aggregate cannot tick, drop or consume restored contacts")
		path = OUTPUT + "airdrop-restored-%d.json" % (round_index + 1)
		_check(JsonStore.write_record(path, fixture.system.to_dict()) == OK and FileAccess.get_file_as_bytes(path) == bytes,
			"all eight groups remain byte identical over consecutive file restores")
		var oracle := RandomNumberGenerator.new()
		SaveRecord.restore_rng(oracle, {"seed": expected.rng_seed, "state": expected.rng_state})
		_check(fixture.system.rng.randi() == oracle.randi(), "next random draw includes the saved wide seed and state")
		print("AIRDROP_SAVE_ROUND=%d GROUPS=8 EVENT_REPLAY=0 BYTES_IDENTICAL=true" % (round_index + 1))
		fixture.host.free()
		await _frames(2)

func _airdrop_rejection() -> void:
	var fixture := _airdrop_fixture()
	var expected := _airdrop_record()
	_check(fixture.system.from_dict(expected), "prepare existing crate population")
	var nodes: Array = fixture.system.crates.duplicate()
	var count: int = fixture.host.get_child_count()
	var notices: Array = []
	fixture.system.crates_changed.connect(func(): notices.append(true))
	var mutations := ["missing_seed", "numeric_seed", "seed_overflow", "state_alias", "state_overflow", "fractional_id", "exhausted_id",
		"duplicate", "unregistered_group", "bad_table", "clock_future", "age_future", "clock_error", "coordinate_overflow",
		"coordinate_nonfinite", "partial_idle_fade", "opened_before_landing", "negative_fade", "fractional_group", "non_record", "cycle"]
	for mutation in mutations:
		var bad := expected.duplicate(true)
		match mutation:
			"missing_seed": bad.erase("rng_seed")
			"numeric_seed": bad.rng_seed = WIDE_SEED
			"seed_overflow": bad.rng_seed = "9223372036854775808"
			"state_alias": bad.rng_state = "01"
			"state_overflow": bad.rng_state = "-9223372036854775809"
			"fractional_id": bad.next_id = 9.5
			"exhausted_id": bad.next_id = AirdropCrate.MAX_CRATE_ID + 2
			"duplicate": bad.crates[7].crate_id = 1
			"unregistered_group": bad.crates[7].group = 987
			"bad_table": fixture.system.tables[AirdropTable.DropGroup.ELITE_WEAPONS] = AirdropTable.new()
			"clock_future": bad.last_reclaim = bad.elapsed + 1.0
			"age_future": bad.crates[7].age = bad.elapsed + 0.25
			"clock_error": bad.elapsed_error = 1.0
			"coordinate_overflow": bad.crates[7].position = [1e39, 0.0]
			"coordinate_nonfinite": bad.crates[7].position = [INF, 0.0]
			"partial_idle_fade": bad.crates[7].fade_remaining = 0.5
			"opened_before_landing": bad.crates[0].opened = true; bad.crates[0].fading = true
			"negative_fade": bad.crates[7].fade_remaining = -0.25
			"fractional_group": bad.crates[7].group = 22.5
			"non_record": bad.crates[7] = []
			"cycle": bad["cycle"] = bad
		_check(not fixture.system.from_dict(bad) and _canonical(fixture.system.to_dict()) == _canonical(expected) \
			and nodes == fixture.system.crates and count == fixture.host.get_child_count() and notices.is_empty(),
			"every bad record preserves the live population and both random fields before publishing " + mutation)
		if mutation == "cycle": bad.erase("cycle")
		if mutation == "bad_table": fixture.system.tables[AirdropTable.DropGroup.ELITE_WEAPONS] = AirdropSystem.DEFAULT_TABLE
	var attempts: Array = []
	var listener := func():
		attempts.append(fixture.system.from_dict(expected))
		attempts.append(fixture.system.drop(Vector2.ZERO) != null)
		attempts.append(fixture.system.register_table(AirdropTable.DropGroup.NORMAL, AirdropSystem.DEFAULT_TABLE))
		attempts.append(fixture.system.resume_ticks())
		fixture.system.setup(fixture.service, 77)
		fixture.system.tick(30.0)
		attempts.append(fixture.system.crates[0].from_dict(expected.crates[0]))
		fixture.system.crates[0].advance(30.0)
		fixture.system.crates[0].begin_fade(false)
	fixture.system.crates_changed.connect(listener)
	_check(fixture.system.from_dict(expected) and attempts == [false, false, false, false, false] and notices == [true] \
		and _canonical(fixture.system.to_dict()) == _canonical(expected), "notification cannot replace, generate, alter tables, rebind or advance a committed snapshot")
	fixture.system.crates_changed.disconnect(listener)
	fixture.host.remove_child(fixture.system.crates[0])
	_check(fixture.system.from_dict(expected) and _canonical(fixture.system.to_dict()) == _canonical(expected),
		"replacement safely releases a tracked crate already detached from its parent")
	fixture.system.crates[1].queue_free()
	_check(fixture.system.from_dict(expected) and fixture.system.crates.all(func(crate): return String(crate.name) == "Airdrop_%d" % crate.crate_id),
		"replacement detaches queued crates before creating stable named replacements")
	var normal_only := _airdrop_fixture(false)
	_check(not normal_only.system.from_dict(expected) and normal_only.system.crates.is_empty(), "every nonordinary table must be registered before any crate creation")
	normal_only.host.free()
	fixture.host.free()
	await _frames(2)

func _airdrop_boundaries() -> void:
	var fixture := _airdrop_fixture()
	var expected := _airdrop_record()
	expected.crates.resize(2)
	expected.crates[0].age = 343.25
	expected.crates[1].age = 324.125
	expected.elapsed = 400.0
	expected.last_reclaim = 360.0
	_check(fixture.system.from_dict(JSON.parse_string(_canonical(expected)), true), "restore existing global reclaim remainder")
	_check(fixture.system.resume_ticks(), "activate only after aggregate has finished")
	fixture.system.tick(19.999)
	_check(not fixture.system.crates[0].fading and not fixture.system.crates[1].fading, "both eligible crates wait until the saved twenty-second shared boundary")
	fixture.system.tick(0.001)
	_check(fixture.system.crates[0].fading and not fixture.system.crates[1].fading \
		and fixture.system.to_dict().last_reclaim == 420.0, "only first eligible crate consumes the shared check")
	fixture.system.tick(1.0)
	await _frames(2)
	_check(fixture.system.crates.size() == 1, "first crate completes its fade once")
	fixture.system.tick(58.999)
	_check(not fixture.system.crates[0].fading, "second crate retains the next global check remainder")
	fixture.system.tick(0.001)
	_check(fixture.system.crates[0].fading, "second crate reclaims at the next sixty-second check")
	expected = _airdrop_record()
	expected.crates = [expected.crates[4]]
	_check(fixture.system.from_dict(expected), "restore independent five-eighth-second partial fade")
	fixture.system.tick(0.624)
	_check(fixture.system.crates.size() == 1 and not fixture.system.crates[0].is_queued_for_deletion(), "partial fade remains immediately before expiry")
	fixture.system.tick(0.001)
	await _frames(2)
	_check(fixture.system.crates.is_empty() and fixture.service.metrics().ground_items == 0, "restored opening fade expires without reissuing contents")
	expected.crates = []
	expected.next_id = AirdropCrate.MAX_CRATE_ID + 1
	_check(fixture.system.from_dict(expected) and fixture.system.drop(Vector2.ZERO) == null \
		and fixture.system.to_dict().next_id == AirdropCrate.MAX_CRATE_ID + 1, "exhausted identity cursor remains serializable and cannot wrap")
	fixture.host.free()
	await _frames(2)

func _airdrop_restored_contact() -> void:
	var fixture := _airdrop_fixture(false)
	var delivery := AirdropDelivery.new()
	delivery.project_item_id = PROJECT_MRE_RATION_1
	delivery.number = 3
	var bundle := AirdropBundle.new()
	bundle.deliveries.append(delivery)
	var table := AirdropTable.new()
	table.delivery_choices.append(bundle)
	_check(fixture.system.register_table(AirdropTable.DropGroup.NORMAL, table), "register explicit ration bundle")
	var expected := _airdrop_record()
	expected.crates.resize(1)
	expected.crates[0].age = 8.5
	fixture.player.global_position = Vector2(expected.crates[0].position[0], expected.crates[0].position[1])
	_check(fixture.system.from_dict(expected, true), "restore landed crate at saved player position")
	await _frames(3)
	_check(not fixture.system.crates[0].opened and fixture.service.metrics().ground_items == 0 \
		and _canonical(fixture.system.to_dict()) == _canonical(expected), "physics contacts during loading cannot open or roll restored crates")
	_check(fixture.system.resume_ticks(), "resume refreshes already synchronized contact")
	await _frames(3)
	_check(fixture.system.crates[0].opened and fixture.service.metrics().ground_items == 1, "existing contact opens exactly once after activation")
	var state: int = fixture.system.rng.state
	var item: WorldItem
	for node in fixture.host.get_children():
		if node is WorldItem: item = node
	_check(item != null and item.instance.get_item_id() == PROJECT_MRE_RATION_1 and item.instance.number == 3,
		"restored contact delivers the explicit three MRE Ration 1 instances")
	fixture.system.resume_ticks()
	await _frames(3)
	_check(fixture.service.metrics().ground_items == 1 and fixture.system.rng.state == state,
		"repeated activation does not reissue contents or consume another draw")
	fixture.host.free()
	await _frames(2)

func _freeze_event_world(world: GameWorld) -> void:
	world.player.set_physics_process(false)
	world.player.status.set_physics_process(false)
	world.persistent_nodes.suspend_ticks()
	world.airdrop_system.set_physics_process(false)
	world.vehicle_spawner.set_physics_process(false)
	world.creature_spawner.set_physics_process(false)
	world.loot_service.respawn_timer.stop()
	for node in world.entities.get_children():
		if node is CreatureBody or node is DrivableVehicle:
			node.set_physics_process(false)

func _event_world(level := 3, pending: Dictionary = {}) -> GameWorld:
	GameConfig.map_seed = 1
	GameConfig.level = level
	TimeSystem.set_physics_process(false)
	var world := load("res://world.tscn").instantiate() as GameWorld
	world.pending_nodes = pending
	world.world_ready.connect(_freeze_event_world.bind(world))
	add_child(world)
	for frame in range(90):
		if world.is_world_ready or world.restore_failed: break
		await _frames(1)
	_check(world.is_world_ready and not world.restore_failed, "event fixture reaches normal ready state with stable object registration")
	return world

func _all_scanned_wrecks(world: GameWorld) -> Dictionary:
	var records: Array = []
	for entry in world.ground.grid.feature_snapshot():
		var feature: int = world.ground.grid.get_feature(entry.block)
		if feature in [WorldGrid.Feature.HELI_WRECK, WorldGrid.Feature.HAMMER_WRECK]:
			records.append({"block": [entry.block.x, entry.block.y], "feature": entry.feature})
	return {"scanned_wrecks": records}

func _surface_record() -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = WIDE_SEED
	random.randi()
	var stream := SaveRecord.rng_to_dict(random)
	return {"loot": {"elapsed": 1479.875, "cycles": 3, "rng": stream.duplicate(true),
		"timer": {"remaining": 0.125, "period": 1480.0, "stopped": false}},
		"environment": {"cycles": 3, "rng": stream.duplicate(true)},
		"coastal": {"remaining": 19.5, "rng_seed": stream.seed, "rng_state": stream.state,
			"nests": [{"position": [30.0, 4000.0], "present": false}, {"position": [16290.0, 9000.0], "present": true}]},
		"deployment": {"seeded": true, "rng": stream.duplicate(true)}}

func _surface_round_trips() -> void:
	var world := await _event_world(0)
	var expected := _surface_record()
	_check(world.surface_services.from_dict(world, expected, true), "independent full surface state is accepted")
	_check(world.surface_services.to_dict(world) == expected, "all service fields match independent values")
	var path := OUTPUT + "surface_services.json"
	_check(JsonStore.write_record(path, expected) == OK, "write full surface file")
	var first := FileAccess.get_file_as_bytes(path)
	for round_index in range(2):
		world.free()
		await _frames(2)
		world = await _event_world(0)
		var loaded := JsonStore.read_record(path)
		_check(loaded.error == OK and world.surface_services.from_dict(world, loaded.data, true), "restore services into new actual world")
		await _frames(10)
		_check(world.surface_services.to_dict(world) == expected, "deferred service clocks and source caches remain unchanged")
		_check(world.player.deploy_controller.effect_rng == world._deployment_rng \
			and world.player.plant_controller.effect_rng == world._deployment_rng, "deployment and planting retain shared generator identity")
		_check(JsonStore.write_record(path, world.surface_services.to_dict(world)) == OK \
			and FileAccess.get_file_as_bytes(path) == first, "surface bytes stay identical after scene replacement")
		print("SURFACE_SAVE_ROUND=%d SHORE_NESTS=2 SOURCE_AND_DEPLOYMENT_RNG=true BYTES_IDENTICAL=true" % (round_index + 1))
	var random := RandomNumberGenerator.new()
	SaveRecord.restore_rng(random, expected.deployment.rng)
	var next := random.randi()
	var services := WorldServices._children(world.loot_service)
	_check(world._deployment_rng.randi() == next and world.loot_service.rng.randi() == next \
		and services.environment.rng.randi() == next and services.coastal.rng.randi() == next,
		"all four independent generators continue at the saved sample")
	world.free()
	await _frames(2)

func _surface_rejection() -> void:
	var world := await _event_world(0)
	var expected := _surface_record()
	_check(world.surface_services.from_dict(world, expected, true), "prepare frozen service state")
	for kind in ["missing", "loot", "environment", "ahead", "coastal", "shore", "deployment", "seeded", "cycle"]:
		var bad := expected.duplicate(true)
		match kind:
			"missing": bad.erase("coastal")
			"loot": bad.loot.timer.remaining = 0.0
			"environment": bad.environment.rng.state = "+1"
			"ahead": bad.environment.cycles = 4
			"coastal": bad.coastal.rng_seed = "9223372036854775808"
			"shore": bad.coastal.nests[1].position[0] = 100.0
			"deployment": bad.deployment.rng.seed = 1
			"seeded": bad.deployment.seeded = 1
			"cycle": bad["cycle"] = bad
		_check(not world.surface_services.from_dict(world, bad) \
			and world.surface_services.to_dict(world) == expected, "invalid service group preserves all components: " + kind)
		if kind == "cycle": bad.erase("cycle")
	var sand := world.ground.get_node("SandLayer") as TileMapLayer
	var cell := sand.local_to_map(sand.to_local(world.ground.to_global(Vector2(16290, 9000))))
	var source := sand.get_cell_source_id(cell)
	var atlas := sand.get_cell_atlas_coords(cell)
	var alternative := sand.get_cell_alternative_tile(cell)
	sand.erase_cell(cell)
	_check(not world.surface_services.from_dict(world, expected) and world.surface_services.to_dict(world) == expected,
		"missing eastern sand rejects before any source or nest replacement")
	sand.set_cell(cell, source, atlas, alternative)
	var coastal := WorldServices._children(world.loot_service).coastal as CoastalFishing
	var nested: Array[bool] = []
	var supplied := expected.duplicate(true)
	coastal.restore_finished.connect(func(_success):
		nested.append(world.surface_services.from_dict(world, expected))
		nested.append(world.surface_services.can_restore(world, expected))
		nested.append(not world.surface_services.to_dict(world).is_empty())
		nested.append(world.surface_services.resume_ticks())
		supplied.deployment.rng.state = "+1"
		supplied.deployment.seeded = false)
	_check(world.surface_services.from_dict(world, supplied, true) and nested == [false, false, false, false] \
		and world.surface_services.to_dict(world) == expected,
		"coastal restore publication rejects nested service operations")
	var duplicate := CoastalFishing.new()
	duplicate.service = world.loot_service
	world.loot_service.add_child(duplicate)
	duplicate.set_physics_process(false)
	_check(world.surface_services.to_dict(world).is_empty() and not world.surface_services.from_dict(world, expected),
		"duplicate dependent service rejects ambiguous snapshot and restore")
	duplicate.free()
	var timer := world.loot_service.respawn_timer
	world.loot_service.remove_child(timer)
	_check(world.surface_services.to_dict(world).is_empty() and not world.surface_services.from_dict(world, expected),
		"detached source Timer rejects service snapshot and restore")
	world.loot_service.add_child(timer)
	world.free()
	await _frames(2)

func _surface_activation() -> void:
	var world := await _event_world(0)
	var lazy := _surface_record()
	lazy.environment = null
	lazy.coastal = null
	lazy.deployment.seeded = false
	var before := world.surface_services.to_dict(world)
	_check(not world.surface_services.from_dict(world, lazy) and world.surface_services.to_dict(world) == before,
		"existing refill consumers require their environment service record")
	for node in get_tree().get_nodes_in_group(EnvironmentRefresh.REFILL_GROUP):
		if world.is_ancestor_of(node):
			node.free()
	_check(world.surface_services.from_dict(world, lazy, true) and world.surface_services.to_dict(world) == lazy,
		"null services and not-yet-seeded deployment round trip")
	await _frames(10)
	_check(world.surface_services.to_dict(world) == lazy, "paused physical timer preserves exact saved remaining")
	var populated := _surface_record()
	_check(world.surface_services.from_dict(world, populated, true), "create dependent services while the source remains suspended")
	await _frames(10)
	_check(world.surface_services.to_dict(world) == populated, "repeated suspension freezes newly restored dependent services")
	_check(world.surface_services.from_dict(world, lazy, true), "restore absent services again before activation")
	var timeouts: Array = []
	world.loot_service.respawn_timer.timeout.connect(func(): timeouts.append(true))
	_check(world.surface_services.resume_ticks(), "activate retained surface service")
	world.loot_service.tick(0.124)
	_check(world.loot_service.metrics().cycles == 3, "resumed logical clock does not fire before boundary")
	world.loot_service.tick(0.001)
	_check(world.loot_service.metrics().cycles == 4, "resumed clock completes precisely one remaining cycle")
	world._configure_deployment(world.player)
	var random := RandomNumberGenerator.new()
	random.seed = hash([world.ground.world_seed, "deployment"])
	_check(world._deployment_rng_seeded and world._deployment_rng.state == random.state,
		"explicit unseeded state initializes on the next deployment binding")
	var active := _surface_record()
	active.loot.timer.remaining = 0.125
	_check(world.surface_services.from_dict(world, active, true), "restore populated services after lazy state")
	await _frames(10)
	_check(timeouts.is_empty(), "deferred real Timer never emits a premature timeout")
	_check(world.surface_services.resume_ticks(), "activate populated services")
	await _frames(10)
	_check(timeouts == [true] and world.loot_service.metrics().cycles == 4 \
		and WorldServices._children(world.loot_service).environment.to_dict().cycles == 4,
		"physical Timer resumes once and environment follows its completed cycle")
	world.free()
	await _frames(2)

func _event_components() -> void:
	var state := WorldState.new()
	var expected := {"bunker_depth": 2, "surface_position": [1500.125, 2675.5], "entrance_path": "Ground/Locations/Block_2_3/EventSite"}
	var notifications: Array = []
	var listener := func():
		notifications.append(state.from_dict(expected))
		state.leave()
		state.enter(1, Vector2.ZERO, NodePath("Other"))
	state.environment_changed.connect(listener)
	_check(state.from_dict(JSON.parse_string(_canonical(expected))) and state.to_dict() == expected and notifications == [false],
		"state restoration notifies complete values and blocks nested restore or visit mutation")
	state.environment_changed.disconnect(listener)
	for patch in [{"bunker_depth": 2.5}, {"bunker_depth": true}, {"surface_position": [1e39, 0.0]},
		{"entrance_path": "../Other"}, {"entrance_path": "/root/Other"}, {"entrance_path": "Other:position"}, {"entrance_path": ""}]:
		_check(not state.from_dict(expected.merged(patch, true)) and state.to_dict() == expected, "invalid surface state preserves all fields before notifications")
	state.free()
	var world := await _event_world()
	var map := world.minimap_state
	var discoveries := _all_scanned_wrecks(world)
	_check(discoveries.scanned_wrecks.size() == 10 and map.can_restore(discoveries) and map.to_dict() == {"scanned_wrecks": []},
		"pure minimap validation checks the independently generated ten wreck identities")
	var storage := Node2D.new()
	world.entities.add_child(storage)
	_check(map.register_storage(&"saved_storage", storage), "register a dynamic storage marker")
	var attempts: Array = []
	var map_listener := func():
		attempts.append(map.from_dict({"scanned_wrecks": []}))
		attempts.append(map.scan(world.player))
		attempts.append(map.set_storage_hidden(&"saved_storage", false))
		attempts.append(map.register_storage(&"new_storage", storage))
		map.unregister_storage(&"saved_storage")
		map.setup(null)
	map.markers_changed.connect(map_listener)
	_check(map.from_dict(JSON.parse_string(_canonical(discoveries))) and map.to_dict() == discoveries \
		and attempts == [false, -1, false, false] and map.world == world \
		and map.marker_snapshot().any(func(marker): return marker.id == "storage_saved_storage"),
		"discovery replacement blocks scan, registry changes and world rebinding during complete notification")
	map.markers_changed.disconnect(map_listener)
	for mutation in ["duplicate", "coordinate_fraction", "coordinate_outside", "feature_mismatch", "unknown_feature"]:
		var bad := discoveries.duplicate(true)
		match mutation:
			"duplicate": bad.scanned_wrecks.append(bad.scanned_wrecks[0].duplicate(true))
			"coordinate_fraction": bad.scanned_wrecks[0].block[0] += 0.5
			"coordinate_outside": bad.scanned_wrecks[0].block[0] = WorldGrid.SIZE_IN_BLOCKS
			"feature_mismatch": bad.scanned_wrecks[0].feature = "BUNKER_ENTRANCE"
			"unknown_feature": bad.scanned_wrecks[0].feature = "UNKNOWN"
		_check(not map.from_dict(bad) and map.to_dict() == discoveries, "invalid map record never partially replaces discoveries " + mutation)
	_check(map.to_dict().keys() == ["scanned_wrecks"], "dynamic marker projection does not leak node references into JSON")
	world.bind_player(null)
	world.free()
	await _frames(2)

func _world_event_round_trips() -> void:
	var world := await _event_world()
	var events := WorldEvents.new()
	var expected := {"world_state": {"bunker_depth": 0, "surface_position": [1775.25, 2425.5], "entrance_path": ""},
		"minimap": _all_scanned_wrecks(world), "airdrop": _airdrop_record()}
	for group in AirdropTable.DropGroup.values():
		world.airdrop_system.register_table(group, AirdropSystem.DEFAULT_TABLE)
	_check(events.from_dict(world, expected), "prepare independent complete surface event state")
	var player_record := world.player.to_dict()
	var node_records := world.persistent_nodes.to_dict()
	var original_player := player_record.duplicate(true)
	var original_nodes := node_records.duplicate(true)
	var captured := events.to_dict(world, player_record, node_records)
	_check(_canonical(captured) == _canonical(expected) and player_record == original_player and node_records == original_nodes,
		"surface capture leaves copied player and node records untouched")
	var snapshot := {"events": captured, "player": player_record, "nodes": node_records}
	var path := OUTPUT + "world-events-original.json"
	_check(JsonStore.write_record(path, snapshot) == OK, "write complete event and supporting player/template record")
	var bytes := FileAccess.get_file_as_bytes(path)
	world.bind_player(null)
	world.free()
	await _frames(2)
	for round_index in range(2):
		var loaded := JsonStore.read_record(path)
		world = await _event_world(3, loaded.data.nodes)
		for group in AirdropTable.DropGroup.values():
			world.airdrop_system.register_table(group, AirdropSystem.DEFAULT_TABLE)
		var before := events.to_dict(world, world.player.to_dict(), world.persistent_nodes.to_dict())
		for mutation in ["bunker_visit", "state_position", "map_identity", "airdrop_random", "bad_section"]:
			var bad: Dictionary = loaded.data.events.duplicate(true)
			match mutation:
				"bunker_visit": bad.world_state.bunker_depth = 3
				"state_position": bad.world_state.surface_position = [1e39, 0.0]
				"map_identity": bad.minimap.scanned_wrecks[0].feature = "BUNKER_ENTRANCE"
				"airdrop_random": bad.airdrop.rng_seed = "9223372036854775808"
				"bad_section": bad.airdrop = []
			_check(not events.from_dict(world, bad) \
				and _canonical(events.to_dict(world, world.player.to_dict(), world.persistent_nodes.to_dict())) == _canonical(before),
				"invalid event aggregate rejected before replacing any subsystem " + mutation)
		_check(events.from_dict(world, loaded.data.events) and world.player.from_dict(loaded.data.player), "new world restores events before player aggregate")
		await _frames(2)
		player_record = world.player.to_dict()
		node_records = world.persistent_nodes.to_dict()
		captured = events.to_dict(world, player_record, node_records)
		_check(_canonical(captured) == _canonical(expected) and not world.world_state.in_bunker \
			and world.airdrop_system.crates.size() == 8 and world.minimap_state.to_dict().scanned_wrecks.size() == 10,
			"new world preserves all surface event state while startup remains frozen")
		path = OUTPUT + "world-events-restored-%d.json" % (round_index + 1)
		_check(JsonStore.write_record(path, {"events": captured, "player": player_record, "nodes": node_records}) == OK \
			and FileAccess.get_file_as_bytes(path) == bytes, "entire event/player/template file remains byte identical over two new worlds")
		print("WORLD_EVENT_SAVE_ROUND=%d WRECKS=10 CRATES=8 BYTES_IDENTICAL=true" % (round_index + 1))
		world.bind_player(null)
		world.free()
		await _frames(2)

func _bunker_surface_snapshot() -> void:
	for depth in range(1, 4):
		var world := await _event_world(depth)
		var actor := world.player
		var entrance: BunkerEntrance
		for site in world.event_sites:
			if site is BunkerEntrance: entrance = site
		_check(entrance != null, "each supported depth has its generated entrance")
		if entrance == null:
			world.bind_player(null)
			world.free()
			continue
		actor.global_position = entrance.global_position
		await _frames(4)
		entrance.request_entry(actor)
		_check(world.bunker_host.dialog.visible, "actual entrance contact opens confirmation")
		world.bunker_host.dialog.button_action()
		for frame in range(120):
			if not world.bunker_host.transitioning: break
			await _frames(1)
		_check(world.world_state.in_bunker and not world.bunker_host.transitioning, "confirmed visit finishes its actual transition")
		var player_before := actor.to_dict()
		var nodes_before := world.persistent_nodes.to_dict()
		var state_before := world.world_state.to_dict()
		var visit := world.bunker_host.bunker
		var surface: Vector2 = world.world_state.surface_position
		var key := WorldObjects.key_for(entrance, world)
		var player_record := player_before.duplicate(true)
		var node_records := nodes_before.duplicate(true)
		var events := WorldEvents.new()
		var record := events.to_dict(world, player_record, node_records)
		_check(not record.is_empty() and record.world_state.bunker_depth == 0 and record.world_state.entrance_path == "" \
			and player_record.position == [surface.x, surface.y] \
			and node_records[key].state == {"discovered": true, "reopen_remaining": 1800.0, "clock_error": 0.0},
			"saved visit becomes the real surface return point and a full thirty-minute closed entrance")
		var without_position := player_record.duplicate(true)
		without_position.position = player_before.position
		_check(without_position == player_before and actor.to_dict() == player_before \
			and world.persistent_nodes.to_dict() == nodes_before and world.world_state.to_dict() == state_before \
			and world.bunker_host.bunker == visit and visit.is_ancestor_of(actor) and not world.entities.can_process(),
			"snapshot changes only copied position and entrance state, preserving the live player aggregate, visit and paused surface")
		var path := OUTPUT + "bunker-surface-depth-%d.json" % depth
		_check(JsonStore.write_record(path, {"events": record, "player": player_record, "nodes": node_records}) == OK, "write normalized visit snapshot")
		world.bind_player(null)
		world.free()
		await _frames(2)
		var loaded := JsonStore.read_record(path)
		world = await _event_world(depth, loaded.data.nodes)
		_check(events.from_dict(world, loaded.data.events) and world.player.from_dict(loaded.data.player), "fresh surface world applies normalized events and the complete player aggregate")
		_check(world.airdrop_system.resume_ticks(), "restored surface activates only after all records have been applied")
		await _frames(2)
		entrance = world.persistent_nodes.node_for(key) as BunkerEntrance
		_check(not world.world_state.in_bunker and world.bunker_host.bunker == null and world.entities.can_process() \
			and world.player.global_position == surface and entrance != null and entrance.reopen_remaining == 1800.0 \
			and not world.bunker_host.dialog.visible, "restored player stands beside the closed entrance without recreating an underground visit")
		_check(_canonical(world.player.to_dict()) == _canonical(player_record), "inventory, status, progression, held slot and facing survive the normalized visit")
		print("BUNKER_SURFACE_SAVE_DEPTH=%d LIVE_VISIT_UNCHANGED=true RESTORED_ON_SURFACE=true REOPEN_SECONDS=1800" % depth)
		world.bind_player(null)
		world.free()
		await _frames(2)

func _vehicle_fixture() -> Dictionary:
	var host := Node2D.new()
	host.position = Vector2(130, 270)
	add_child(host)
	var player := _new_player(host)
	player.global_position = Vector2(-4000, -3000)
	player.set_input_enabled(false)
	var spawner := VehicleSpawner.new()
	host.add_child(spawner)
	spawner.set_physics_process(false)
	var grid := WorldGrid.new()
	grid.set_block(Vector2i(1, 2), WorldGrid.BlockType.ROAD_H)
	grid.set_block(Vector2i(2, 1), WorldGrid.BlockType.ROAD_V)
	_check(spawner.bind(host, grid, host.global_position, 17), "bind trusted vehicle type registry")
	spawner.set_player(player)
	return {"host": host, "player": player, "spawner": spawner}

func _vehicle_record() -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = WIDE_SEED
	random.randi()
	return {"random_seed": str(random.seed), "random_state": str(random.state), "driver_spawn_id": "uaz", "entries": [
		{"spawn_id": "uaz", "type": "uaz", "spawn_position": [1450.25, 2630.5], "spawn_rotation": 0.0,
			"waiting": false, "respawn_remaining": 0.0, "retry_remaining": 0.0,
			"vehicle": {"spawn_id": "uaz", "type": "uaz", "position": [5370.125, 6330.5],
				"rotation": 0.75, "health": 100.5, "fuel": 37.25}},
		{"spawn_id": "volga", "type": "volga", "spawn_position": [2630.5, 1450.25], "spawn_rotation": 1.5,
			"waiting": false, "respawn_remaining": 0.0, "retry_remaining": 0.0,
			"vehicle": {"spawn_id": "volga", "type": "volga", "position": [7230.5, 8450.25],
				"rotation": -1.25, "health": 423.25, "fuel": 0.0}}]}

func _vehicle_round_trips() -> void:
	var fixture := _vehicle_fixture()
	var expected := _vehicle_record()
	_check(fixture.spawner.from_dict(expected), "prepare both vehicle types with independent nondefault state")
	var actor: Player = fixture.player
	actor.global_position = Vector2(5370.125, 6330.5)
	actor.last_direction = Vector2.LEFT
	actor.progression.grant_perk(&"runner")
	var player_record := actor.to_dict()
	var first: PackedByteArray
	for round_index in range(2):
		var path := OUTPUT + "vehicle_player_%d.json" % round_index
		_check(JsonStore.write_record(path, {"vehicles": fixture.spawner.to_dict(), "player": player_record}) == OK, "write player and complete vehicle service")
		if round_index == 0: first = FileAccess.get_file_as_bytes(path)
		else: _check(FileAccess.get_file_as_bytes(path) == first, "second player and vehicle file bytes match")
		var loaded := JsonStore.read_record(path)
		fixture.host.free()
		fixture = _vehicle_fixture()
		var events: Array = []
		fixture.spawner.vehicle_spawned.connect(func(_v): events.append("spawn"))
		fixture.spawner.driven.connect(func(_t): events.append("driven"))
		fixture.spawner.vehicle_destroyed.connect(func(_id, _t): events.append("destroy"))
		_check(loaded.error == OK and fixture.spawner.from_dict(loaded.data.vehicles), "restore into empty bound service after scene release")
		fixture.spawner.resume_ticks()
		fixture.spawner.advance(600.0)
		await _frames(2)
		_check(fixture.spawner.to_dict() == expected, "pending driver keeps exact service state during physics synchronization")
		actor = fixture.player
		_check(actor.from_dict(loaded.data.player), "restore player aggregate before attaching saved driver")
		actor.vehicle_changed.connect(func(_v): events.append("attached"))
		_check(fixture.spawner.restore_driver(actor), "restore driver without input permission or proximity requirement")
		var uaz := fixture.spawner.vehicle_for(&"uaz") as DrivableVehicle
		var volga := fixture.spawner.vehicle_for(&"volga") as DrivableVehicle
		_check(uaz.driver == actor and actor.vehicle == uaz and not actor.locks.allows(ControlLocks.MOVE), "saved association restores driver and movement lock")
		_check(actor.collision_layer == 0 and not actor.get_node(^"Sprites").visible, "saved driver restores collision and paperdoll state")
		_check(uaz.health == 100.5 and uaz.fuel == 37.25 and uaz.wrecked and volga.health == 423.25 and volga.fuel == 0.0,
			"two type health, partial fuel, zero fuel and disabled state retain independent values")
		_check(uaz.motion.speed == 0.0 and uaz.velocity == Vector2.ZERO and uaz.motion.heading == 0.75,
			"transient motion clears and restored heading remains")
		_check(events == ["attached"] and not uaz.get_node(^"EngineTransition").playing, "restore emits binding once without spawn, driven, destroy or transition audio")
		_check(fixture.spawner.to_dict() == expected and actor.to_dict() == player_record, "full vehicle and player records match independent expected state")
		_check(not fixture.spawner.restore_driver(actor), "duplicate driver restore cannot attach twice")
		fixture.spawner.resume_ticks()
		_check(uaz.is_physics_processing() and volga.is_physics_processing(), "activation releases vehicle physics after complete binding")
		uaz.set_physics_process(false)
		volga.set_physics_process(false)
		print("VEHICLE_SAVE_ROUND=%d TYPES=2 DRIVER_REPLAY=0 BYTES_IDENTICAL=true" % (round_index + 1))
	fixture.host.free()
	await _frames(2)

func _vehicle_rejection() -> void:
	var fixture := _vehicle_fixture()
	var before: Dictionary = fixture.spawner.to_dict()
	for invalid in ["type", "duplicate", "missing", "identity", "driver", "health", "fuel", "position", "rotation", "position_overflow", "rotation_overflow", "spawn_rotation_overflow", "waiting", "remaining", "retry", "seed", "state", "entry", "nested"]:
		var bad := _vehicle_record()
		match invalid:
			"type": bad.entries[1].type = "unknown_vehicle"
			"duplicate": bad.entries[1] = bad.entries[0].duplicate(true)
			"missing": bad.entries.pop_back()
			"identity": bad.entries[0].vehicle.spawn_id = "other"
			"driver": bad.driver_spawn_id = "unknown_vehicle"
			"health": bad.entries[1].vehicle.health = 550.001
			"fuel": bad.entries[1].vehicle.fuel = -0.001
			"position": bad.entries[1].vehicle.position = [INF, 0.0]
			"rotation": bad.entries[1].spawn_rotation = "north"
			"position_overflow": bad.entries[1].vehicle.position = [1e100, 0.0]
			"rotation_overflow": bad.entries[1].vehicle.rotation = 1e100
			"spawn_rotation_overflow": bad.entries[1].spawn_rotation = 1e100
			"waiting": bad.entries[1].waiting = true
			"remaining": bad.entries[1].respawn_remaining = 0.001
			"retry": bad.entries[1].retry_remaining = 1.001
			"seed": bad.random_seed = 17.0
			"state": bad.random_state = "09223372036854775807"
			"entry": bad.entries[1] = []
			"nested": bad.entries[1].vehicle = 7
		_check(not fixture.spawner.from_dict(bad) and fixture.spawner.to_dict() == before and fixture.spawner.vehicles().is_empty(),
			"invalid service record preserves all state and creates no vehicles " + invalid)
	var valid := _vehicle_record()
	valid.driver_spawn_id = ""
	_check(fixture.spawner.from_dict(valid), "valid service still restores after every rejected record")
	var car := fixture.spawner.vehicle_for(&"uaz") as DrivableVehicle
	var expected: Dictionary = car.to_dict()
	var bad: Dictionary = expected.duplicate(true)
	bad.health = 0.0
	_check(not car.from_dict(bad) and car.to_dict() == expected, "dead car record cannot replay explosion or destruction")
	var rejected: Array = []
	car.health_changed.connect(func(_v):
		rejected.append(not car.from_dict(expected))
		rejected.append(not car.refuel(1.0))
		rejected.append(not car.repair(1.0)))
	_check(car.from_dict(expected) and rejected == [true, true, true] and car.to_dict() == expected, "synchronous restore notifications cannot reenter or alter committed values")
	_check(not fixture.spawner.from_dict(valid) and fixture.spawner.to_dict() == valid, "live service replacement rejected before mutation")
	fixture.host.free()
	await _frames(2)

func _vehicle_respawn_json() -> void:
	var fixture := _vehicle_fixture()
	var expected := _vehicle_record()
	expected.driver_spawn_id = ""
	expected.entries[0].vehicle = {}
	expected.entries[0].waiting = true
	expected.entries[0].respawn_remaining = 4.25
	expected.entries[0].retry_remaining = 0.5
	_check(fixture.spawner.from_dict(expected), "restore pending destroyed type and live second type")
	for round_index in range(2):
		var path := OUTPUT + "vehicle_pending_%d.json" % round_index
		_check(JsonStore.write_record(path, fixture.spawner.to_dict()) == OK, "write pending vehicle service")
		var loaded := JsonStore.read_record(path)
		fixture.host.free()
		fixture = _vehicle_fixture()
		_check(loaded.error == OK and fixture.spawner.from_dict(loaded.data), "restore pending type after releasing old scene")
		await _frames(2)
		_check(fixture.spawner.to_dict() == expected and fixture.spawner.vehicles().size() == 1, "pending respawn and retry do not decrease before activation")
	var random := RandomNumberGenerator.new()
	SaveRecord.restore_rng(random, {"seed": expected.random_seed, "state": expected.random_state})
	_check(fixture.spawner._rng.randi() == random.randi(), "next vehicle service random draw survives both JSON cycles")
	SaveRecord.restore_rng(fixture.spawner._rng, {"seed": expected.random_seed, "state": expected.random_state})
	fixture.spawner.resume_ticks()
	for car in fixture.spawner.vehicles(): car.set_physics_process(false)
	fixture.spawner.advance(4.249)
	_check(fixture.spawner.vehicles().size() == 1 and fixture.spawner.vehicle_for(&"uaz") == null, "destroyed type absent before saved deadline")
	fixture.spawner.advance(0.001)
	_check(fixture.spawner.vehicles().size() == 2, "only pending type respawns at saved deadline")
	var replacement := fixture.spawner.vehicle_for(&"uaz") as DrivableVehicle
	_check(replacement != null and replacement.spawn_id == &"uaz" and replacement.resource.key == &"uaz", "respawn retains trusted type and stable identity")
	var continuation: Dictionary = fixture.spawner.to_dict()
	fixture.host.free()
	await _frames(2)
	fixture = _vehicle_fixture()
	_check(fixture.spawner.from_dict(expected), "independent restored service repeats pending continuation")
	fixture.spawner.resume_ticks()
	fixture.spawner.advance(4.25)
	_check(fixture.spawner.to_dict() == continuation, "regenerated road pose and health or fuel draws use exact restored stream")
	fixture.host.free()
	await _frames(2)

func _vehicle_retry_json() -> void:
	var fixture := _vehicle_fixture()
	var unstarted: Dictionary = fixture.spawner.to_dict()
	var path := OUTPUT + "vehicle_unstarted.json"
	_check(JsonStore.write_record(path, unstarted) == OK and VehicleSpawner.valid_record(unstarted, fixture.spawner.types), "unstarted type entries have valid complete JSON records")
	var loaded := JsonStore.read_record(path)
	_check(fixture.spawner.from_dict(loaded.data) and fixture.spawner.to_dict() == unstarted, "unstarted service round trip does not force initial spawning")
	fixture.host.free()
	fixture = _vehicle_fixture()
	var pending := _vehicle_record()
	pending.driver_spawn_id = ""
	for index in range(2):
		pending.entries[index].vehicle = {}
		pending.entries[index].waiting = true
		pending.entries[index].respawn_remaining = 0.0
		pending.entries[index].retry_remaining = 0.25 if index == 0 else 0.75
	_check(fixture.spawner.from_dict(JSON.parse_string(JSON.stringify(pending, "", true, true))), "restore two independent blocked placement retry clocks")
	fixture.spawner._grid = WorldGrid.new()
	fixture.spawner.resume_ticks()
	fixture.spawner.advance(0.249)
	_check(fixture.spawner.vehicles().is_empty() and fixture.spawner.to_dict().random_state == pending.random_state, "blocked retries neither spawn nor draw before deadline")
	fixture.spawner.advance(0.001)
	var state: Dictionary = fixture.spawner.to_dict()
	_check(state.entries[0].retry_remaining == 1.0 and is_equal_approx(state.entries[1].retry_remaining, 0.5), "first retry renews independently while second keeps remaining half second")
	var before := state.duplicate(true)
	fixture.host.process_mode = Node.PROCESS_MODE_DISABLED
	fixture.spawner.advance(600.0)
	fixture.host.process_mode = Node.PROCESS_MODE_INHERIT
	_check(fixture.spawner.to_dict() == before, "surface pause preserves both blocked clocks and random state")
	fixture.host.free()
	await _frames(2)

func _json_file() -> void:
	var path := OUTPUT + "record.json"
	var expected := {"position": [123.125, -456.5], "remaining": 4.249999999999999,
		"seed": str(WIDE_SEED), "nested": {"opened": true, "items": [null, "中文"]}}
	_check(JsonStore.write_record(path, expected) == OK, "write initial record")
	var first := FileAccess.get_file_as_bytes(path)
	var loaded := JsonStore.read_record(path)
	_check(loaded.error == OK and loaded.get("data") == expected, "full precision and UTF-8 data")
	_check(JsonStore.write_record(path, loaded.data) == OK, "replace existing file")
	_check(FileAccess.get_file_as_bytes(path) == first, "same bytes after decoding")
	_check(not FileAccess.file_exists(path + ".tmp"), "temporary file renamed")
	_check(JsonStore.write_record(OUTPUT + "missing_directory/record.json", expected) != OK, "unwritable destination returns error")

func _json_numeric_round_trips() -> void:
	var typed_array: Array[int] = [11, -11, 0]
	var typed_dictionary: Dictionary[String, int] = {"counter": 11}
	var shared: Array = [11, 11.0, -3, -3.0, 0, 0.0]
	var record := {"counter": 11, "integer_float": 11.0, "negative": -11, "zero": 0,
		"safe_limits": [-9007199254740991, 9007199254740991],
		"nested": [{"counter": 7, "mixed": shared}, null, true, "中文", "11"],
		"shared": shared, "typed_array": typed_array, "typed_dictionary": typed_dictionary,
		"clock_error": 3.4694469519536142e-18, "negative_error": -3.4694469519536142e-18,
		"seed": "-9223372036854775807", "state": "9223372036854775807"}
	var expected := {"counter": 11.0, "integer_float": 11.0, "negative": -11.0, "zero": 0.0,
		"safe_limits": [float(-9007199254740991), float(9007199254740991)],
		"nested": [{"counter": 7.0, "mixed": [11.0, 11.0, -3.0, -3.0, 0.0, 0.0]}, null, true, "中文", "11"],
		"shared": [11.0, 11.0, -3.0, -3.0, 0.0, 0.0], "typed_array": [11.0, -11.0, 0.0],
		"typed_dictionary": {"counter": 11.0},
		"clock_error": 3.4694469519536142e-18, "negative_error": -3.4694469519536142e-18,
		"seed": "-9223372036854775807", "state": "9223372036854775807"}
	var original := JSON.stringify(record, "", true, true)
	var path := OUTPUT + "numeric-original.json"
	_check(JsonStore.write_record(path, record) == OK, "write mixed ordinary numeric values")
	_check(JSON.stringify(record, "", true, true) == original and record.counter is int \
		and record.integer_float is float and typed_array[0] is int and typed_dictionary.counter is int,
		"encoding preserves caller values, numeric types and shared typed containers")
	var first := FileAccess.get_file_as_bytes(path)
	_check(not first.is_empty(), "initial numeric snapshot contains file bytes")
	for iteration in range(3):
		var loaded := JsonStore.read_record(path)
		_check(loaded.error == OK, "mixed numeric snapshot decodes successfully")
		if loaded.error != OK:
			return
		_check(loaded.data.size() == expected.size(), "decoded snapshot contains exactly the expected fields")
		for key in expected:
			_check(loaded.data.get(key) == expected[key], "decoded value matches independent expectation: " + key)
		_check(loaded.data.counter is float and loaded.data.typed_array[0] is float \
			and loaded.data.typed_dictionary.counter is float and loaded.data.nested[4] is String,
			"JSON numbers decode as floats while numeric strings remain strings")
		path = OUTPUT + "numeric-restored-%d.json" % iteration
		_check(JsonStore.write_record(path, loaded.data) == OK, "rewrite decoded mixed numeric record")
		_check(FileAccess.get_file_as_bytes(path) == first,
			"first encoding and every decoded numeric rewrite have identical bytes")
		var current := FileAccess.get_file_as_bytes(path)
		_check(JsonStore.write_record(path, {"counter": INF}) == ERR_INVALID_DATA \
			and FileAccess.get_file_as_bytes(path) == current,
			"invalid numeric replacement preserves the immediately preceding snapshot")
		_check(not FileAccess.file_exists(path + ".tmp"), "numeric snapshot leaves no temporary file")

func _json_rejection() -> void:
	var path := OUTPUT + "protected.json"
	_check(JsonStore.write_record(path, {"kept": true}) == OK, "initial valid file")
	var bytes := FileAccess.get_file_as_bytes(path)
	var cyclic: Array = []
	cyclic.append(cyclic)
	var cyclic_dictionary := {}
	cyclic_dictionary["self"] = cyclic_dictionary
	var invalid := [{"value": NAN}, {"value": INF}, {"value": Vector2.ONE},
		{"seed": WIDE_SEED}, {"value": cyclic}, {"value": cyclic_dictionary}, {7: "invalid key"}]
	for record in invalid:
		_check(JsonStore.write_record(path, record) == ERR_INVALID_DATA, "invalid record rejected before write")
		_check(FileAccess.get_file_as_bytes(path) == bytes, "invalid record preserves file")
	cyclic.clear()
	cyclic_dictionary.clear()
	var shared: Array = [true, 0.125]
	_check(JsonStore.write_record(path, {"first": shared, "second": shared}) == OK, "shared acyclic records accepted")

func _json_bad_files() -> void:
	_check(JsonStore.read_record(OUTPUT + "absent.json").error != OK, "missing file")
	var path := OUTPUT + "corrupt.json"
	for encoded in ['{"incomplete":', '[]', 'null', '{"finite": 1e99999}']:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(encoded)
		file.close()
		var bytes := FileAccess.get_file_as_bytes(path)
		var result := JsonStore.read_record(path)
		_check(result.error != OK and not result.message.is_empty(), "bad file returns error and explanation")
		_check(FileAccess.get_file_as_bytes(path) == bytes, "bad file not overwritten")

func _config() -> void:
	var expected := {"difficulty": 2, "game_mode": 4, "map_seed": str(WIDE_SEED), "level": 3, "density": 1,
		"character_id": CharacterProfile.WHITE_ID}
	GameConfig.difficulty = GameConfig.Difficulty.NOVICE
	GameConfig.game_mode = GameConfig.GameMode.NORMAL
	var notifications: Array = []
	var changed := func(_value):
		notifications.append(GameConfig.to_dict())
		GameConfig.difficulty = GameConfig.Difficulty.NOVICE
		GameConfig.game_mode = GameConfig.GameMode.NORMAL
		GameConfig.map_seed = 1
		GameConfig.level = 0
		GameConfig.character_id = CharacterProfile.LAST_ID
		GameConfig.reset_survival_density()
		_check(not GameConfig.from_dict(expected), "nested restore rejected")
	GameConfig.difficulty_changed.connect(changed)
	GameConfig.game_mode_changed.connect(changed)
	_check(GameConfig.from_dict(JSON.parse_string(JSON.stringify(expected, "", true, true))), "valid JSON configuration")
	_check(GameConfig.to_dict() == expected and GameConfig.map_seed == WIDE_SEED, "all fields and wide seed restored")
	_check(notifications == [expected, expected], "both notifications see final data")
	GameConfig.difficulty_changed.disconnect(changed)
	GameConfig.game_mode_changed.disconnect(changed)
	for key in expected:
		var bad := expected.duplicate(true)
		bad[key] = null
		_check(not GameConfig.from_dict(bad) and GameConfig.to_dict() == expected, "missing field atomic rejection " + key)
	for bad_value in [0.5, -1, 3, true]:
		var bad := expected.duplicate(true)
		bad.difficulty = bad_value
		_check(not GameConfig.from_dict(bad) and GameConfig.to_dict() == expected, "invalid difficulty")

func _clock() -> void:
	var clock := GameClock.new()
	add_child(clock)
	clock.set_physics_process(false)
	clock.reset_run(1439, 7)
	clock.advance(0.625)
	var expected := {"total_minutes": 1439, "day_count": 7, "survival_seconds": 0.625,
		"minute_elapsed": 0.625, "milestone_index": 0, "clock_error": 0.0}
	_check(clock.to_dict() == expected, "independent pre-midnight record")
	var restored := GameClock.new()
	add_child(restored)
	restored.set_physics_process(false)
	_check(restored.from_dict(JSON.parse_string(JSON.stringify(expected, "", true, true))), "restore clock")
	restored.advance(0.875)
	_check(restored.total_minutes == 0 and restored.day_count == 8 and restored.survival_seconds == 1.5,
		"midnight keeps previous partial minute")
	var milestone_record := {"total_minutes": 480, "day_count": 8, "survival_seconds": 179.5,
		"minute_elapsed": 0.5, "milestone_index": 0, "clock_error": 0.0}
	var milestones: Array = []
	restored.survival_milestone.connect(func(value): milestones.append(value))
	_check(restored.from_dict(milestone_record) and milestones.is_empty(), "restore does not replay milestones")
	restored.advance(1.0)
	_check(milestones == [180] and restored.survival_seconds == 180.5, "one milestone at saved boundary")
	var after := restored.to_dict()
	_check(restored.from_dict(after), "restore crossed milestone")
	restored.advance(0.25)
	_check(milestones == [180], "crossed milestone never repeats")
	clock.free()
	restored.free()

func _clock_rejection() -> void:
	var clock := GameClock.new()
	add_child(clock)
	clock.set_physics_process(false)
	clock.advance(200.125)
	var expected := clock.to_dict()
	for key in expected:
		var bad := expected.duplicate(true)
		bad[key] = null
		_check(not clock.from_dict(bad) and clock.to_dict() == expected, "clock missing field " + key)
	for pair in [["milestone_index", 0], ["minute_elapsed", 1.5], ["day_count", 0], ["survival_seconds", NAN]]:
		var bad := expected.duplicate(true)
		bad[pair[0]] = pair[1]
		_check(not clock.from_dict(bad) and clock.to_dict() == expected, "invalid clock field")
	var observations: Array = []
	clock.minute_changed.connect(func(_value):
		observations.append(clock.to_dict())
		clock.advance(12.0)
		clock.reset_run()
		_check(not clock.from_dict(expected), "reentrant clock restore refused"))
	_check(clock.from_dict(expected) and observations == [expected] and clock.to_dict() == expected,
		"notifications read complete state and cannot advance it")
	clock.free()

func _weather() -> void:
	var weather := GameWeather.new()
	weather.setup(null)
	add_child(weather)
	weather.setup(null)
	weather.reset_weather(WIDE_SEED)
	weather.set_weather(true, GameWeather.Precipitation.BLIZZARD)
	weather.advance(359.999)
	var expected := weather.to_dict()
	var restored := GameWeather.new()
	add_child(restored)
	restored.setup(null)
	var checks: Array = []
	restored.weather_checked.connect(func(value): checks.append(value))
	_check(restored.from_dict(JSON.parse_string(JSON.stringify(expected, "", true, true))), "restore fractional weather and wide RNG")
	_check(restored.to_dict() == expected and checks.is_empty(), "weather restored without random checks")
	var independent_rng := RandomNumberGenerator.new()
	independent_rng.seed = WIDE_SEED
	var expected_rain := independent_rng.randf() < 0.25
	restored.advance(0.01)
	_check(checks == [expected_rain] and restored.is_raining == expected_rain,
		"one scheduled weather draw after remaining millisecond")
	_check(restored.rains_level == GameWeather.Precipitation.BLIZZARD and restored.rng.state == independent_rng.state,
		"rain type and RNG continuity")
	_check(is_equal_approx(restored.check_remaining, 359.991), "boundary overrun retained")
	weather.free()
	restored.free()

func _weather_rejection() -> void:
	var weather := GameWeather.new()
	add_child(weather)
	weather.setup(null)
	weather.reset_weather(WIDE_SEED)
	weather.advance(12.5)
	var expected := weather.to_dict()
	for key in expected:
		var bad := expected.duplicate(true)
		bad[key] = null
		_check(not weather.from_dict(bad) and weather.to_dict() == expected, "weather missing field " + key)
	for pair in [["next_check_at", 12.49], ["next_check_at", 372.51], ["time", INF], ["rains_level", 3],
		["rng", {"seed": str(WIDE_SEED), "state": "9223372036854775808"}]]:
		var bad := expected.duplicate(true)
		bad[pair[0]] = pair[1]
		_check(not weather.from_dict(bad) and weather.to_dict() == expected, "bad weather state leaves old state")
	var observed: Array = []
	weather.weather_changed.connect(func(_rain, _level):
		observed.append(weather.to_dict())
		weather.advance(360.0)
		weather.check_remaining = -12.0
		weather.set_weather(true, GameWeather.Precipitation.BLIZZARD)
		weather.reset_weather(1)
		_check(not weather.from_dict(expected), "nested weather restore refused"))
	_check(weather.from_dict(expected) and observed == [expected] and weather.to_dict() == expected,
		"weather notification is final and guarded")
	weather.free()

func _integer_boundaries() -> void:
	_check(SaveRecord.vector([1.25, -2.5]), "finite vector record")
	for value in [[1], [1, true], [1, NAN], [1.0e300, 0], Vector2.ONE]:
		_check(not SaveRecord.vector(value), "invalid vector record rejected")
	for value in ["0", "-9223372036854775808", "9223372036854775807", str(WIDE_SEED)]:
		_check(SaveRecord.integer_text(value), "valid signed 64 bit integer " + value)
	for value in ["9223372036854775808", "-9223372036854775809", "01", "+1", "-0", "1.0", "", 1, true]:
		_check(not SaveRecord.integer_text(value), "bad integer representation rejected")
	var rng := RandomNumberGenerator.new()
	rng.seed = WIDE_SEED
	var before := SaveRecord.rng_to_dict(rng)
	_check(not SaveRecord.restore_rng(rng, {"seed": "0", "state": "bad"}) \
		and SaveRecord.rng_to_dict(rng) == before, "bad RNG record leaves both fields unchanged")

func _new_player(host: Node2D) -> Player:
	var player := load("res://character/player/player.tscn").instantiate() as Player
	host.add_child(player)
	player.item_drop_target.container = host
	player.set_physics_process(false)
	player.status.set_physics_process(false)
	player.status.hunger_decrease_rate = 0.0
	player.status.thirst_decrease_rate = 0.0
	player.status._natural_restore_rate = 0.0
	return player

func _nested_inventory() -> InventoryData:
	var data := InventoryData.new()
	var backpack := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_MOUNTAIN_BACKPACK) as Gear
	var nested := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_IMPROVISED_BAG) as Gear
	backpack.durability = 72.5
	nested.durability = 44.25
	for index in range(4):
		var id := ItemTestIds.PROJECT_WATER_BOTTLE if index < 2 else ItemTestIds.PROJECT_CANTEEN
		var item := ItemCreator.create_item_from_id(id) as NumberItem
		item.number = [3, 2, 4, 2][index]
		item.water_remaining = [37.5, 0.0, 12.5, 0.0][index]
		nested.slots[index] = item
	var ration := ItemCreator.create_item_from_id(PROJECT_MRE_RATION_1) as NumberItem
	ration.number = 2
	ration.food_remaining = 50.0
	nested.slots[4] = ration
	backpack.slots[0] = nested
	ration = ItemCreator.create_item_from_id(PROJECT_MRE_RATION_2) as NumberItem
	ration.number = 3
	ration.food_remaining = 25.0
	backpack.slots[1] = ration
	data.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] = backpack
	var weapon := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_M4_CARBINE) as RangedWeapon
	weapon.durability = 63.5
	weapon.round = weapon.get_resource().ammo_types[0].create_instance() as NumberItem
	weapon.round.number = 11
	data.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] = weapon
	return data

func _assert_nested_inventory(data: InventoryData) -> void:
	var backpack := data.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] as Gear
	_check(backpack != null and backpack.durability == 72.5, "Mountain Backpack wear retained")
	if backpack == null: return
	var nested := backpack.slots[0] as Gear
	_check(nested != null and nested.durability == 44.25, "nested Improvised Bag wear retained")
	if nested == null: return
	for index in range(4):
		var item := nested.slots[index] as NumberItem
		var id := ItemTestIds.PROJECT_WATER_BOTTLE if index < 2 else ItemTestIds.PROJECT_CANTEEN
		_check(item != null and item.get_item_id() == id and item.number == [3, 2, 4, 2][index] \
			and item.water_remaining == [37.5, 0.0, 12.5, 0.0][index], "Water Bottle or Canteen quantity and partial or empty water retained")
	_check(nested.slots[4].number == 2 and nested.slots[4].food_remaining == 50.0, "MRE Ration 1 quantity and half food retained")
	_check(backpack.slots[1].number == 3 and backpack.slots[1].food_remaining == 25.0, "MRE Ration 2 quantity and quarter food retained")
	var weapon := data.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] as RangedWeapon
	_check(weapon != null and weapon.durability == 63.5 and weapon.get_round_count() == 11, "M4 Carbine wear and eleven loaded rounds retained")

func _player_round_trips() -> void:
	var host := Node2D.new()
	add_child(host)
	var player := _new_player(host)
	_check(player.inventory.replace_data(_nested_inventory()), "nondefault inventory fixture")
	var expected_status := {"values": {"health": 61.5, "hunger": 71.25, "thirst": 22.5, "temperature": 55.0,
		"radiation": 37.5, "is_sick": true, "is_bleeding": true, "bleed_remaining": 14.25}, "status_remaining": 0.75,
		"radiation_exposure_remaining": 0.5, "radiation_damage_remaining": 2.25,
		"infection_remaining": 3.5, "vitamin_remaining": 6.25, "status_elapsed": 0.25, "vitamin_elapsed": 1.5,
		"clock_error": 0.0, "survival_rng_seed": str(WIDE_SEED), "survival_rng_state": "987654321", "action": {}}
	var expected_progression := {"experience": 816, "learned": ["runner", "metabolism", "eye", "farmer"],
		"bought_count": 2, "passive_elapsed": 9.5, "energy_remaining": 4.25, "notification_shown": true}
	_check(player.status.from_dict(expected_status) and player.progression.from_dict(expected_progression), "independent status and six progression fields")
	player.global_position = Vector2(123.125, -456.5)
	player.last_direction = Vector2(-0.6, 0.8)
	_check(player.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON), "hold restored main weapon")
	var independent_fishing_rng := RandomNumberGenerator.new()
	independent_fishing_rng.seed = WIDE_SEED
	independent_fishing_rng.randi()
	var expected_fishing := {"rng": SaveRecord.rng_to_dict(independent_fishing_rng)}
	var fishing := player.inventory.item_actions.providers.filter(func(value): return value is FishingProvider)[0] as FishingProvider
	_check(fishing.from_dict(expected_fishing), "nondefault fishing stream fixture")
	var expected_fishing_draw := independent_fishing_rng.randi()
	var ground_data := _nested_inventory()
	var ground := WorldItem.create(ground_data.equipment_slots[PlayerInventory.EquipmentType.BACKPACK])
	ground.source = WorldItem.Source.PLAYER
	host.add_child(ground)
	ground.global_position = Vector2(876.5, 543.25)
	var expected := {"player": player.to_dict(), "ground": ground.to_dict()}
	_check(SaveRecord.json_value(expected), "nested items use JSON string keys")
	for round_index in range(2):
		var path := OUTPUT + "player_round_%d.json" % round_index
		_check(JsonStore.write_record(path, expected) == OK, "save aggregate before scene release")
		var before := FileAccess.get_file_as_bytes(path)
		host.free()
		var loaded := JsonStore.read_record(path)
		_check(loaded.error == OK, "read aggregate after scene release")
		if loaded.error != OK: return
		host = Node2D.new()
		add_child(host)
		host.position = Vector2(10, -20)
		player = _new_player(host)
		ground = WorldItem.create(null)
		host.add_child(ground)
		_check(player.from_dict(loaded.data.player) and ground.from_dict(loaded.data.ground), "restore aggregate into new instances")
		_assert_nested_inventory(player.inventory.data)
		ground_data = InventoryData.new()
		ground_data.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] = ground.instance
		var ground_weapon := ItemCreator.from_dict(expected.player.inventory.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON])
		ground_data.equipment_slots[PlayerInventory.EquipmentType.MAIN_WEAPON] = ground_weapon
		_assert_nested_inventory(ground_data)
		_check(player.status.to_dict() == expected_status and player.progression.to_dict() == expected_progression, "independent status and progression after load")
		_check(player.to_dict().fishing == expected_fishing, "player aggregate preserves private fishing stream")
		_check(player.global_position == Vector2(123.125, -456.5) and player.last_direction == Vector2(-0.6, 0.8), "global pose survives translated parent")
		_check(player.weapon_hands.held_slot == PlayerInventory.EquipmentType.MAIN_WEAPON and player.movement_speed() == 135.0, "held weapon and active speed effects")
		_check(ground.global_position == Vector2(876.5, 543.25) and ground.source == WorldItem.Source.PLAYER, "player-dropped global position and origin")
		_check(PlayerInventory.get_inventory_owner(ground.instance) == null and not player.inventory.contains_instance(ground.instance), "ground bag belongs to no inventory")
		var written := JsonStore.write_record(path, {"player": player.to_dict(), "ground": ground.to_dict()})
		var identical := written == OK and FileAccess.get_file_as_bytes(path) == before
		_check(identical, "second encoding has identical bytes")
		print("SAVE_ROUND=%d BYTES_IDENTICAL=%s" % [round_index + 1, str(identical)])
	fishing = player.inventory.item_actions.providers.filter(func(value): return value is FishingProvider)[0] as FishingProvider
	_check(fishing.rng.randi() == expected_fishing_draw, "same private draw after two aggregate loads")
	player.progression.tick(4.249)
	_check(player.movement_speed() == 135.0, "restored boost remains active before deadline")
	player.progression.tick(0.001)
	_check(player.movement_speed() == 110.0, "restored boost expires at deadline")
	host.free()

func _player_facing() -> void:
	var host := Node2D.new()
	add_child(host)
	var source := _new_player(host)
	var data := _nested_inventory()
	data.equipment_slots[PlayerInventory.EquipmentType.PISTOL] = preload("res://item/res/ranged_weapon/kolt_1911.tres").create_instance()
	_check(source.inventory.replace_data(data), "equip M4 Carbine and Kolt 1911 for saved poses")
	var slots := [PlayerInventory.EquipmentType.MAIN_WEAPON, PlayerInventory.EquipmentType.PISTOL, PlayerInventory.EquipmentType.MELEE_WEAPON]
	for index in slots.size():
		for facing in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			source.last_direction = facing
			_check(source.weapon_hands.set_held(slots[index]), "select saved weapon slot")
			var record := source.to_dict()
			for fresh in [false, true]:
				var player := _new_player(host) if fresh else source
				player.last_direction = -facing
				player.animator.show_pose(PlayerState.IDLE, player.weapon_hands.held_slot, -facing, true)
				_check(player.from_dict(record), "restore stationary player while already in Idle")
				_check(player.animator.tree.get("parameters/Idle/blend_position") == float(index), "restored pose uses saved main weapon, pistol or melee blend")
				_check(player.animator.tree.get("parameters/Idle/%d/blend_position" % index) == facing,
					"stationary restored pose immediately uses saved facing %s fresh=%s" % [facing, fresh])
				_check(player.last_direction == facing and player.state_machine.current_name() == PlayerState.IDLE,
					"saved facing and Idle state agree without movement")
				if fresh: player.free()
	_check(source.status.begin_action(2.0, func(): pass, Callable(), false, {"kind": "harvest", "cancellable": true}), "start work before aggregate pose restore")
	var working := source.to_dict()
	var player := _new_player(host)
	_check(player.from_dict(working, func(_action): return {"complete": func(): pass}), "restore work without replaying its start")
	player.animator.tree.advance(0.0)
	_check(player.status.action_runner.active and player.animator.playback.get_current_node() == &"Work", "saved work animation takes priority over refreshed Idle pose")
	player.status.cancel_action()
	player.animator.tree.advance(0.0)
	_check(player.animator.playback.get_current_node() == PlayerState.IDLE and player.animator.tree.get("parameters/Idle/2/blend_position") == Vector2.DOWN,
		"ending saved work returns to its final saved facing")
	var dead := player.to_dict()
	dead.status.values.health = 0.0
	_check(player.from_dict(dead), "restore dead player state")
	player.animator.tree.advance(0.0)
	_check(player.animator.playback.get_current_node() == &"dead", "dead pose remains the death animation")
	host.free()

func _player_rejection() -> void:
	var host := Node2D.new()
	add_child(host)
	var player := _new_player(host)
	var expected := player.to_dict()
	var inventory_before := player.inventory.data
	var generation_before := player.inventory.data_generation
	_check(PlayerRecord.prepare(expected, player.progression.catalog) != null, "default player record passes preflight")
	for key in expected:
		var bad := expected.duplicate(true)
		bad.erase(key)
		_check(not player.from_dict(bad), "missing aggregate field " + key)
	for change in [["position", [INF, 0]], ["facing", [0]], ["held_slot", 6.5],
		["held_slot", PlayerInventory.EquipmentType.MAIN_WEAPON], ["fishing", {"rng": false}]]:
		var bad := expected.duplicate(true)
		bad[change[0]] = change[1]
		_check(not player.from_dict(bad), "invalid aggregate field rejected")
	var bad := expected.duplicate(true)
	bad.status.survival_rng_seed = "9223372036854775808"
	_check(not player.from_dict(bad), "wide RNG overflow rejected")
	bad = expected.duplicate(true)
	bad.progression.learned = ["unknown"]
	_check(not player.from_dict(bad), "bad progression refused before inventory replacement")
	bad = expected.duplicate(true)
	bad.status.action = {"kind": "item", "id": PROJECT_ENERGY_DRINK + 0.5, "portion": 1.0,
		"intent": 0, "remaining": 1.0, "interrupt_on_hit": false}
	_check(not player.from_dict(bad), "fractional project item id cannot alias Energy Drink")
	bad = expected.duplicate(true)
	bad.status.action = {"kind": "item", "id": PROJECT_ENERGY_DRINK, "portion": 0.0,
		"intent": 0, "remaining": 1.0, "interrupt_on_hit": false}
	_check(not player.from_dict(bad), "zero consumption portion refused")
	var duplicated := _nested_inventory().to_dict()
	var backpack: Dictionary = duplicated.equipment_slots[PlayerInventory.EquipmentType.BACKPACK]
	backpack.slots[2] = backpack.slots[0]
	_check(InventoryData.from_dict(duplicated) == null, "shared nested bag record refused")
	backpack.slots[2] = backpack
	_check(InventoryData.from_dict(duplicated) == null, "cyclic nested bag record refused")
	backpack.slots[2] = null
	_check(player.to_dict() == expected and player.inventory.data == inventory_before \
		and player.inventory.data_generation == generation_before and player.input_enabled, "all invalid records preserve live aggregate and inventory generation")
	var nested_rejections: Array = []
	player.inventory.data_replaced.connect(func(_value): nested_rejections.append(not player.from_dict(expected)))
	_check(player.from_dict(expected) and nested_rejections == [true], "aggregate restore notification refuses reentry")
	var generation_after := player.inventory.data_generation
	nested_rejections.clear()
	player.status.bleeding_state_changed.connect(func(_value): nested_rejections.append(not player.from_dict(expected)))
	_check(player.status.from_dict(expected.status) and nested_rejections == [true] \
		and player.inventory.data_generation == generation_after, "status restore listener cannot replace aggregate inventory")
	nested_rejections.clear()
	player.progression.perks_reset.connect(func(): nested_rejections.append(not player.from_dict(expected)))
	_check(player.progression.from_dict(expected.progression) and nested_rejections == [true] \
		and player.inventory.data_generation == generation_after, "progression restore listener cannot replace aggregate inventory")
	host.free()

func _player_consumption() -> void:
	var host := Node2D.new()
	add_child(host)
	var player := _new_player(host)
	var drink := ItemCreator.create_item_from_id(PROJECT_ENERGY_DRINK) as NumberItem
	_check(player.inventory.put_to_inventory(drink), "Energy Drink fixture stored")
	player.inventory.item_actions._consume(drink)
	player.status.tick(1.25)
	var saved := player.to_dict()
	_check(SaveRecord.json_value(saved), "active item action uses JSON string keys")
	_check(saved.status.action == {"kind": "item", "id": PROJECT_ENERGY_DRINK,
		"intent": PlayerStatus.ItemUseKind.CONSUME, "portion": 1.0, "remaining": 0.75, "interrupt_on_hit": false}, "independent consumed item descriptor")
	_check(player.inventory.count_item(PROJECT_ENERGY_DRINK) == 0, "initial cost already paid")
	host.free()
	host = Node2D.new()
	add_child(host)
	player = _new_player(host)
	var completed: Array = []
	player.status.consumption_finished.connect(func(id, _result): completed.append(id))
	_check(player.from_dict(JSON.parse_string(JSON.stringify(saved, "", true, true))), "restore ongoing consumption without source instance")
	_check(player.status.action_runner.active and not player.can_control(), "restored action holds control lock")
	player.status.tick(0.749)
	_check(completed.is_empty() and player.movement_speed() == 100.0, "no early completion")
	player.status.tick(0.001)
	_check(completed == [PROJECT_ENERGY_DRINK] and player.movement_speed() == 125.0 \
		and player.progression.energy_boost_remaining == 10.0, "one completion grants full temporary speed effect")
	player.status.tick(5.0)
	_check(completed == [PROJECT_ENERGY_DRINK] and player.inventory.count_item(PROJECT_ENERGY_DRINK) == 0 \
		and player.can_control(), "effect applied once, no duplicate item or second cost")
	host.free()

func _ground_and_fishing() -> void:
	var host := Node2D.new()
	add_child(host)
	var player := _new_player(host)
	var service_item := WorldItem.create(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_WATER_BOTTLE))
	host.add_child(service_item)
	_check(service_item.source == WorldItem.Source.SERVICE, "generated item has service origin")
	_check(service_item.collect(player.inventory), "collect service Water Bottle")
	var item := player.inventory.find_item(ItemTestIds.PROJECT_WATER_BOTTLE)
	player.inventory.drop_to_world(item)
	var dropped := host.get_children().filter(func(node): return node is WorldItem and not node.is_queued_for_deletion())
	_check(dropped.size() == 1 and dropped[0].source == WorldItem.Source.PLAYER \
		and not dropped[0].persistent_id.is_empty() and dropped[0].instance == item, "collected then dropped item is player-owned ground record")
	var provider := player.inventory.item_actions.providers.filter(func(value): return value is FishingProvider)[0] as FishingProvider
	_check(provider.to_dict() == {"rng": null}, "uninitialized fishing stream stays uninitialized")
	var random_source := RandomNumberGenerator.new()
	random_source.seed = WIDE_SEED
	random_source.randi()
	var rng_record := SaveRecord.rng_to_dict(random_source)
	var next := random_source.randi()
	_check(provider.from_dict({"rng": rng_record}) and provider.rng.randi() == next, "fishing exact next draw after restoration")
	var before := provider.to_dict()
	_check(not provider.from_dict({"rng": {"seed": "0", "state": "overflow"}}) \
		and provider.to_dict() == before, "invalid fishing state preserves stream")
	_check(provider.from_dict({"rng": null}) and provider.rng == null, "restoration can clear lazy random stream")
	host.free()

func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().process_frame

func _loot_fixture(pending: Dictionary = {}) -> Dictionary:
	var host := Node2D.new()
	host.name = "SavedWorldFixture"
	add_child(host)
	var entities := Node2D.new()
	entities.name = "Entities"
	host.add_child(entities)
	var player := _new_player(entities)
	var service := LootService.new()
	service.pending_restore = pending
	service.table = LootTable.new()
	var pool := LootPool.new()
	pool.key = &"saved_items"
	pool.weighted_item_ids = PackedInt32Array([ItemTestIds.PROJECT_WATER_BOTTLE])
	service.table.pools[LootTable.VEHICLE_CIVILIAN] = pool
	service.table.pools[LootTable.VEHICLE_POLICE] = pool
	host.add_child(service)
	service.bind_world(host, entities, [player], WIDE_SEED)
	service.set_physics_process(false)
	service.respawn_timer.paused = true
	var locations := Node2D.new()
	locations.name = "Locations"
	host.add_child(locations)
	var block := LocationTemplate.new()
	block.name = "Block_2_3"
	locations.add_child(block)
	var initial := LootPoint.new()
	initial.name = "Initial"
	initial.pool = pool
	block.add_child(initial)
	var car := load("res://environment/objects/car_regular.tscn").instantiate() as Vehicle
	car.name = "Car"
	var layout_rng := RandomNumberGenerator.new()
	layout_rng.seed = 123
	car.apply_spawn_rng(layout_rng)
	block.add_child(car)
	var search := car.get_node("InteractionArea") as SearchableInteraction
	var point := car.get_node("LootAnchors/LootPoint") as LootPoint
	var door := load("res://environment/building/door.tscn").instantiate() as Door
	door.name = "Door"
	block.add_child(door)
	var tree := load("res://environment/objects/tree_leaves_1.tscn").instantiate() as ChoppableTree
	tree.name = "Tree"
	block.add_child(tree)
	var registry := WorldObjects.new()
	_check(registry.capture(host, locations), "capture stable template objects")
	return {"host": host, "entities": entities, "player": player, "service": service,
		"locations": locations, "block": block, "initial": initial, "car": car, "search": search,
		"point": point, "door": door, "tree": tree, "registry": registry}

func _loot_restore_order() -> void:
	var expected := {"revealed": true, "initial_spawn_done": true}
	var fixture := _loot_fixture({"Block_2_3/Initial": expected,
		"Block_2_3/Car/LootAnchors/LootPoint": expected})
	var search: SearchableInteraction = fixture.search
	var notifications: Array = []
	search.search_finished.connect(func(value): notifications.append(value))
	_check(search.from_dict({"searched": true, "used": true}), "restore searched car before deferred binding")
	var rng_before := SaveRecord.rng_to_dict(fixture.service.rng)
	await _frames(2)
	_check(fixture.service.metrics().ground_items == 0 and notifications.is_empty(), "restored searched and initial points produce no duplicate loot")
	_check(fixture.initial.to_dict() == expected and fixture.point.to_dict() == expected \
		and not search.can_interact() and fixture.car.is_opened() \
		and fixture.car.get_node("Sprite").frame_coords.x == 1, "restored flags and open vehicle frame")
	_check(SaveRecord.rng_to_dict(fixture.service.rng) == rng_before, "suppressed initial generation consumes no random draw")
	search.reset_search()
	_check(search.can_interact() and not fixture.car.is_opened(), "periodic reset reopens search rather than giving items")
	search._on_interact(fixture.player)
	_check(fixture.service.metrics().ground_items == 1 and notifications == [true], "later valid search still produces one item")
	fixture.host.free()
	fixture = _loot_fixture()
	await _frames(2)
	_check(fixture.service.metrics().ground_items == 1 and fixture.initial._initial_spawn_done \
		and not fixture.point._initial_spawn_done and fixture.search.can_interact(), "new initial point spawns once and untouched car waits for search")
	fixture.search._on_interact(fixture.player)
	_check(fixture.service.metrics().ground_items == 2, "unsearched restored world remains searchable")
	fixture.host.free()
	fixture = _loot_fixture({"Block_2_3/Initial": {"revealed": true, "initial_spawn_done": "bad"}})
	await _frames(2)
	_check(fixture.service.restore_failed and fixture.service.metrics().ground_items == 0, "invalid pending state aborts initial generation")
	fixture.host.free()

func _structure_fixture() -> Dictionary:
	var host := Node2D.new()
	add_child(host)
	var locations := Node2D.new()
	host.add_child(locations)
	var block := LocationTemplate.new()
	block.name = "Block_4_5"
	locations.add_child(block)
	var nodes: Array[DestructibleStructure] = []
	for index in VehicleObstacle.SCENES.size():
		var node := load(VehicleObstacle.SCENES[index]).instantiate() as StaticBody2D
		node.name = "Obstacle_%d" % index
		node.position = Vector2(200 * index, 400)
		block.add_child(node)
	_check(VehicleObstacle.install(locations) == 8, "all crushable template hosts have structure health")
	for child in block.get_children():
		nodes.append(child as DestructibleStructure)
		child.set_physics_process(false)
	var registry := WorldObjects.new()
	_check(registry.capture(host, locations), "capture every installed structure host")
	return {"host": host, "nodes": nodes, "registry": registry}

func _structure_records() -> void:
	var fixture := _structure_fixture()
	var registry: WorldObjects = fixture.registry
	var before := registry.to_dict()
	var expected := before.duplicate(true)
	var signals: Array = []
	for index in fixture.nodes.size():
		var node: DestructibleStructure = fixture.nodes[index]
		node.structure_health.health_changed.connect(func(value): signals.append(value))
		node.structure_health.destroyed.connect(func(): signals.append("destroyed"))
		var key := "Block_4_5/Obstacle_%d" % index
		expected[key].state.health = {"health": 0.0 if index % 2 == 0 else 37.25}
		expected[key].state.destroyed = index % 2 == 0
		expected[key].state.cleanup_remaining = 0.375 if index % 2 == 0 else 0.0
	var bad := expected.duplicate(true)
	bad["Block_4_5/Obstacle_7"].state.health.health = 101.0
	_check(not registry.from_dict(bad) and registry.to_dict() == before and signals.is_empty(), "invalid last host prevents every earlier state and notification")
	_check(registry.from_dict(JSON.parse_string(JSON.stringify(expected, "", true, true))), "complete structure host restoration")
	await _frames(2)
	_check(registry.to_dict() == expected and signals.is_empty(), "damage and destruction do not replay health or destroyed events")
	for index in fixture.nodes.size():
		var node: DestructibleStructure = fixture.nodes[index]
		_check(node.collision_layer == (0 if index % 2 == 0 else 2), "host collision matches restored life")
		if index % 2 == 0:
			_check(node.modulate.a == 0.375, "destroyed structure fade uses saved cleanup remainder")
			node.advance(0.25)
			_check(node.cleanup_remaining == 0.125, "cleanup continues rather than restarting")
			node.advance(0.125)
	var tombstones := registry.to_dict()
	fixture.host.free()
	await _frames(1)
	fixture = _structure_fixture()
	_check(fixture.registry.from_dict(tombstones), "removed template structures remain deleted after seed reconstruction")
	_check(fixture.registry.to_dict() == tombstones, "structure tombstones and surviving host values round trip")
	fixture.host.free()

func _runtime_expected_state(factory: String) -> Dictionary:
	if factory in ["fence_h", "fence_v"]:
		return {"health": {"health": 0.0 if factory == "fence_h" else 37.25},
			"destroyed": factory == "fence_h", "cleanup_remaining": 0.375 if factory == "fence_h" else 0.0}
	if factory in ["barbed_wire_h", "barbed_wire_v"]:
		return {"health": {"health": 0.0 if factory == "barbed_wire_h" else 17.25}, "cleanup_remaining": 0.625}
	if factory == "tent":
		return {"health": {"health": 149.0}, "destroyed": false, "cleanup_remaining": 0.0, "noise_remaining": 2.125}
	if factory == "campfire":
		return {"charges": 2, "burn_remaining": 4.25}
	if factory in ["bear_trap", "landmine", "claymore"]:
		var kind := Trap.Kind.BEAR_TRAP if factory == "bear_trap" else Trap.Kind.LANDMINE if factory == "landmine" else Trap.Kind.CLAYMORE
		return {"kind": kind, "armed": factory != "bear_trap", "arm_remaining": 1.25 if factory == "bear_trap" else 0.0,
			"triggered": false, "rng_seed": str(WIDE_SEED), "rng_state": "7654321"}
	if factory.begins_with("crop_"):
		return {"progress": 520.0, "tick_elapsed": 19.5, "mature": false, "withered": false,
			"cleanup_wait_remaining": 300.0, "fade_remaining": 10.0, "rng_seed": str(WIDE_SEED), "rng_state": "7654321"}
	return {"batches": [7, 6, 8], "interval": 0.05, "half_angle": PI / 2.0, "next_batch": 1,
		"remaining": 0.025, "cleanup_remaining": 0.12, "rng_seed": str(WIDE_SEED), "rng_state": "7654321",
		"traces": [{"end": [6000.0, 7000.0], "remaining": 0.0625}]}

func _runtime_fixture(populate := true) -> Dictionary:
	var host := Node2D.new()
	host.position = Vector2(300, -200)
	host.rotation = 0.25
	host.scale = Vector2(1.25, 0.75)
	add_child(host)
	var player := _new_player(host)
	player.progression.grant_perk(&"agronom")
	var registry := RuntimeObjects.new()
	var expected: Dictionary = {"next_id": 14, "objects": []}
	var nodes: Dictionary = {}
	if populate:
		var factories: Array = RuntimeObjects.SCENES.keys()
		factories.append("shrapnel")
		for index in factories.size():
			var factory: String = factories[index]
			var node := ShrapnelBurst.new() as Node2D if factory == "shrapnel" else RuntimeObjects.SCENES[factory].instantiate() as Node2D
			var state := _runtime_expected_state(factory)
			_check(node.from_dict(state), "restore independent factory state before tree " + factory)
			var owner := "player" if node is Crop or factory == "bear_trap" else ""
			if node is Crop: node.bind_planter(player)
			if node is Trap: node.bind_planter(player if owner == "player" else null)
			var pose := [[0.75, 0.25], [-0.125, 1.5], [float(5000 + 300 * index), -125.5]]
			node.transform = Transform2D(Vector2(0.75, 0.25), Vector2(-0.125, 1.5), Vector2(pose[2][0], pose[2][1]))
			var id := "runtime_%d" % (index + 1)
			node.set_meta(RuntimeObjects.ID_META, id)
			host.add_child(node)
			node.set_physics_process(false)
			nodes[factory] = node
			expected.objects.append({"id": id, "factory": factory, "transform": pose, "owner": owner, "state": state})
		expected.objects.sort_custom(func(first, second): return first.id < second.id)
		_check(registry.capture(host, player), "capture all thirteen trusted factories")
	return {"host": host, "player": player, "registry": registry, "expected": expected, "nodes": nodes}

func _runtime_round_trips() -> void:
	var fixture := _runtime_fixture()
	var expected: Dictionary = fixture.expected
	var expected_file := expected.duplicate(true)
	# JSON numbers decode as float, including counters and enum values.
	expected_file.next_id = 14.0
	for record in expected_file.objects:
		if record.factory == "campfire": record.state.charges = 2.0
		elif record.factory in ["bear_trap", "landmine", "claymore"]: record.state.kind = float(record.state.kind)
		elif record.factory == "shrapnel":
			record.state.batches = [7.0, 6.0, 8.0]
			record.state.next_batch = 1.0
	_check(fixture.registry.to_dict() == expected, "all factory fields and matrix axes match independent literal records")
	var path := OUTPUT + "runtime.json"
	_check(JsonStore.write_record(path, fixture.registry.to_dict()) == OK, "write complete runtime file")
	var bytes := FileAccess.get_file_as_bytes(path)
	fixture.host.free()
	for round_index in [1, 2]:
		fixture = _runtime_fixture(false)
		var loaded := JsonStore.read_record(path)
		_check(loaded.error == OK and loaded.data == expected_file, "file contains independent state and decoded numeric types for every factory")
		_check(fixture.registry.from_dict(loaded.data, fixture.host, fixture.player), "restore complete runtime population")
		await _frames(2)
		_check(fixture.registry.to_dict() == expected, "ready and collision synchronization preserve every saved countdown")
		for record in expected.objects:
			var node: Node2D = fixture.registry.node_for(record.id)
			_check(node != null and not node.is_physics_processing(), "restored clocks stay suspended until aggregate activation")
			_check(node.position == Vector2(record.transform[2][0], record.transform[2][1]), "actual root-relative origin retained under transformed root")
			if node is Tent:
				_check(node.roof.frame == 1 and node.heat_source.active and not node.ruins.visible, "damaged tent retains roof frame and shelter")
			elif node is Campfire:
				_check(node.heat_source.active and node.light.enabled and node.light.energy == 0.42500001192092896, "burning campfire restores heat and single-precision fading light")
		_check(JsonStore.write_record(path, fixture.registry.to_dict()) == OK and FileAccess.get_file_as_bytes(path) == bytes,
			"runtime file bytes stable after reconstruction")
		print("RUNTIME_SAVE_ROUND=%d FACTORIES=13 BYTES_IDENTICAL=%s" % [round_index, FileAccess.get_file_as_bytes(path) == bytes])
		fixture.host.free()
	await _frames(2)

func _runtime_rejection() -> void:
	var original := _runtime_fixture()
	var expected: Dictionary = original.expected
	original.host.free()
	var fixture := _runtime_fixture(false)
	var inventory_before: Dictionary = fixture.player.inventory.data.to_dict()
	for mutation in ["factory", "duplicate", "id", "next_id", "pose", "owner", "missing_state", "extra_state", "health", "rng"]:
		var bad := expected.duplicate(true)
		match mutation:
			"factory": bad.objects[-1].factory = "res://world.tscn"
			"duplicate": bad.objects[-1].id = bad.objects[0].id
			"id": bad.objects[-1].id = "runtime_01"
			"next_id": bad.next_id = 1
			"pose": bad.objects[-1].transform = [[0.0, 0.0], [0.0, 0.0], [1.0, 2.0]]
			"owner": bad.objects[-1].owner = "unknown_player"
			"missing_state": bad.objects[-1].state.erase(bad.objects[-1].state.keys()[0])
			"extra_state": bad.objects[-1].state["script"] = "res://world.gd"
			"health":
				for record in bad.objects:
					if record.factory == "tent": record.state.health.health = 301.0
			"rng":
				for record in bad.objects:
					if record.factory == "claymore": record.state.rng_state = "9223372036854775808"
		_check(not fixture.registry.from_dict(bad, fixture.host, fixture.player), "invalid runtime record rejected " + mutation)
		_check(fixture.host.get_child_count() == 1 and fixture.player.inventory.data.to_dict() == inventory_before,
			"failed preparation publishes no nodes and preserves live player")
	_check(fixture.registry.from_dict(expected, fixture.host, fixture.player), "valid restoration still succeeds after every invalid preparation")
	var before: Dictionary = fixture.registry.to_dict()
	_check(not fixture.registry.from_dict(expected, fixture.host, fixture.player) and fixture.registry.to_dict() == before,
		"existing runtime population prevents duplicate restore")
	fixture.host.free()

func _shrapnel_restore() -> void:
	var host := Node2D.new()
	add_child(host)
	var record := _runtime_expected_state("shrapnel")
	var burst := ShrapnelBurst.new()
	_check(burst.from_dict(JSON.parse_string(JSON.stringify(record, "", true, true))), "restore partially fired shrapnel after JSON")
	var batches: Array = []
	burst.batch_fired.connect(func(traces): batches.append(traces))
	host.add_child(burst)
	burst.set_physics_process(false)
	_check(batches.is_empty() and burst.to_dict().next_batch == 1 and burst.get_child_count() == 0, "ready does not replay first seven rays or explosion sound")
	var independent := RandomNumberGenerator.new()
	independent.seed = WIDE_SEED
	independent.state = 7654321
	burst.advance(0.024)
	_check(batches.is_empty(), "second batch waits for saved remainder")
	burst.advance(0.0011)
	_check(batches.size() == 1 and batches[0].size() == 6, "second batch emits six remaining rays once")
	for traces in batches:
		for trace in traces:
			_check(trace.angle == independent.randf_range(-PI / 2.0, PI / 2.0) \
				and trace.range == independent.randf_range(75.0, 225.0), "each continued angle and range follows independent saved random stream")
	burst.advance(0.05)
	_check(batches.size() == 2 and batches[1].size() == 8 and burst.to_dict().next_batch == 3, "last eight rays finish without repeating earlier batches")
	for trace in batches[1]:
		_check(trace.angle == independent.randf_range(-PI / 2.0, PI / 2.0) \
			and trace.range == independent.randf_range(75.0, 225.0), "last batch retains exact random stream")
	_check(burst._rng.randi() == independent.randi(), "next random draw matches after all unfired rays")
	burst.free()
	record.batches = [24]
	record.next_batch = 1
	record.remaining = -0.25
	record.cleanup_remaining = 0.0625
	burst = ShrapnelBurst.new()
	_check(burst.from_dict(record), "finished burst retains negative scheduler phase and positive cleanup remainder")
	host.add_child(burst)
	burst.set_physics_process(false)
	burst.advance(0.03125)
	_check(not burst.is_queued_for_deletion(), "finished burst survives until saved cleanup deadline")
	burst.advance(0.03125)
	_check(burst.is_queued_for_deletion(), "finished burst cleans up at saved deadline without firing")
	host.free()

func _runtime_planter() -> void:
	var fixture := _runtime_fixture()
	var expected: Dictionary = fixture.expected
	fixture.host.free()
	fixture = _runtime_fixture(false)
	var messages: Array = []
	fixture.player.message_requested.connect(func(message, tone): messages.append([message, tone]))
	_check(fixture.registry.from_dict(expected, fixture.host, fixture.player), "restore player-owned crops and unfinished bear trap")
	var bear: Trap
	for record in expected.objects:
		var node: Node2D = fixture.registry.node_for(record.id)
		if node is Crop:
			_check(node.planter.get_ref() == fixture.player and node._agronom_active(), "crop queries current restored planter progression")
			node.tick(0.5)
			_check(node.progress == 540.0 and not node.withered, "restored agronomy applies at pending wither boundary")
		elif node is Trap and node.kind == Trap.Kind.BEAR_TRAP:
			bear = node
	_check(messages.is_empty() and bear != null and bear.planter() == fixture.player, "restore does not report a second completed planting")
	bear.advance(1.125)
	_check(not bear.armed and messages.is_empty(), "arming retains remaining quarter-second boundary")
	bear.advance(0.125)
	_check(bear.armed and bear.planter() == null and messages.size() == 1, "unfinished arming completes once for restored owner")
	bear.advance(10.0)
	_check(messages.size() == 1, "completed arming never repeats hint")
	var ruined := RuntimeObjects.SCENES.tent.instantiate() as Tent
	_check(ruined.from_dict({"health": {"health": 0.0}, "destroyed": true, "cleanup_remaining": 0.0,
		"noise_remaining": 3.25}), "prepare persistent tent ruins")
	fixture.host.add_child(ruined)
	await _frames(2)
	_check(ruined.ruins.visible and not ruined.base.visible and not ruined.roof.visible and not ruined.heat_source.active \
		and not ruined.shelter.is_in_group(&"loot_cull_shelter") and ruined.collision_layer == 0,
		"ruined tent restores shelter and collision removal")
	ruined.advance(1000.0)
	_check(not ruined.is_queued_for_deletion() and ruined.noise_remaining == 3.25, "tent ruins persist without resuming noise or ordinary structure fade")
	fixture.host.free()

func _runtime_identity() -> void:
	var fixture := _runtime_fixture()
	var record: Dictionary = fixture.registry.to_dict()
	fixture.host.free()
	fixture = _runtime_fixture(false)
	_check(fixture.registry.from_dict(record, fixture.host, fixture.player), "restore previous identity allocator")
	var fire := RuntimeObjects.SCENES.campfire.instantiate() as Campfire
	fixture.host.add_child(fire)
	fire.set_physics_process(false)
	_check(fixture.registry.capture(fixture.host, fixture.player) and fire.get_meta(RuntimeObjects.ID_META) == "runtime_14"
		and fixture.registry.to_dict().next_id == 15, "new runtime identity continues beyond loaded objects")
	var bear: Trap
	for child in fixture.host.get_children():
		if child is Trap and child.kind == Trap.Kind.BEAR_TRAP: bear = child
	bear._triggered = true
	_check(not fixture.registry.capture(fixture.host, fixture.player) and fixture.registry.to_dict().is_empty(),
		"pending trigger refuses snapshot before deferred damage publication")
	bear._triggered = false
	_check(fixture.registry.capture(fixture.host, fixture.player) and not fixture.registry.to_dict().is_empty(), "completed action boundary can be captured later")
	fixture.host.free()

func _runtime_terminal_states() -> void:
	var fixture := _runtime_fixture(false)
	var expected := {"next_id": 5, "objects": [
		{"id": "runtime_1", "factory": "tent", "owner": "", "transform": [[1.0, 0.0], [0.0, 1.0], [6000.0, 0.0]],
			"state": {"health": {"health": 0.0}, "destroyed": true, "cleanup_remaining": 0.0, "noise_remaining": 3.25}},
		{"id": "runtime_2", "factory": "campfire", "owner": "", "transform": [[1.0, 0.0], [0.0, 1.0], [6300.0, 0.0]],
			"state": {"charges": 1, "burn_remaining": 0.0}},
		{"id": "runtime_3", "factory": "shrapnel", "owner": "", "transform": [[1.0, 0.0], [0.0, 1.0], [6600.0, 0.0]],
			"state": {"batches": [24], "interval": 0.05, "half_angle": PI, "next_batch": 1,
				"remaining": -0.25, "cleanup_remaining": 0.0625, "rng_seed": str(WIDE_SEED), "rng_state": "7654321", "traces": []}},
		{"id": "runtime_4", "factory": "bear_trap", "owner": "", "transform": [[1.0, 0.0], [0.0, 1.0], [6900.0, 0.0]],
			"state": {"kind": Trap.Kind.BEAR_TRAP, "armed": true, "arm_remaining": 0.0,
				"triggered": false, "rng_seed": "", "rng_state": ""}},
	]}
	var path := OUTPUT + "runtime_terminal.json"
	_check(JsonStore.write_record(path, expected) == OK, "write independent terminal and idle states")
	var bytes := FileAccess.get_file_as_bytes(path)
	for round_index in [1, 2]:
		_check(fixture.registry.from_dict(JsonStore.read_record(path).data, fixture.host, fixture.player), "restore ruins, spent charge, finished rays and empty bear random stream")
		await _frames(2)
		_check(fixture.registry.to_dict() == expected, "terminal and idle records retain all nondefault values")
		var tent := fixture.registry.node_for("runtime_1") as Tent
		var fire := fixture.registry.node_for("runtime_2") as Campfire
		_check(tent.ruins.visible and not tent.heat_source.active and not tent.is_physics_processing(), "restored ruins remain permanent and cold")
		_check(not fire.heat_source.active and not fire.light.enabled and not fire.sound.playing, "unlit used campfire keeps its remaining charge")
		_check(JsonStore.write_record(path, fixture.registry.to_dict()) == OK and FileAccess.get_file_as_bytes(path) == bytes,
			"idle and terminal state file bytes stable across reconstruction")
		if round_index == 2:
			fixture.registry.resume_ticks()
			_check(not tent.is_physics_processing() and fire.is_physics_processing(), "activation starts live clocks while ruined tent stays stopped")
		fixture.host.free()
		if round_index == 1: fixture = _runtime_fixture(false)
	await _frames(2)

func _loot_clock_stream() -> void:
	var fixture := _loot_fixture()
	await _frames(2)
	var service: LootService = fixture.service
	var refresh := EnvironmentRefresh.for_context(fixture.player)
	var independent := RandomNumberGenerator.new()
	independent.seed = WIDE_SEED
	independent.randi()
	var expected := {"elapsed": 1480.0 - 0.125, "cycles": 3,
		"rng": SaveRecord.rng_to_dict(independent), "timer": {"remaining": 0.125, "period": 1480.0, "stopped": false}}
	var expected_environment := {"cycles": 3, "rng": {"seed": str(WIDE_SEED), "state": "123456789"}}
	_check(service.from_dict(expected) and service.to_dict() == expected, "restore actual Timer phase separately from logical elapsed")
	_check(refresh.from_dict(expected_environment) and refresh.to_dict() == expected_environment, "environment stream restores after source service")
	var next := independent.randi()
	_check(service.rng.randi() == next, "restored service next random draw")
	var before := service.to_dict()
	for pair in [["elapsed", 1480.0], ["cycles", 0.5], ["rng", {"seed": "0", "state": "overflow"}],
		["timer", {"remaining": 0.0, "period": 1480.0, "stopped": false}]]:
		var bad := before.duplicate(true)
		bad[pair[0]] = pair[1]
		_check(not service.from_dict(bad) and service.to_dict() == before, "invalid service record preserves random state and Timer")
	var environment_before := refresh.to_dict()
	_check(not refresh.from_dict({"cycles": 4, "rng": expected_environment.rng}) \
		and refresh.to_dict() == environment_before, "environment cannot advance beyond restored service")
	service.tick(0.124)
	_check(service.metrics().cycles == 3, "restored cycle does not fire early")
	service.tick(0.001)
	refresh.sync()
	_check(service.metrics().cycles == 4 and refresh.to_dict().cycles == 4, "one cycle fires at restored boundary")
	_check(refresh.to_dict().rng == expected_environment.rng, "empty environment refill consumes no unrelated random values")
	service.respawn_timer.stop()
	var stopped := service.to_dict()
	_check(service.from_dict(stopped) and service.to_dict() == stopped, "stopped Timer round trip")
	var timeouts: Array = []
	service.respawn_timer.timeout.connect(func(): timeouts.append(true))
	_check(service.from_dict(expected) and refresh.from_dict(expected_environment), "restore Timer again for real physics countdown")
	service.respawn_timer.paused = false
	await _frames(10)
	_check(timeouts == [true] and service.metrics().cycles == 4 and service.to_dict().elapsed < 0.125 \
		and refresh.to_dict().cycles == 4, "restored physical Timer crosses the remaining deadline once")
	fixture.host.free()

func _world_object_records() -> void:
	var fixture := _loot_fixture()
	await _frames(2)
	var registry: WorldObjects = fixture.registry
	_check(WorldObjects.key_for(fixture.door, fixture.host) == "Block_2_3/Door", "coordinate and template-relative identity")
	for key in ["Block_02_3/Door", "Block_16_3/Door", "Block_2_3/../Door", "Block_2_3/@Door", "Block_2_3//Door"]:
		_check(not WorldObjects.valid_key(key), "noncanonical or automatic identity rejected")
	var expected := registry.to_dict()
	_check(expected.size() == 5 and SaveRecord.json_value(expected), "all four supported object kinds are JSON records")
	for bad_key in ["missing", "kind", "opened", "hp", "removed", "state"]:
		var bad := expected.duplicate(true)
		match bad_key:
			"missing": bad.erase("Block_2_3/Door")
			"kind": bad["Block_2_3/Door"]["kind"] = "search"
			"opened": bad["Block_2_3/Door"]["state"]["opened"] = 1
			"hp": bad["Block_2_3/Tree"]["state"]["hp"] = 0.5
			"removed": bad["Block_2_3/Tree"]["removed"] = true
			"state": bad["Block_2_3/Car/InteractionArea"]["state"] = null
		_check(not registry.from_dict(bad) and registry.to_dict() == expected, "bad stable object record rejected before changes " + bad_key)
	var signals: Array = []
	fixture.door.toggled.connect(func(value): signals.append(value))
	fixture.search.search_finished.connect(func(value): signals.append(value))
	expected["Block_2_3/Door"]["state"] = {"opened": true}
	expected["Block_2_3/Tree"]["state"] = {"hp": 0, "felled": true}
	expected["Block_2_3/Car/InteractionArea"]["state"] = {"searched": true, "used": true}
	var ground_before: int = fixture.service.metrics().ground_items
	_check(registry.from_dict(expected), "restore independent opened, felled and searched states")
	await _frames(1)
	_check(registry.to_dict() == expected and fixture.door.frame == 1 and fixture.tree.is_felled() \
		and fixture.tree.get_node("Trunk/TrunkShape").disabled and signals.is_empty() \
		and fixture.service.metrics().ground_items == ground_before, "silent restoration changes collisions and appearance without drops or signals")
	fixture.host.free()

func _world_object_removal() -> void:
	var fixture := _loot_fixture()
	await _frames(2)
	var registry: WorldObjects = fixture.registry
	fixture.tree.free()
	fixture.block.remove_child(fixture.car)
	fixture.car.queue_free()
	var expected := registry.to_dict()
	_check(expected["Block_2_3/Tree"].removed and expected["Block_2_3/Car/InteractionArea"].removed \
		and expected["Block_2_3/Car/LootAnchors/LootPoint"].removed, "removed parent and child records retained")
	fixture.host.free()
	await _frames(1)
	fixture = _loot_fixture(WorldObjects.loot_records(expected))
	_check(fixture.registry.from_dict(expected), "newly generated nodes apply tombstones")
	await _frames(2)
	_check(fixture.registry.to_dict() == expected and fixture.block.get_node_or_null("Tree") == null \
		and fixture.car.get_node_or_null("InteractionArea") == null \
		and fixture.car.get_node_or_null("LootAnchors/LootPoint") == null, "deleted persistent objects stay absent after load")
	_check(fixture.registry.from_dict(expected) and fixture.registry.to_dict() == expected, "reapplying tombstones is idempotent")
	fixture.host.free()

func _generated_world_restore() -> void:
	GameConfig.map_seed = 1
	GameConfig.level = 0
	var world := load("res://world.tscn").instantiate() as GameWorld
	add_child(world)
	for frame in range(60):
		if world.is_world_ready: break
		await _frames(1)
	_check(world.is_world_ready, "generated world finishes stable capture")
	if not world.is_world_ready:
		world.free()
		return
	var expected := world.persistent_nodes.to_dict()
	var initial_count := 0
	for key in expected:
		_check(WorldObjects.valid_key(key), "generated identity is canonical")
		if expected[key].kind == "loot_point":
			initial_count += 1
			expected[key].state = {"revealed": true, "initial_spawn_done": true}
		elif expected[key].kind == "door":
			expected[key].state = {"opened": true}
		elif expected[key].kind == "search":
			expected[key].state = {"searched": true, "used": true}
		elif expected[key].kind == "tree":
			expected[key].state = {"hp": 0, "felled": true}
	_check(initial_count > 500, "generated map captures all ordinary and event loot anchors")
	world.bind_player(null)
	world.free()

	world = load("res://world.tscn").instantiate() as GameWorld
	world.pending_nodes = JSON.parse_string(JSON.stringify(expected, "", true, true))
	add_child(world)
	for frame in range(60):
		if world.is_world_ready: break
		await _frames(1)
	_check(world.is_world_ready and not world.restore_failed and not world.loot_service.restore_failed, "generated restore reaches ready with complete stable key match")
	_check(world.persistent_nodes.to_dict() == expected and world.loot_service.metrics().ground_items == 0,
		"all generated restored anchor and search flags precede initial spawning")
	print("SAVED_WORLD_OBJECTS=%d LOOT_POINTS=%d DUPLICATE_ITEMS=%d" % [expected.size(), initial_count, world.loot_service.metrics().ground_items])
	world.bind_player(null)
	world.free()

func _generated_world_rejection() -> void:
	GameConfig.map_seed = 1
	GameConfig.level = 0
	var world := load("res://world.tscn").instantiate() as GameWorld
	world.pending_nodes = {"Block_2_3/Unknown": {"kind": "door", "removed": false, "state": {"opened": true}}}
	var failures: Array = []
	var ready: Array = []
	world.world_failed.connect(func(message): failures.append(message))
	world.world_ready.connect(func(): ready.append(true))
	add_child(world)
	await _frames(3)
	_check(world.restore_failed and world.loot_service.restore_failed and not world.is_world_ready \
		and not world.player.input_enabled and failures == [world.startup_error] and not world.startup_error.is_empty() \
		and ready.is_empty() and world.loot_service.metrics().ground_items == 0,
		"invalid stable snapshot reports failure once, leaves input locked and generates no loot")
	world.bind_player(null)
	world.free()

func _harvest_fixture() -> Dictionary:
	var fixture := _loot_fixture()
	var paths := {
		"Berry": "res://environment/objects/berry_bush_blue.tscn",
		"Pump": "res://environment/objects/waterpump.tscn",
		"Crop": "res://environment/objects/crop_tomato.tscn",
		"Nest": "res://environment/objects/fishing/fish_nest.tscn",
		"Entrance": "res://bunker/bunker_entrance.tscn",
		"Panel": "res://environment/objects/shooting_range_panel.tscn",
		"Target": "res://environment/objects/shooting_target_base.tscn",
	}
	for name in paths:
		var node: Node2D = load(paths[name]).instantiate()
		node.name = name
		node.position = Vector2(5000, 5000)
		fixture.block.add_child(node)
		node.set_physics_process(false)
		fixture[name] = node
	var slot := FishNestSlot.new()
	slot.name = "Pond"
	fixture.block.add_child(slot)
	slot.set_physics_process(false)
	fixture.Pond = slot
	_check(fixture.registry.capture(fixture.host, fixture.locations), "capture harvest and special site types before pond initialization")
	return fixture

func _pond_period() -> void:
	var fixture := _harvest_fixture()
	await _frames(2)
	var pond := fixture.Pond as FishNestSlot
	var initial := pond.to_dict()
	for step in [[0.125, 0.125, 1.0], [0.125, 0.25, 0.875], [0.125, 2.375, 0.75], [0.125, 2.125, 1.0]]:
		var state := initial.duplicate(true)
		state.remaining = step[0]
		_check(pond.from_dict(state), "prepare independent pond check remainder")
		pond.tick(step[1])
		var record := pond.to_dict()
		_check(record.remaining == step[2] and pond.valid_record(record), "due pond check retains the next remainder within its one-second period")
		var path := OUTPUT + "pond_period.json"
		_check(JsonStore.write_record(path, record) == OK, "write pond check after crossing its boundary")
		var bytes := FileAccess.get_file_as_bytes(path)
		for round_index in [1, 2]:
			_check(pond.from_dict(JsonStore.read_record(path).data), "strictly restore pond remainder from real JSON")
			_check(JsonStore.write_record(path, pond.to_dict()) == OK and FileAccess.get_file_as_bytes(path) == bytes,
				"pond period retains identical file bytes across two restores")
	for index in 240:
		pond.tick(1.0 / 60.0)
		_check(pond.valid_record(pond.to_dict()), "every normal physics step produces a valid persistent pond state")
	fixture.host.free()
	var world := await _complete_world()
	var count := 0
	for key in world.persistent_nodes.to_dict():
		var slot := world.persistent_nodes.node_for(key) as FishNestSlot
		if slot == null: continue
		var state := slot.to_dict()
		state.remaining = 1.0
		_check(slot.from_dict(state), "set generated pond to an independent full check period")
		slot.tick(1.125)
		_check(slot.to_dict().remaining == 0.875 and slot.valid_record(slot.to_dict()), "every generated pond retains its exact post-check remainder")
		count += 1
	_check(count > 0, "real generated world includes persistent ponds")
	var expected := _complete_snapshot(world)
	var path := OUTPUT + "world_pond_period.json"
	_check(not expected.world.is_empty() and JsonStore.write_record(path, expected) == OK, "save full generated world after pond boundary overshoot")
	var bytes := FileAccess.get_file_as_bytes(path)
	world.bind_player(null)
	world.free()
	for round_index in [1, 2]:
		world = await _complete_world(JsonStore.read_record(path).data)
		_check(_complete_snapshot(world) == expected and JsonStore.write_record(path, _complete_snapshot(world)) == OK
			and FileAccess.get_file_as_bytes(path) == bytes, "all pond remainders and full world fields survive two byte-identical file reconstructions")
		world.bind_player(null)
		world.free()
	await _frames(2)

func _harvest_node_round_trips() -> void:
	var fixture := _harvest_fixture()
	await _frames(2)
	var expected: Dictionary = fixture.registry.to_dict()
	expected["Block_2_3/Berry"].state = {"has_berries": false}
	expected["Block_2_3/Pump"].state = {"water": 93.75}
	expected["Block_2_3/Nest"].state = {"present": false, "kind": FishNest.Kind.POND}
	expected["Block_2_3/Entrance"].state = {"discovered": true, "reopen_remaining": 4.5, "clock_error": 0.0000000001}
	expected["Block_2_3/Panel"].state = {"raised": true, "cooldown_remaining": 0.25, "clock_error": -0.0000000001}
	var notifications: Array = []
	fixture.Berry.harvested.connect(func(_a, _i, _n): notifications.append("harvest"))
	fixture.Panel.targets_changed.connect(func(_v): notifications.append("target"))
	_check(fixture.registry.from_dict(expected), "apply independent fractions, absence, discovery and raised targets")
	_check(fixture.Target.raised and notifications.is_empty(), "restored target body raised without toggle or harvest events")
	var first: PackedByteArray
	for round_index in range(2):
		var path := OUTPUT + "harvest_nodes_%d.json" % round_index
		_check(JsonStore.write_record(path, fixture.registry.to_dict()) == OK, "write complete stable harvested nodes")
		if round_index == 0: first = FileAccess.get_file_as_bytes(path)
		else: _check(FileAccess.get_file_as_bytes(path) == first, "second stable file has identical bytes")
		var loaded := JsonStore.read_record(path)
		fixture.host.free()
		fixture = _harvest_fixture()
		_check(loaded.error == OK and fixture.registry.from_dict(loaded.data), "new scene tree restores all stable harvest nodes through JSON")
		await _frames(2)
		_check(fixture.registry.to_dict() == expected, "all stable fields and owned pond nest survive deferred initialization")
		_check(fixture.Pump.water == 93.75 and not fixture.Berry.has_berries and not fixture.Nest.present \
			and fixture.Entrance.discovered and fixture.Target.raised, "observable independent resource and site values")
	var before: Dictionary = fixture.registry.to_dict()
	for bad_key in ["water", "crop", "slot", "fish_kind", "entrance", "target"]:
		var bad := before.duplicate(true)
		match bad_key:
			"water": bad["Block_2_3/Pump"].state.water = -0.001
			"crop": bad["Block_2_3/Crop"].state.tick_elapsed = Crop.GROW_TICK_SECONDS
			"slot": bad["Block_2_3/Pond"].state.position_index = 1.25
			"fish_kind": bad["Block_2_3/Nest"].state.kind = FishNest.Kind.COAST
			"entrance": bad["Block_2_3/Entrance"].state.clock_error = "invalid"
			"target": bad["Block_2_3/Panel"].state.raised = 1
		_check(not fixture.registry.from_dict(bad) and fixture.registry.to_dict() == before,
			"invalid harvest or special site record rejected before changing any node " + bad_key)
	fixture.host.free()

func _crop_json_states() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = WIDE_SEED
	var seed_text := str(random.seed)
	var state_text := str(random.state)
	for scene in ["tomato", "pepper", "squash"]:
		for stage in ["growing", "mature", "withered", "harvested"]:
			var crop: Crop = load("res://environment/objects/crop_%s.tscn" % scene).instantiate()
			var expected := {"progress": 520.0, "tick_elapsed": 19.5, "mature": false, "withered": false,
				"cleanup_wait_remaining": 300.0, "fade_remaining": 10.0, "rng_seed": seed_text, "rng_state": state_text}
			match stage:
				"mature": expected.merge({"progress": 1440.0, "tick_elapsed": 0.0, "mature": true}, true)
				"withered": expected.merge({"progress": 540.0, "tick_elapsed": 0.0, "withered": true, "cleanup_wait_remaining": 150.0}, true)
				"harvested": expected.merge({"progress": 1440.0, "tick_elapsed": 0.0, "withered": true, "cleanup_wait_remaining": 0.0, "fade_remaining": 7.5}, true)
			var path := OUTPUT + "crop_%s_%s.json" % [scene, stage]
			_check(JsonStore.write_record(path, expected) == OK, "write independent crop state")
			var first := FileAccess.get_file_as_bytes(path)
			for round_index in range(2):
				var loaded := JsonStore.read_record(path)
				_check(loaded.error == OK and crop.from_dict(loaded.data) and crop.to_dict() == expected, "complete crop state survives JSON round trip")
				_check(JsonStore.write_record(path, crop.to_dict()) == OK and FileAccess.get_file_as_bytes(path) == first, "crop bytes stable across both rounds")
			var saved := crop.to_dict()
			for patch in [{"rng_state": "9223372036854775808"}, {"rng_seed": WIDE_SEED}, {"tick_elapsed": 0.125, "mature": true}, {"progress": 520.5}]:
				_check(not crop.from_dict(saved.merged(patch, true)) and crop.to_dict() == saved, "invalid crop state and lossy random representations preserve all fields")
			if stage == "growing":
				var reference := RandomNumberGenerator.new()
				reference.seed = WIDE_SEED
				reference.state = state_text.to_int()
				var should_wither := reference.randi_range(1, 4) == 1
				crop.tick(0.499)
				_check(crop.progress == 520.0 and not crop.withered and crop.rng.state == state_text.to_int(), "before growth boundary no repeated random draw")
				crop.tick(0.001)
				_check(crop.progress == 540.0 and crop.withered == should_wither and crop.rng.state == reference.state, "growth boundary draws exactly one preserved random value")
			elif stage == "harvested":
				_check(is_equal_approx(crop.modulate.a, 0.75), "restored cleanup opacity follows exact saved remainder")
				crop.tick(7.499)
				_check(not crop.is_queued_for_deletion(), "cleanup preserves node until remaining fade elapses")
				crop.tick(0.001)
				_check(crop.is_queued_for_deletion(), "cleanup removes at saved boundary")
			crop.free()

func _pond_json_state() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = WIDE_SEED
	var expected := {"present": false, "position_index": 2, "outside": false, "remaining": 0.25,
		"rng_seed": str(random.seed), "rng_state": str(random.state)}
	var path := OUTPUT + "pond.json"
	_check(JsonStore.write_record(path, expected) == OK, "write independent depleted pond record")
	var slot := FishNestSlot.new()
	var decoded := JsonStore.read_record(path)
	_check(slot.from_dict(decoded.data) and slot.to_dict() == expected and slot.rng.state == random.state,
		"pre-tree restoration creates absent nest at saved index without random draw")
	var fixture := _loot_fixture()
	slot.position = Vector2(10000, 10000)
	fixture.block.add_child(slot)
	slot.set_physics_process(false)
	await _frames(2)
	_check(slot.to_dict() == expected and slot.nest.position == slot.candidate_positions[2] and not slot.nest.present,
		"deferred initialization never respawns or moves restored nest")
	_check(JsonStore.write_record(path, slot.to_dict()) == OK and JsonStore.read_record(path).data == decoded.data, "pond JSON remains identical after entering tree")
	var fraction := expected.merged({"position_index": 2.25}, true)
	_check(not slot.from_dict(fraction) and slot.to_dict() == expected, "fractional index rejected without random draw")
	slot.nest._user = weakref(fixture.player)
	_check(not slot.from_dict(expected) and slot.to_dict() == expected, "reserved pond nest blocks aggregate replacement")
	slot.nest._user = null
	slot.tick(0.25)
	fixture.player.global_position = slot.to_global(slot.pond_center)
	var next_index := random.randi_range(0, slot.candidate_positions.size() - 1)
	slot.tick(1.0)
	_check(slot.nest.present and slot.position_index == next_index and slot.rng.state == random.state,
		"reentry regenerates once from independently restored random stream")
	fixture.host.free()

func _coastal_json_state() -> void:
	var fixture := _loot_fixture()
	var source: Node = load("res://environment/ground.tscn").instantiate()
	var sand := source.get_node("SandLayer") as TileMapLayer
	source.sand_layer = sand
	source.water_layer = source.get_node("WaterLayer") as TileMapLayer
	source._render_boundary()
	sand.owner = null
	source.remove_child(sand)
	source.free()
	var ground := Node2D.new()
	ground.name = "Ground"
	ground.add_child(sand)
	fixture.host.add_child(ground)
	var random := RandomNumberGenerator.new()
	random.seed = WIDE_SEED
	var expected := {"remaining": 19.5, "rng_seed": str(random.seed), "rng_state": str(random.state),
		"nests": [{"position": [30.0, 4000.0], "present": false}, {"position": [16290.0, 9000.0], "present": true}]}
	var path := OUTPUT + "coastal.json"
	_check(JsonStore.write_record(path, expected) == OK, "write independent two-shore depleted and active record")
	var first := FileAccess.get_file_as_bytes(path)
	var decoded := JsonStore.read_record(path)
	var fishing := CoastalFishing.new()
	fishing.service = fixture.service
	var missing := sand.local_to_map(Vector2(16290, 9000))
	var tile_source := sand.get_cell_source_id(missing)
	var atlas := sand.get_cell_atlas_coords(missing)
	var alternative := sand.get_cell_alternative_tile(missing)
	_check(tile_source >= 0, "saved eastern shore originally has sand")
	sand.erase_cell(missing)
	_check(fishing.from_dict(decoded.data) and fishing.restore_status == &"pending", "pre-tree structural validation retains pending coast record")
	fixture.service.add_child(fishing)
	fishing.set_physics_process(false)
	_check(fishing.restore_status == &"failed" and fishing.nests.is_empty() and fishing.pending_restore_data() == decoded.data,
		"missing second shore applies neither nest nor random state")
	sand.set_cell(missing, tile_source, atlas, alternative)
	_check(fishing.retry_pending_restore() and fishing.restore_status == &"applied" and fishing.to_dict() == expected,
		"both valid shores restore full record after explicit retry")
	for round_index in range(2):
		_check(JsonStore.write_record(path, fishing.to_dict()) == OK and FileAccess.get_file_as_bytes(path) == first, "coast bytes stable through two file round trips")
		_check(fishing.from_dict(JsonStore.read_record(path).data) and fishing.to_dict() == expected, "coast record reapplies complete exact random and nest state")
	var before := fishing.to_dict()
	for patch in [{"rng_state": "+1"}, {"rng_seed": "9223372036854775808"}, {"remaining": -0.001}]:
		_check(not fishing.from_dict(expected.merged(patch, true)) and fishing.to_dict() == before, "invalid coast state rejected before replacing nests")
	_check(fishing.rng.randi() == random.randi(), "next coast random sample matches independent generator")
	fixture.host.free()

func _parent_removal() -> void:
	var fixture := _harvest_fixture()
	var pump: WaterPump = fixture.Pump
	var child := LootPoint.new()
	child.name = "ChildAnchor"
	child.spawn_on_ready = false
	pump.add_child(child)
	_check(fixture.registry.capture(fixture.host, fixture.locations), "capture persistent parent and child")
	var before: Dictionary = fixture.registry.to_dict()
	var bad := before.duplicate(true)
	bad["Block_2_3/Pump"] = {"kind": "water_pump", "removed": true, "state": {}}
	_check(not fixture.registry.from_dict(bad) and fixture.registry.to_dict() == before,
		"removed persistent parent cannot retain live child record")
	bad["Block_2_3/Pump"] = []
	_check(not fixture.registry.from_dict(bad) and fixture.registry.to_dict() == before, "invalid parent type rejected safely before hierarchy inspection")
	pump.queue_free()
	var removed: Dictionary = fixture.registry.to_dict()
	_check(removed["Block_2_3/Pump"].removed and removed["Block_2_3/Pump/ChildAnchor"].removed \
		and removed["Block_2_3/Pump/ChildAnchor"].state == {}, "queued parent yields child tombstone before actual freeing")
	fixture.host.free()
