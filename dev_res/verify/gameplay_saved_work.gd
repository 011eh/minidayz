extends Node

const OUTPUT := "res://dev_res/verify/out/save/"
const INFECTION_LOSS_PER_SECOND := 1.0 / 5.0
const PLANTS := {
	"tomato_seeds_pack": ["craft", "crop_tomato", "shovel"],
	"pepper_seeds_pack": ["craft", "crop_pepper", "pickaxe"],
	"zucchini_seeds_pack": ["craft", "crop_squash", "pitchfork"],
	"tomato": ["status_item", "crop_tomato", "shovel"],
	"bell_pepper": ["status_item", "crop_pepper", "pickaxe"],
	"zucchini": ["status_item", "crop_squash", "pitchfork"],
}
const DEPLOYMENTS := {
	"fence": [3.0, [["wood_sticks", 5], ["wood_piles", 1]], ["fence_h", "fence_v"]],
	"campfire": [3.0, [["campfire_kit", 1]], ["campfire"]],
	"tent": [5.0, [["civilian_tent", 1]], ["tent"]],
	"bear_trap": [1.0, [["bear_trap", 1]], ["bear_trap"]],
	"landmine": [0.5, [["landmine", 1]], ["landmine"]],
	"claymore": [0.5, [["claymore", 1]], ["claymore", "claymore", "claymore", "claymore"]],
	"barbed_wire": [3.0, [["barbed_wire", 1]], ["barbed_wire_h", "barbed_wire_v"]],
}
const CRAFTS := [
	["bag", ItemTestIds.PROJECT_ROPE, 1, ItemTestIds.PROJECT_BURLAP_SACK, 1, ItemTestIds.PROJECT_BAG, 5.0, true],
	["upgrade_bag", ItemTestIds.PROJECT_WOOD_STICKS, 3, ItemTestIds.PROJECT_BAG, 1, ItemTestIds.PROJECT_IMPROVISED_BAG, 5.0, true],
	["campfire_rag", ItemTestIds.PROJECT_WOOD_PILES, 1, ItemTestIds.PROJECT_RAG, 1, ItemTestIds.PROJECT_CAMPFIRE_KIT, 3.0, false],
	["campfire_papers", ItemTestIds.PROJECT_WOOD_PILES, 1, ItemTestIds.PROJECT_PAPERS, 1, ItemTestIds.PROJECT_CAMPFIRE_KIT, 3.0, false],
	["campfire_sticks", ItemTestIds.PROJECT_WOOD_PILES, 1, ItemTestIds.PROJECT_WOOD_STICKS, 3, ItemTestIds.PROJECT_CAMPFIRE_KIT, 3.0, false],
	["arrow_army_knife", ItemTestIds.PROJECT_WOOD_STICKS, 4, ItemTestIds.PROJECT_ARMY_KNIFE, 1, ItemTestIds.PROJECT_CRAFTED_ARROW, 5.0, false],
	["arrow_cleaver", ItemTestIds.PROJECT_WOOD_STICKS, 4, ItemTestIds.PROJECT_CLEAVER, 1, ItemTestIds.PROJECT_CRAFTED_ARROW, 5.0, false],
	["arrow_hunting_knife", ItemTestIds.PROJECT_WOOD_STICKS, 4, ItemTestIds.PROJECT_HUNTING_KNIFE, 1, ItemTestIds.PROJECT_CRAFTED_ARROW, 5.0, false],
	["bow", ItemTestIds.PROJECT_ASHWOOD_STICK, 1, ItemTestIds.PROJECT_ROPE, 1, ItemTestIds.PROJECT_IMPROVISED_BOW, 5.0, true],
	["fishing_rod", ItemTestIds.PROJECT_ASHWOOD_STICK, 1, ItemTestIds.PROJECT_ROPE, 1, ItemTestIds.PROJECT_BASIC_FISHING_ROD, 4.0, true],
]
const RAW_FOODS := [
	["rabbit_meat", ItemTestIds.PROJECT_RABBIT_MEAT, ItemTestIds.PROJECT_COOKED_RABBIT_MEAT, 25.0, 10.0],
	["raw_steak", ItemTestIds.PROJECT_RAW_STEAK, ItemTestIds.PROJECT_COOKED_STEAK, 25.0, 10.0],
	["herring", ItemTestIds.PROJECT_HERRING, ItemTestIds.PROJECT_SMALL_FISH_FILLET, 20.0, 10.0],
	["perch", ItemTestIds.PROJECT_PERCH, ItemTestIds.PROJECT_BIG_FISH_FILLET, 30.0, 15.0],
	["ruffe", ItemTestIds.PROJECT_RUFFE, ItemTestIds.PROJECT_SMALL_FISH_FILLET, 20.0, 10.0],
	["salmon", ItemTestIds.PROJECT_SALMON, ItemTestIds.PROJECT_BIG_FISH_FILLET, 30.0, 15.0],
]
const PUMP_USES := [
	["drink", -1, 0.0, 100.0, 75.0, 0.0],
	["water_bottle", ItemTestIds.PROJECT_WATER_BOTTLE, 37.5, 100.0, 68.75, 100.0],
	["canteen", ItemTestIds.PROJECT_CANTEEN, 12.5, 50.0, 0.0, 63.0],
]
const FISHING_USES := [
	["pond_basic_rare", false, ItemTestIds.PROJECT_BASIC_FISHING_ROD, 25.0, ItemTestIds.PROJECT_PERCH],
	["pond_spinning_miss", false, ItemTestIds.PROJECT_SPINNING_FISHING_ROD, 10.0, -1],
	["coast_basic_common", true, ItemTestIds.PROJECT_BASIC_FISHING_ROD, 25.0, ItemTestIds.PROJECT_HERRING],
	["coast_spinning_rare", true, ItemTestIds.PROJECT_SPINNING_FISHING_ROD, 10.0, ItemTestIds.PROJECT_SALMON],
]

var _suite: Node

func register(suite: Node, entries: Dictionary) -> void:
	_suite = suite
	for source in PLANTS:
		for ground in [false, true]:
			for outcome in ["complete", "cancel"]:
				entries["saved_work_planting_%s_%s_%s" % [source, "ground" if ground else "inventory", outcome]] = _planting.bind(source, ground, outcome)
	for key in DEPLOYMENTS:
		for rotation in DEPLOYMENTS[key][2].size():
			for outcome in ["complete", "cancel"]:
				entries["saved_work_deployment_%s_%d_%s" % [key, rotation, outcome]] = _deployment.bind(key, rotation, outcome)
	entries["saved_work_invalid_planting_descriptions_and_locations"] = _invalid_planting
	entries["saved_work_invalid_deployment_descriptions_and_locations"] = _invalid_deployment
	entries["saved_work_binding_gate_and_active_controller_isolation"] = _binding_gate
	entries["complete_world_planting_work_two_file_round_trips"] = _whole_world.bind("planting")
	entries["complete_world_deployment_work_two_file_round_trips"] = _whole_world.bind("deployment")
	for spec in CRAFTS:
		for outcome in ["complete", "cancel"]:
			entries["complete_world_craft_work_%s_%s" % [spec[0], outcome]] = _whole_craft.bind(spec, outcome)
	for spec in RAW_FOODS:
		for intent in ["eat_raw", "cook"]:
			for outcome in ["complete", "cancel"]:
				entries["complete_world_raw_food_work_%s_%s_%s" % [spec[0], intent, outcome]] = _whole_raw_food.bind(spec, intent, outcome)
	for spec in PUMP_USES:
		for outcome in ["complete", "cancel"]:
			entries["complete_world_pump_work_%s_%s" % [spec[0], outcome]] = _whole_pump.bind(spec, outcome)
	for spec in FISHING_USES:
		for outcome in ["complete", "cancel"]:
			entries["complete_world_fishing_work_%s_%s" % [spec[0], outcome]] = _whole_fishing.bind(spec, outcome)

	for source in PLANTS:
		for outcome in ["complete", "cancel"]:
			entries["saved_work_service_planting_%s_%s" % [source, outcome]] = _planting.bind(source, true, outcome, true)
	for key in DEPLOYMENTS:
		if key == "tent":
			continue
		for rotation in DEPLOYMENTS[key][2].size():
			for outcome in ["complete", "cancel"]:
				entries["saved_work_service_deployment_%s_%d_%s" % [key, rotation, outcome]] = _deployment.bind(key, rotation, outcome, true)
	entries["saved_work_service_tent_requires_equipped_material"] = _ground_tent
	for spec in CRAFTS:
		for source_kind in ["service_first", "service_second", "service_both"]:
			if spec[0] == "upgrade_bag" and source_kind != "service_first":
				continue
			for outcome in ["complete", "cancel"]:
				entries["complete_world_service_craft_work_%s_%s_%s" % [spec[0], source_kind, outcome]] = _whole_craft.bind(spec, outcome, source_kind)
	for spec in RAW_FOODS:
		for intent in ["eat_raw", "cook"]:
			for outcome in ["complete", "cancel"]:
				entries["complete_world_service_raw_food_work_%s_%s_%s" % [spec[0], intent, outcome]] = _whole_raw_food.bind(spec, intent, outcome, true)
	for spec in PUMP_USES:
		if spec[1] == -1:
			continue
		for outcome in ["complete", "cancel"]:
			entries["complete_world_service_pump_work_%s_%s" % [spec[0], outcome]] = _whole_pump.bind(spec, outcome, true)
	for spec in FISHING_USES:
		for outcome in ["complete", "cancel"]:
			entries["complete_world_service_fishing_work_%s_%s" % [spec[0], outcome]] = _whole_fishing.bind(spec, outcome, true)

func _service_material(actor: Player, service: LootService, item: Item) -> WorldItem:
	var node := service.spawn_item_at(actor.global_position, item.get_item_id(), actor, null, false)
	_check(node != null and node.source == WorldItem.Source.SERVICE, "real loot service provides the named refreshed material")
	if node != null:
		node.instance = item
		node.global_position = actor.global_position
	return node

func _check_material_records(data: Dictionary, sources: Dictionary, service: LootService) -> void:
	var expected: Dictionary = {}
	for source in sources.values():
		if source.kind != "ground":
			continue
		for node in service._ground_items():
			if node.persistent_id == source.persistent_id and node.source == WorldItem.Source.SERVICE:
				expected[source.persistent_id] = source.item_state
	var records: Array = data.get("action_items", [])
	_check(records.size() == expected.size(), "exactly the referenced service material identities enter the action subrecord")
	for record in records:
		_check(record.source == WorldItem.Source.SERVICE and expected.has(record.persistent_id) and record.item == expected[record.persistent_id], "service action records retain independently captured exact identity and item state")

func _ground_tent() -> void:
	var fixture := _fixture()
	var items := _materials(fixture.actor, "tent", fixture.loot, true)
	await _suite._frames(3)
	var controller := fixture.actor.deploy_controller as DeployController
	var entry := controller.catalog.for_key(&"tent")
	_check(not controller.can_start(entry, items) and not controller.start(entry, items), "civilian tent deployment still requires its material to be equipped")
	_check(not fixture.actor.status.action_runner.active and _snapshot(fixture).dropped == {"items": []}, "rejected ground tent starts no action and leaves saving available")
	fixture.host.free()
	await _suite._frames(2)

func _check(value: bool, message: String) -> void:
	_suite._check(value, message)

func _fixture() -> Dictionary:
	var host := Node2D.new()
	host.position = Vector2(120, 250)
	add_child(host)
	var actor: Player = _suite._new_player(host)
	actor.global_position = Vector2(-5000, -3000)
	actor.progression.set_physics_process(false)
	var service := LootService.new()
	host.add_child(service)
	service.bind_world(host, host, [actor], 42)
	service.respawn_timer.stop()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	rng.randi()
	var plant := actor.plant_controller as PlantController
	plant.entities_root = host
	plant.soil_query = func(_position): return &""
	plant.effect_rng = rng
	plant.set_physics_process(false)
	var deploy := actor.deploy_controller as DeployController
	deploy.entities_root = host
	deploy.surface_query = func(_shape, _transform): return &""
	deploy.effect_rng = rng
	deploy.follow_mouse = false
	deploy.set_physics_process(false)
	return {"host": host, "actor": actor, "loot": service, "rng": rng, "dropped": DroppedItems.new()}

func _snapshot(fixture: Dictionary) -> Dictionary:
	var player: Dictionary = fixture.actor.to_dict()
	var sources: Dictionary = fixture.actor.inventory.item_actions.pending_action_sources()
	_check(fixture.dropped.capture(fixture.host, fixture.loot, sources), "capture player drops and necessary service action materials")
	if player.status.action.has("sources"):
		player.status.action.sources = sources
	return {"player": player, "dropped": fixture.dropped.to_dict(), "rng": SaveRecord.rng_to_dict(fixture.rng)}

func _state_differences(expected: Variant, actual: Variant, path := "") -> void:
	if expected == actual:
		return
	if expected is Dictionary and actual is Dictionary:
		for key in actual:
			if not expected.has(key): print("WORK_STATE_DIFFERENCE extra=%s value=%s" % [path + "/" + str(key), actual[key]])
		for key in expected:
			_state_differences(expected[key], actual.get(key), path + "/" + str(key))
	elif expected is Array and actual is Array and expected.size() == actual.size():
		for index in expected.size():
			_state_differences(expected[index], actual[index], path + "/" + str(index))
	else:
		print("WORK_STATE_DIFFERENCE path=%s expected=%s actual=%s" % [path, expected, actual])

func _resolve(action: Dictionary, actor: Player) -> Dictionary:
	_check(actor.can_bind_saved_action() and not actor.input_enabled, "only the aggregate resolver window prepares work with input locked")
	if action.kind == "planting":
		return actor.plant_controller.restore_action(action)
	return actor.deploy_controller.restore_action(action)

func _restore(record: Dictionary) -> Dictionary:
	var fixture := _fixture()
	fixture.actor.global_position = Vector2(record.player.position[0], record.player.position[1])
	_check(SaveRecord.restore_rng(fixture.rng, record.rng), "restore the same injected world effect random stream")
	_check(fixture.dropped.from_dict(record.dropped, fixture.host, fixture.loot, record.player.status.action.get("sources", {})), "restore ground sources before binding the player action")
	await _suite._frames(3)
	_check(fixture.actor.from_dict(record.player, _resolve.bind(fixture.actor)), "bind saved work after inventory and held tool are synchronized")
	return fixture

func _plant_source(fixture: Dictionary, source: String, ground: bool, service_source := false) -> Item:
	var actor := fixture.actor as Player
	var spec: Array = PLANTS[source]
	_check(actor.inventory.put_to_inventory(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_MOUNTAIN_BACKPACK)), "equip storage for seed or fruit")
	var tool := ItemCreator.create_from_resource(load("res://item/res/melee_weapon/%s.tres" % spec[2])) as DurabilityItem
	tool.durability = 63.25
	_check(actor.inventory.put_to_inventory(tool), "equip the named gardening tool with independent wear")
	actor.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
	var item := ItemCreator.create_from_resource(load("res://item/res/%s/%s.tres" % [spec[0], source]))
	if item is DurabilityItem:
		item.durability = 30.0
	else:
		item.number = 3
	if service_source:
		_service_material(actor, fixture.loot, item)
	elif ground:
		_check(actor.item_drop_target.drop_item(item, actor.global_position), "drop a PLAYER source with stable identity")
	else:
		_check(actor.inventory.store_item(item), "store the exact planting source")
	return item

func _planting(source: String, ground: bool, outcome: String, service_source := false) -> void:
	var fixture := _fixture()
	var item := _plant_source(fixture, source, ground, service_source)
	await _suite._frames(3)
	_check(fixture.actor.plant_controller.start(item), "start five-second work using the named seed or fruit")
	fixture.actor.status.tick(4.5)
	var expected := _snapshot(fixture)
	if service_source:
		_check_material_records(expected.dropped, expected.player.status.action.sources, fixture.loot)
	var path := OUTPUT + "planting_%s_%s_%s.json" % [source, "service" if service_source else str(ground), outcome]
	_check(JsonStore.write_record(path, expected) == OK, "write paid-later planting work with half a second remaining")
	var bytes := FileAccess.get_file_as_bytes(path)
	fixture.host.free()
	for round_index in [1, 2]:
		fixture = await _restore(JsonStore.read_record(path).data)
		_state_differences(expected, _snapshot(fixture))
		_check(_snapshot(fixture) == expected, "planting source, held tool, remaining time, location and random stream match independent saved state")
		_check(not fixture.actor.plant_controller._sound.playing, "restoring planting never replays its start sound")
		_check(JsonStore.write_record(path, _snapshot(fixture)) == OK and FileAccess.get_file_as_bytes(path) == bytes, "both reconstructed planting files are byte identical")
		if round_index == 1:
			fixture.host.free()
	var actor := fixture.actor as Player
	item = actor.inventory.item_actions.resolve_item_source(expected.player.status.action.sources.item)
	var tool := actor.weapon_hands.held_item() as DurabilityItem
	var crops: Array[Crop] = []
	actor.plant_controller.planted.connect(func(crop): crops.append(crop); crop.set_physics_process(false))
	actor.status.tick(0.499)
	_check(crops.is_empty() and (item.durability == 30.0 if item is DurabilityItem else item.number == 3), "no planting output or cost before the saved deadline")
	if outcome == "cancel":
		actor.status.cancel_action()
	actor.status.tick(0.0011)
	actor.status.tick(1.0)
	_check(not actor.status.action_runner.active and not actor.plant_controller.active and actor.locks.allows(ControlLocks.ALL), "completion or cancellation releases action controls")
	_check(tool.durability == 63.25, "planting does not wear the held tool")
	if outcome == "cancel":
		_check(crops.is_empty() and (item.durability == 30.0 if item is DurabilityItem else item.number == 3), "cancelled restored planting keeps exact sources and publishes nothing")
	else:
		_check(crops.size() == 1 and (item.durability == 10.0 if item is DurabilityItem else item.number == 2), "restored planting publishes once and spends twenty seed wear or one fruit")
		if not crops.is_empty():
			_check(crops[0].scene_file_path == "res://environment/objects/%s.tscn" % PLANTS[source][1] \
				and crops[0].global_position == actor.global_position + Vector2(0, 10) and crops[0].progress == 0.0 \
				and crops[0].planter.get_ref() == actor, "the independently named crop starts at the restored planter's feet")
	_check(not _snapshot(fixture).dropped.has("action_items"), "finished or cancelled planting excludes refreshed materials from the next save")
	fixture.host.free()
	await _suite._frames(2)

func _materials(actor: Player, key: String, service: LootService = null, service_source := false) -> Array[Item]:
	var items: Array[Item] = []
	_check(actor.inventory.put_to_inventory(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_MOUNTAIN_BACKPACK)), "provide deployment material storage")
	for material in DEPLOYMENTS[key][1]:
		var folder := "gear" if key == "tent" else "number_item"
		var item := ItemCreator.create_from_resource(load("res://item/res/%s/%s.tres" % [folder, material[0]]))
		if item is NumberItem:
			item.number = mini(material[1] + 2, item.resource.stack_limit)
		else:
			item.durability = 71.25
		if service_source:
			_service_material(actor, service, item)
		else:
			_check(actor.inventory.put_to_inventory(item) if key == "tent" else actor.inventory.store_item(item), "store or equip each independently named material")
		items.append(item)
	return items

func _start_deployment(fixture: Dictionary, key: String, rotation: int, service_source := false) -> void:
	var actor := fixture.actor as Player
	var items := _materials(actor, key, fixture.loot if service_source else null, service_source)
	var controller := actor.deploy_controller as DeployController
	var entry := controller.catalog.for_key(StringName(key))
	if not controller.can_start(entry, items):
		print("WORK_START_CONTEXT key=%s live=%s state=%s matches=%s can_act=%s sources=%s" % [key, controller._actor_live(actor), controller.state, entry.matches(items), actor.inventory.item_actions.can_act(), items.map(func(item): return actor.inventory.item_actions.capture_item_source(item))])
	_check(controller.start(entry, items), "start the trusted deployment entry")
	if controller.state == DeployController.State.PREVIEW:
		controller.set_preview_position(actor.global_position + Vector2(60, 0))
		for turn in rotation:
			_check(controller.rotate(), "choose the independent orientation")
		_check(controller.confirm(), "start the entry's timed deployment")
	_check(actor.status.to_dict().action.duration == DEPLOYMENTS[key][0], "duration matches the independently specified entry")
	actor.status.tick(DEPLOYMENTS[key][0] - 0.25)
	if key == "tent":
		items[0].durability = 60.0

func _deployment(key: String, rotation: int, outcome: String, service_source := false) -> void:
	var fixture := _fixture()
	_start_deployment(fixture, key, rotation, service_source)
	var expected := _snapshot(fixture)
	if service_source:
		_check_material_records(expected.dropped, expected.player.status.action.sources, fixture.loot)
	var path := OUTPUT + "deployment_%s_%d_%s_%s.json" % [key, rotation, outcome, "service" if service_source else "inventory"]
	_check(JsonStore.write_record(path, expected) == OK, "save nondefault material state and quarter-second work remainder")
	var bytes := FileAccess.get_file_as_bytes(path)
	fixture.host.free()
	for round_index in [1, 2]:
		fixture = await _restore(JsonStore.read_record(path).data)
		_check(_snapshot(fixture) == expected, "all sources, pose, variant, remaining time and random stream survive reconstruction")
		var controller := fixture.actor.deploy_controller as DeployController
		_check(controller.state == DeployController.State.BUILDING and controller.ghost != null \
			and not controller._sound.playing and controller.ghost.global_position == Vector2(expected.player.status.action.position[0], expected.player.status.action.position[1]),
			"restore the building ghost at its saved position without replaying its sound or preview")
		_check(JsonStore.write_record(path, _snapshot(fixture)) == OK and FileAccess.get_file_as_bytes(path) == bytes, "both reconstructed deployment files are byte identical")
		if round_index == 1:
			fixture.host.free()
	var actor := fixture.actor as Player
	var inventory := actor.inventory.data.to_dict()
	var materials: Array[Item] = []
	var material_states: Array[Dictionary] = []
	for source in expected.player.status.action.sources.values():
		var material := actor.inventory.item_actions.resolve_item_source(source)
		_check(material != null, "deployment binds the exact restored material identity")
		materials.append(material)
		material_states.append(material.to_dict())
	var nodes: Array[Node2D] = []
	actor.deploy_controller.deployed.connect(func(node): nodes.append(node); node.set_physics_process(false))
	actor.status.tick(0.249)
	_check(nodes.is_empty() and actor.inventory.data.to_dict() == inventory and materials.map(func(item): return item.to_dict()) == material_states, "no deployment output or material cost before the saved deadline")
	if outcome == "cancel":
		actor.status.cancel_action()
	actor.status.tick(0.0011)
	actor.status.tick(1.0)
	_check(not actor.status.action_runner.active and actor.deploy_controller.state == DeployController.State.IDLE \
		and actor.locks.allows(ControlLocks.ALL), "restored deployment completion and cancellation release controls")
	if outcome == "cancel":
		_check(nodes.is_empty() and actor.inventory.data.to_dict() == inventory and materials.map(func(item): return item.to_dict()) == material_states, "cancelled restored deployment keeps all material instances and wear")
	else:
		_check(nodes.size() == 1, "deployment publishes exactly one structure")
		for index in materials.size():
			var material := materials[index]
			var cost: int = DEPLOYMENTS[key][1][index][1]
			_check(not Item.is_live(material) if key == "tent" else material.number == material_states[index].number - cost, "only the independently specified selected material cost is paid once")
		if not nodes.is_empty():
			_check(nodes[0].scene_file_path == "res://deploy/%s.tscn" % DEPLOYMENTS[key][2][rotation] \
				and nodes[0].global_position == Vector2(expected.player.status.action.position[0], expected.player.status.action.position[1]) \
				and is_zero_approx(wrapf(nodes[0].global_rotation - expected.player.status.action.angle, -PI, PI)), "independently named scene and saved transform are published")
	_check(not _snapshot(fixture).dropped.has("action_items"), "finished or cancelled deployment excludes service materials from the next save")
	fixture.host.free()
	await _suite._frames(2)

func _invalid_planting() -> void:
	var fixture := _fixture()
	var item := _plant_source(fixture, "tomato_seeds_pack", false)
	_check(fixture.actor.plant_controller.start(item), "prepare valid planting input")
	fixture.actor.status.tick(4.5)
	var expected := _snapshot(fixture)
	fixture.host.free()
	for mutation in ["scene", "id", "tool", "wear", "duration", "remaining", "hit", "cancel", "position", "source", "soil", "vehicle", "warm", "provider"]:
		fixture = _fixture()
		var bad: Dictionary = expected.player.duplicate(true)
		match mutation:
			"scene": bad.status.action.crop_scene = "res://world.tscn"
			"id": bad.status.action.project_item_id = ItemTestIds.PROJECT_TOMATO
			"tool": bad.held_slot = PlayerInventory.EquipmentType.MAIN_WEAPON
			"wear": bad.status.action.sources.tool.item_state.durability = 1.0
			"duration": bad.status.action.duration = 6.0
			"remaining": bad.status.action.remaining = 6.0
			"hit": bad.status.action.interrupt_on_hit = true
			"cancel": bad.status.action.cancellable = false
			"position": bad.status.action.position[0] += 1.0
			"source": bad.status.action.sources.item.equipment_slot = -1
			"soil": fixture.actor.plant_controller.soil_query = func(_position): return &"map_edge"
			"vehicle": fixture.actor.plant_controller.vehicle_query = func(_actor): return true
			"warm": fixture.actor.plant_controller.restricted_query = func(_actor, _position): return true
			"provider": fixture.actor.inventory.item_actions.unregister_provider(&"planting")
		_check(not fixture.actor.from_dict(bad, _resolve.bind(fixture.actor)), "invalid planting rejects without loading untrusted resources: " + mutation)
		_check(not fixture.actor.plant_controller.active and not fixture.actor.status.action_runner.active, "failed planting binding publishes no work or crop")
		fixture.host.free()
	await _suite._frames(2)

func _invalid_deployment() -> void:
	var fixture := _fixture()
	_start_deployment(fixture, "fence", 1)
	var expected := _snapshot(fixture)
	fixture.host.free()
	for mutation in ["catalog", "entry", "variant", "angle", "duration", "remaining", "hit", "cancel", "far", "source", "roles", "quantity", "soil", "restriction", "configuration"]:
		fixture = _fixture()
		var bad: Dictionary = expected.player.duplicate(true)
		match mutation:
			"catalog": bad.status.action.catalog = "res://world.tscn"
			"entry": bad.status.action.entry = "unregistered"
			"variant": bad.status.action.variant = 0.5
			"angle": bad.status.action.angle = 0.1
			"duration": bad.status.action.duration = 1.0
			"remaining": bad.status.action.remaining = 4.0
			"hit": bad.status.action.interrupt_on_hit = true
			"cancel": bad.status.action.cancellable = false
			"far": bad.status.action.position[0] += 1000.0
			"source": bad.status.action.sources["0"].equipment_slot = -1
			"roles": bad.status.action.sources.extra = bad.status.action.sources["0"].duplicate(true)
			"quantity": bad.status.action.sources["0"].item_state.number += 1
			"soil": fixture.actor.deploy_controller.surface_query = func(_shape, _transform): return &"water"
			"restriction": fixture.actor.deploy_controller.restricted_query = func(_actor, _position): return true
			"configuration":
				fixture.actor.deploy_controller.surface_query = func(_shape, _transform):
					fixture.actor.deploy_controller.restricted_query = func(_actor, _position): return false
					return &""
		_check(not fixture.actor.from_dict(bad, _resolve.bind(fixture.actor)), "invalid deployment rejects before publishing work: " + mutation)
		_check(fixture.actor.deploy_controller.state == DeployController.State.IDLE and fixture.actor.deploy_controller.ghost == null \
			and not fixture.actor.status.action_runner.active, "failed deployment binding creates no ghost, structure or action")
		fixture.host.free()
	await _suite._frames(2)

func _binding_gate() -> void:
	var fixture := _fixture()
	var item := _plant_source(fixture, "tomato_seeds_pack", false)
	_check(fixture.actor.plant_controller.start(item), "start original work before aggregate isolation checks")
	fixture.actor.status.tick(1.0)
	var record := _snapshot(fixture)
	var generation: int = fixture.actor.inventory.data_generation
	_check(not fixture.actor.from_dict(record.player, _resolve.bind(fixture.actor)) \
		and _snapshot(fixture) == record and fixture.actor.inventory.data_generation == generation,
		"an already active planting controller cannot be overwritten or cleaned by a new resolver")
	fixture.actor.status.cancel_action()
	_check(fixture.actor.plant_controller.restore_action(record.player.status.action).is_empty(), "direct planting restore cannot bypass the aggregate permission gate")
	fixture.host.free()
	fixture = _fixture()
	_start_deployment(fixture, "fence", 0)
	record = _snapshot(fixture)
	generation = fixture.actor.inventory.data_generation
	_check(not fixture.actor.from_dict(record.player, _resolve.bind(fixture.actor)) \
		and _snapshot(fixture) == record and fixture.actor.inventory.data_generation == generation,
		"an already active deployment controller retains its original action and sources")
	fixture.actor.status.cancel_action()
	_check(fixture.actor.deploy_controller.restore_action(record.player.status.action).is_empty(), "direct deployment restore cannot bypass the aggregate permission gate")
	fixture.host.free()
	await _suite._frames(2)

func _whole_world(kind: String) -> void:
	var world: GameWorld = await _suite._complete_world()
	var fixture := {"actor": world.player}
	if kind == "planting":
		var found := false
		var origin := world.player.global_position
		var source := _plant_source(fixture, "tomato_seeds_pack", false)
		for x in range(-6, 7):
			for y in range(-6, 7):
				world.player.global_position = origin + Vector2(x * 100, y * 100)
				if world.player.plant_controller.placement_reason() == &"":
					found = true
					break
			if found: break
		_check(found and world.player.plant_controller.start(source), "plant on a real generated tillable cell")
		world.player.status.tick(4.5)
	else:
		_start_deployment(fixture, "campfire", 0)
	var expected: Dictionary = _suite._complete_snapshot(world)
	_check(not expected.world.is_empty(), "full world captures ongoing " + kind + ": " + world.save_error)
	if expected.world.is_empty():
		print("WORK_INVALID_PLAYER_RECORD ", world.player.to_dict())
	var path := OUTPUT + "complete_world_%s_work.json" % kind
	_check(JsonStore.write_record(path, expected) == OK, "write complete world work and every registered subsystem")
	var bytes := FileAccess.get_file_as_bytes(path)
	world.bind_player(null)
	world.free()
	for round_index in [1, 2]:
		world = await _suite._complete_world(JsonStore.read_record(path).data)
		_check(_suite._complete_snapshot(world) == expected and world.player.status.action_runner.active, "full world and ongoing work retain all saved values")
		_check(JsonStore.write_record(path, _suite._complete_snapshot(world)) == OK and FileAccess.get_file_as_bytes(path) == bytes,
			"complete world work stays byte identical across two reconstructions")
		if round_index == 1:
			world.bind_player(null)
			world.free()
	var outputs: Array[Node2D] = []
	if kind == "planting": world.player.plant_controller.planted.connect(func(node): outputs.append(node); node.set_physics_process(false))
	else: world.player.deploy_controller.deployed.connect(func(node): outputs.append(node); node.set_physics_process(false))
	world.player.status.tick(0.251 if kind == "deployment" else 0.501)
	world.player.status.tick(1.0)
	_check(outputs.size() == 1 and not world.player.status.action_runner.active, "full world work completes and publishes exactly once")
	world.bind_player(null)
	world.free()
	await _suite._frames(2)

func _release_world(world: GameWorld) -> void:
	world.bind_player(null)
	world.free()

func _work_actor(actor: Player) -> void:
	actor.status.hunger_decrease_rate = 0.0
	actor.status.thirst_decrease_rate = 0.0
	actor.status._natural_restore_rate = 0.0

func _round_trip_work(world: GameWorld, purpose: String) -> GameWorld:
	var expected: Dictionary = _suite._complete_snapshot(world)
	_check(not expected.world.is_empty(), "capture complete ongoing work: " + world.save_error)
	var working: bool = not expected.world.is_empty() and not expected.world.player.status.action.is_empty()
	_check(working, "complete world work fixture must have a started persistent action")
	if not working:
		_release_world(world)
		return null
	var path := OUTPUT + "complete_world_%s.json" % purpose
	_check_material_records(expected.world.dropped, expected.world.player.status.action.get("sources", {}), world.loot_service)
	_check(JsonStore.write_record(path, expected) == OK, "write all registered systems and the ongoing action")
	var bytes := FileAccess.get_file_as_bytes(path)
	_release_world(world)
	await _suite._frames(2)
	for round_index in [1, 2]:
		world = await _suite._complete_world(JsonStore.read_record(path).data)
		if not world.is_world_ready or world.restore_failed:
			print("WORK_LOAD_FAILURE purpose=%s round=%d message=%s" % [purpose, round_index, world.startup_error])
			_release_world(world)
			await _suite._frames(2)
			return null
		_work_actor(world.player)
		var actual: Dictionary = _suite._complete_snapshot(world)
		if actual != expected:
			_state_differences(expected, actual)
		_check(actual == expected and world.player.status.action_runner.active,
			"both reconstructed worlds preserve every saved value and remaining work")
		_check(JsonStore.write_record(path, actual) == OK and FileAccess.get_file_as_bytes(path) == bytes,
			"both complete world files retain identical original bytes")
		print("WORK_FILE_ROUND=%d PURPOSE=%s ALL_SECTIONS_EQUAL=%s BYTES_IDENTICAL=%s" % [round_index, purpose,
			actual == expected, FileAccess.get_file_as_bytes(path) == bytes])
		if round_index == 1:
			_release_world(world)
			await _suite._frames(2)
	return world

func _player_ground(world: GameWorld, project_item_id: int) -> Array[WorldItem]:
	var items: Array[WorldItem] = []
	for node in world.entities.get_children():
		if node is WorldItem and not node.is_queued_for_deletion() and node.source == WorldItem.Source.PLAYER \
				and node.get_item_id() == project_item_id:
			items.append(node)
	return items

func _whole_craft(spec: Array, outcome: String, source_kind := "player_first") -> void:
	var world: GameWorld = await _suite._complete_world()
	var actor := world.player
	_work_actor(actor)
	var first := ItemCreator.create_item_from_id(spec[1]) as NumberItem
	first.number = spec[2]
	var second := ItemCreator.create_item_from_id(spec[3])
	if second is NumberItem:
		second.number = spec[4]
	elif second is DurabilityItem:
		second.durability = 37.25
	if second is Gear:
		var contents := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_CRANBERRY) as NumberItem
		contents.number = 2
		second.set_slot(0, contents)
		_check(actor.inventory.put_to_inventory(second), "equip the bag and its nested original contents")
	else:
		_check(actor.inventory.put_to_inventory(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_MOUNTAIN_BACKPACK)), "provide storage for craft outputs")
		if source_kind in ["service_second", "service_both"]:
			_service_material(actor, world.loot_service, second)
		else:
			_check(actor.inventory.put_to_inventory(second), "store or equip the exact second craft source")
		if second is DurabilityItem and source_kind not in ["service_second", "service_both"]:
			actor.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
	if source_kind in ["service_first", "service_both"]:
		_service_material(actor, world.loot_service, first)
	else:
		_check(actor.item_drop_target.drop_item(first, actor.global_position), "craft with a stable PLAYER ground source")
	await _suite._frames(3)
	var service := actor.inventory.item_actions
	var chosen: ItemActions.ItemAction
	var output_name := "Craft " + ItemCreator.get_resource(spec[5]).item_name
	for option in service.create_crafting_options(first, second):
		if option.name == output_name:
			chosen = option
	_check(chosen != null, "the independently named craft option is available")
	if chosen == null:
		_release_world(world)
		return
	chosen.action.call()
	_check(actor.status.item_use_remaining == spec[6], "craft duration matches the independent recipe specification")
	actor.status.tick(spec[6] - 0.25)
	var action: Dictionary = actor.status.to_dict().action
	world = await _round_trip_work(world, "craft_%s_%s_%s" % [spec[0], outcome, source_kind])
	if world == null:
		return
	actor = world.player
	service = actor.inventory.item_actions
	action = world.to_dict().player.status.action
	first = service.resolve_item_source(action.sources.first) as NumberItem
	second = service.resolve_item_source(action.sources.second)
	_check(first != null and second != null and action.sources.first.kind == "ground" \
		and action.sources.second.kind == ("ground" if source_kind in ["service_second", "service_both"] else "inventory"), "restored recipe sources resolve to separate live item trees")
	if first == null or second == null:
		_release_world(world)
		return
	var before := actor.inventory.data.to_dict()
	var first_before := first.to_dict()
	var second_before := second.to_dict()
	var events: Array = []
	service.craft_finished.connect(func(_recipe, success): events.append(success))
	actor.status.tick(0.249)
	_check(events.is_empty() and actor.inventory.data.to_dict() == before and first.to_dict() == first_before \
		and second.to_dict() == second_before, "no craft cost, wear, nested-content movement or output before the saved deadline")
	if outcome == "cancel":
		actor.status.cancel_action()
	actor.status.tick(0.0011)
	actor.status.tick(1.0)
	_check(not actor.status.action_runner.active and actor.locks.allows(ControlLocks.ALL), "craft completion or cancellation releases work controls")
	var outputs := _player_ground(world, spec[5])
	if outcome == "cancel":
		_check(events.is_empty() and actor.inventory.data.to_dict() == before and first.to_dict() == first_before \
			and second.to_dict() == second_before and outputs.is_empty(), "cancelled restored craft preserves exact ingredients and nested contents")
	else:
		_check(events == [true] and first.number == 0 and not Item.is_live(first), "craft completes once and consumes the exact selected ground stack")
		var quantity := 4 if spec[0].begins_with("arrow_") else 1
		if spec[7]:
			_check(outputs.size() == 1 and actor.inventory.count_item(spec[5]) == 0, "bag, bow and rod outputs drop at the player's feet")
			if outputs.size() == 1:
				_check(outputs[0].global_position == actor.global_position, "crafted ground output uses the restored player's exact position")
				if outputs[0].instance is DurabilityItem:
					_check(outputs[0].instance.durability == 100.0, "crafted durable output starts at full durability")
		else:
			_check(outputs.is_empty() and actor.inventory.count_item(spec[5]) == quantity, "one campfire kit or four arrows enter the restored inventory")
		if spec[0].begins_with("arrow_"):
			_check(Item.is_live(second) and second.durability == 25.25, "four arrows wear the same restored knife by twelve durability")
		else:
			_check(not Item.is_live(second), "the named second ingredient is consumed exactly once")
		if spec[0] == "upgrade_bag":
			var contents := _player_ground(world, ItemTestIds.PROJECT_CRANBERRY)
			_check(contents.size() == 1 and contents[0].instance.number == 2 and actor.inventory.count_item(ItemTestIds.PROJECT_CRANBERRY) == 0,
				"consuming the equipped bag drops its two original nested berries once")
	_check(not world.to_dict().dropped.has("action_items"), "finished or cancelled work excludes refreshed materials from the next save")
	_release_world(world)
	await _suite._frames(2)

func _whole_raw_food(spec: Array, intent: String, outcome: String, service_source := false) -> void:
	var world: GameWorld = await _suite._complete_world()
	var actor := world.player
	_work_actor(actor)
	_check(actor.inventory.put_to_inventory(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_MOUNTAIN_BACKPACK)),
		"provide independent storage space for cooked food outputs")
	actor.status.hunger = 40.0
	actor.status.thirst = 40.0
	actor.status.survival_rng.seed = 42
	var item := ItemCreator.create_item_from_id(spec[1]) as NumberItem
	item.number = 2
	if service_source:
		_service_material(actor, world.loot_service, item)
	else:
		_check(actor.inventory.store_item(item), "store two of the independently named raw food")
	if intent == "cook":
		var fire := preload("res://deploy/campfire.tscn").instantiate() as Campfire
		fire.position = world.entities.to_local(actor.global_position)
		world.entities.add_child(fire)
		fire.set_physics_process(false)
		_check(fire.ignite(), "ignite a real runtime fireplace for the saved cooking target")
	await _suite._frames(3)
	var service := actor.inventory.item_actions
	var provider := service._find_provider(&"raw_food") as RawFoodProvider
	provider.execute(item, service.create_context(world.inventory_ui), [StringName(intent)])
	var duration := 5.0 if intent == "cook" else 3.0
	_check(actor.status.item_use_remaining == duration, "named food action starts with its independent duration")
	actor.status.tick(duration - 0.25)
	world = await _round_trip_work(world, "raw_food_%s_%s_%s_%s" % [spec[0], intent, outcome, "service" if service_source else "inventory"])
	if world == null:
		return
	actor = world.player
	service = actor.inventory.item_actions
	var action: Dictionary = world.to_dict().player.status.action
	item = service.resolve_item_source(action.sources.item) as NumberItem
	_check(item != null and item.number == 2, "raw food source resolves to the exact restored two-portion stack")
	if item == null:
		_release_world(world)
		return
	if intent == "cook":
		var fire := world.world_actions.target_for(action.target, world) as Campfire
		_check(action.target.begins_with("runtime/") and fire != null and fire.is_available(true),
			"saved cooking finds its genuine restored burning runtime fireplace")
	var random := RandomNumberGenerator.new()
	random.seed = actor.status.survival_rng.seed
	random.state = actor.status.survival_rng.state
	var state_before := random.state
	var infected := random.randf() < 0.5
	var expected_random_state := random.state if intent == "eat_raw" and outcome == "complete" else state_before
	var events: Array = []
	actor.status.consumption_finished.connect(func(id, result): events.append([id, result]))
	actor.status.tick(0.249)
	_check(item.number == 2 and events.is_empty() and actor.status.hunger == 40.0 and actor.status.thirst == 40.0,
		"saved food waits until its deadline before spending or applying nutrition")
	if outcome == "cancel":
		actor.status.cancel_action()
	actor.status.tick(0.0011)
	actor.status.tick(1.0)
	var consumed := outcome == "complete"
	var ate := consumed and intent == "eat_raw"
	_check(item.number == (1 if consumed else 2) and not actor.status.action_runner.active and actor.locks.allows(ControlLocks.ALL),
		"food completion spends one portion once; cancellation preserves both portions and releases controls")
	var infection_loss := INFECTION_LOSS_PER_SECOND * 1.0001 if ate and infected else 0.0
	_check(is_equal_approx(actor.status.hunger, 40.0 + (spec[3] if ate else 0.0) - infection_loss) \
		and is_equal_approx(actor.status.thirst, 40.0 + (spec[4] if ate else 0.0) - infection_loss),
		"restored raw food applies independently specified nutrition only on eating completion")
	_check(actor.status.is_sick == (ate and infected) and actor.status.survival_rng.state == expected_random_state,
		"saved infection draw continues exactly once for eating and stays untouched for cooking or cancellation")
	_check(events.size() == (1 if ate else 0) and (not ate or events[0][0] == spec[1]),
		"only completed eating publishes one consumption notification for the named project food")
	if ate and events.size() == 1:
		_check(events[0][1].hunger_gain == spec[3] and events[0][1].thirst_gain == spec[4],
			"consumption notification reports the exact independent nutrition before subsequent infection loss")
	_check(actor.inventory.count_item(spec[2]) == (1 if consumed and intent == "cook" else 0) and _player_ground(world, spec[2]).is_empty(),
		"only completed cooking stores one independently named cooked output")
	random.state = expected_random_state
	_check(actor.status.survival_rng.randi() == random.randi(), "next survival random draw matches after two reconstructed worlds")
	_check(not world.to_dict().dropped.has("action_items"), "finished or cancelled work excludes refreshed materials from the next save")
	_release_world(world)
	await _suite._frames(2)

func _whole_pump(spec: Array, outcome: String, service_source := false) -> void:
	var world: GameWorld = await _suite._complete_world()
	var actor := world.player
	_work_actor(actor)
	actor.status.thirst = 40.0
	var pump: WaterPump
	for key in world.persistent_nodes.to_dict():
		var node := world.persistent_nodes.node_for(key)
		if node is WaterPump:
			pump = node
			break
	_check(pump != null, "generated world has a registered template water pump")
	if pump == null:
		_release_world(world)
		return
	pump.water = spec[3]
	actor.global_position = pump.get_node(^"InteractionArea").global_position
	var item: NumberItem
	if spec[1] != -1:
		item = ItemCreator.create_item_from_id(spec[1]) as NumberItem
		item.number = 2
		item.water_remaining = spec[2]
		if service_source:
			_service_material(actor, world.loot_service, item)
		else:
			_check(actor.inventory.store_item(item), "store the named partial water container independently of quantity")
	await _suite._frames(3)
	_check(WaterPump.find_for(actor) == pump, "real restored reach area can find the registered pump")
	var started := pump.drink(actor) if item == null else pump.fill(actor, item)
	_check(started, "begin a real two-second pump use")
	if not started:
		_release_world(world)
		await _suite._frames(2)
		return
	actor.status.tick(1.75)
	world = await _round_trip_work(world, "pump_%s_%s_%s" % [spec[0], outcome, "service" if service_source else "inventory"])
	if world == null:
		return
	actor = world.player
	var action: Dictionary = world.to_dict().player.status.action
	pump = world.world_actions.target_for(action.target, world) as WaterPump
	_check(pump != null and action.target.begins_with("template/"), "pump reservation resolves to the same stable template identity")
	if pump == null:
		_release_world(world)
		return
	if spec[1] != -1:
		item = actor.inventory.item_actions.resolve_item_source(action.sources.item) as NumberItem
		_check(item != null and item.number == 2 and item.water_remaining == spec[2], "restored pump source keeps exact count and partial water")
		if item == null:
			_release_world(world)
			return
	var events: Array = []
	actor.status.consumption_finished.connect(func(id, _result): events.append(id))
	actor.status.tick(0.249)
	_check(pump.water == spec[3] and actor.status.thirst == 40.0 and (item == null or item.water_remaining == spec[2]),
		"restored pump waits before changing stock, thirst or container contents")
	if outcome == "cancel":
		actor.status.cancel_action()
	actor.status.tick(0.0011)
	actor.status.tick(1.0)
	var completed := outcome == "complete"
	_check(pump.water == (spec[4] if completed else spec[3]) and pump.available(),
		"pump completion applies the independent stock cost once and cancellation spends nothing")
	_check(actor.status.thirst == (65.0 if completed and item == null else 40.0) and events.is_empty(),
		"direct drinking gains twenty-five thirst once and never emits an item-consumption event")
	if item != null:
		_check(item.number == 2 and item.water_remaining == (spec[5] if completed else spec[2]),
			"Water Bottle fills at double pump stock ratio; Canteen rounds a partial fill without changing quantity")
	_check(not actor.status.action_runner.active and actor.locks.allows(ControlLocks.ALL), "pump completion and cancellation release restored work controls")
	_check(not world.to_dict().dropped.has("action_items"), "finished or cancelled work excludes refreshed materials from the next save")
	_release_world(world)
	await _suite._frames(2)

func _independent_catch(random: RandomNumberGenerator, coast: bool) -> int:
	if random.randf() < 0.2:
		return -1
	var rare := random.rand_weighted(PackedFloat32Array([4, 1])) == 1
	return (ItemTestIds.PROJECT_SALMON if rare else ItemTestIds.PROJECT_HERRING) if coast \
		else (ItemTestIds.PROJECT_PERCH if rare else ItemTestIds.PROJECT_RUFFE)

func _whole_fishing(spec: Array, outcome: String, service_source := false) -> void:
	var world: GameWorld = await _suite._complete_world()
	var actor := world.player
	_work_actor(actor)
	_check(actor.inventory.put_to_inventory(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_MOUNTAIN_BACKPACK)),
		"provide independent storage space for a rod and the caught fish")
	var nest: FishNest
	if spec[1]:
		var coastal := CoastalFishing.for_context(actor)
		_check(coastal != null, "generated surface provides the real coastal fishing service")
		if coastal != null:
			coastal.set_physics_process(false)
			for shore_y in range(60, int(CoastalFishing.MAP_PIXELS), 300):
				actor.global_position = world.ground.to_global(Vector2(300, shore_y))
				coastal.tick(20.0)
				if not coastal.nests.is_empty():
					nest = coastal.nests[0]
					break
	else:
		for key in world.persistent_nodes.to_dict():
			var slot := world.persistent_nodes.node_for(key) as FishNestSlot
			if slot != null and is_instance_valid(slot.nest) and slot.nest.present:
				nest = slot.nest
				break
	_check(nest != null, "generated pond or shoreline provides a genuine stable fishing target")
	if nest == null:
		_release_world(world)
		return
	actor.global_position = nest.global_position
	var rod := ItemCreator.create_item_from_id(spec[2]) as DurabilityItem
	rod.durability = 71.25
	if service_source:
		_service_material(actor, world.loot_service, rod)
	else:
		_check(actor.inventory.store_item(rod), "store the independently named rod with nondefault wear")
	var provider := actor.inventory.item_actions._find_provider(&"fishing") as FishingProvider
	provider.rng = RandomNumberGenerator.new()
	var independent := RandomNumberGenerator.new()
	var found := false
	for seed_value in range(1, 200):
		independent.seed = seed_value
		if _independent_catch(independent, spec[1]) == spec[4]:
			provider.rng.seed = seed_value
			found = true
			break
	_check(found, "fixed random source covers the named common, rare or missed catch without replacing the real table")
	await _suite._frames(3)
	_check(FishNest.overlapping(actor).has(nest) and nest.fish(actor, rod, provider.rng), "begin four-second fishing through real contact and the persistent player stream")
	actor.status.tick(3.75)
	world = await _round_trip_work(world, "fishing_%s_%s_%s" % [spec[0], outcome, "service" if service_source else "inventory"])
	if world == null:
		return
	actor = world.player
	var action: Dictionary = world.to_dict().player.status.action
	nest = world.world_actions.target_for(action.target, world) as FishNest
	rod = actor.inventory.item_actions.resolve_item_source(action.sources.item) as DurabilityItem
	provider = actor.inventory.item_actions._find_provider(&"fishing") as FishingProvider
	_check(nest != null and rod != null and nest.in_use() and action.target.begins_with("coast/" if spec[1] else "pond/"),
		"saved fishing binds the actual restored rod and pond or coast reservation by stable identity")
	if nest == null or rod == null:
		_release_world(world)
		return
	independent.seed = provider.rng.seed
	independent.state = provider.rng.state
	var state_before := independent.state
	_check(_independent_catch(independent, spec[1]) == spec[4], "independent twenty-percent miss and four-to-one fish weights predict the named result")
	var expected_state := independent.state if outcome == "complete" else state_before
	var events: Array = []
	nest.fished.connect(func(_actor, id): events.append(id))
	actor.status.tick(0.249)
	_check(events.is_empty() and rod.durability == 71.25 and nest.present and provider.rng.state == state_before,
		"restored fishing spends no wear and makes no catch draw before its deadline")
	if outcome == "cancel":
		actor.status.cancel_action()
	actor.status.tick(0.0011)
	actor.status.tick(1.0)
	var completed := outcome == "complete"
	_check(events == ([spec[4]] if completed else []) and rod.durability == 71.25 - (spec[3] if completed else 0.0),
		"fishing completion makes one named catch and one exact rod wear cost; cancellation preserves wear")
	_check(nest.present == not completed and not nest.in_use() and provider.rng.state == expected_state,
		"only completion consumes the fish nest and continues the saved random stream once")
	for project_item_id in [ItemTestIds.PROJECT_RUFFE, ItemTestIds.PROJECT_PERCH, ItemTestIds.PROJECT_HERRING, ItemTestIds.PROJECT_SALMON]:
		_check(actor.inventory.count_item(project_item_id) == (1 if completed and project_item_id == spec[4] else 0) \
			and _player_ground(world, project_item_id).is_empty(), "exactly the independently predicted fish enters inventory")
	independent.state = expected_state
	_check(provider.rng.randi() == independent.randi(), "next fishing random draw matches after both complete-world file reconstructions")
	_check(not actor.status.action_runner.active and actor.locks.allows(ControlLocks.ALL), "restored fishing completion or cancellation releases controls")
	_check(not world.to_dict().dropped.has("action_items"), "finished or cancelled fishing excludes refreshed materials from the next save")
	_release_world(world)
	await _suite._frames(2)
