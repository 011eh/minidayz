extends Node

const SOURCES := {
	preload("res://item/res/craft/tomato_seeds_pack.tres"): ["res://environment/objects/crop_tomato.tscn", ItemTestIds.PROJECT_TOMATO],
	preload("res://item/res/craft/pepper_seeds_pack.tres"): ["res://environment/objects/crop_pepper.tscn", ItemTestIds.PROJECT_BELL_PEPPER],
	preload("res://item/res/craft/zucchini_seeds_pack.tres"): ["res://environment/objects/crop_squash.tscn", ItemTestIds.PROJECT_ZUCCHINI],
	preload("res://item/res/status_item/tomato.tres"): ["res://environment/objects/crop_tomato.tscn", ItemTestIds.PROJECT_TOMATO],
	preload("res://item/res/status_item/bell_pepper.tres"): ["res://environment/objects/crop_pepper.tscn", ItemTestIds.PROJECT_BELL_PEPPER],
	preload("res://item/res/status_item/zucchini.tres"): ["res://environment/objects/crop_squash.tscn", ItemTestIds.PROJECT_ZUCCHINI],
}
const SEED_PACKS := [preload("res://item/res/craft/tomato_seeds_pack.tres"),
	preload("res://item/res/craft/pepper_seeds_pack.tres"), preload("res://item/res/craft/zucchini_seeds_pack.tres")]

var _suite: Node
var _host: Node2D:
	get: return _suite._host

func register(suite: Node) -> void:
	_suite = suite
	for resource in SOURCES:
		var name := (resource as ItemResource).item_name.replace(" ", "_").to_lower()
		for outcome in ["complete", "cancel", "hit", "mature_harvest", "last_use"]:
			_add("planting_%s_%s" % [name, outcome], _planting.bind(resource, outcome))
		for tool in ["none", "hatchet", "shovel", "pickaxe", "pitchfork", "broken", "ranged"]:
			_add("planting_%s_tool_%s" % [name, tool], _plant_tool.bind(resource, tool))
		for invalidation in ["item_state", "item_resource", "inventory_generation", "tool_state", "tool_instance", "held_slot", "actor_parent", "entities", "soil_rebound", "late_soil", "late_vehicle", "late_restricted", "late_warm", "provider", "other_lock", "disabled", "queued_world"]:
			_add("planting_%s_source_%s" % [name, invalidation], _plant_source.bind(resource, invalidation))
		for surface in ["grass", "overlay", "path", "mixed_path", "sand", "water", "missing"]:
			_add("planting_%s_ground_%s" % [name, surface], _plant_ground.bind(surface, resource))
		for condition in ["warm_center", "warm_edge", "inactive_heat", "foreign_heat", "missing_query", "vehicle", "restricted", "heat_moved_away", "actor_moved_into_warm"]:
			_add("planting_%s_location_%s" % [name, condition], _plant_environment.bind(resource, condition))
	for resource in SEED_PACKS:
		_add("planting_seed_pack_five_uses_" + resource.item_name.replace(" ", "_"), _plant_seed_wear.bind(resource))
	_add("planting_menu_two_players_stale_binding", _plant_menu)
	_add("planting_inventory_close_and_rebinding", _plant_ui)
	_add("planting_world_publication_before_inventory_notifications", _plant_publication)
	_add("planting_agronomy_uses_planter_perks", _plant_agronomy)
	_add("planting_vehicle_tool_and_location_feedback", _plant_feedback)
	_add("planting_complete_source_catalog", _source_catalog)

func _source_catalog() -> void:
	_check(PlantController.CROPS.size() == 6, "six complete planting sources")
	for resource in SOURCES:
		_check(PlantController.CROPS.get(resource) == SOURCES[resource][0], "each named source maps to the independently expected crop")

func _add(name: String, callback: Callable) -> void:
	_suite._add(name, callback)

func _check(value: bool, message: String) -> void:
	_suite._check(value, message)

func _frames(count: int) -> void:
	await _suite._frames(count)

func _menu_choice(actor: Player, item: Item, title: StringName) -> ItemActions.ItemAction:
	return _suite._menu_choice(actor, item, title)

func _plant_player(tool_name := "shovel") -> Player:
	var actor := _suite._deployment_player() as Player
	var controller := actor.plant_controller as PlantController
	controller.entities_root = _host
	controller.soil_query = func(_position): return &""
	controller.effect_rng = _suite._seeded_rng()
	var bag := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_BAG)
	_check(actor.inventory.put_to_inventory(bag), "provide seed and fruit storage")
	if tool_name != "none":
		var tool := ItemCreator.create_from_resource(load("res://item/res/melee_weapon/%s.tres" % tool_name))
		_check(actor.inventory.put_to_inventory(tool), "equip the selected gardening tool")
		actor.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
	return actor

func _plant_item(actor: Player, resource: ItemResource) -> Item:
	var item := ItemCreator.create_from_resource(resource)
	if item is NumberItem:
		item.number = 2
	_check(actor.inventory.store_item(item), "store the exact seed pack or fruit instance")
	return item

func _planting(resource: ItemResource, outcome: String) -> void:
	var actor := _plant_player()
	var item := _plant_item(actor, resource)
	if outcome == "last_use":
		if item is DurabilityItem: item.durability = 10.0
		else: item.number = 1
	var controller := actor.plant_controller as PlantController
	var crops: Array[Crop] = []
	controller.planted.connect(func(crop): crops.append(crop); crop.set_physics_process(false))
	actor.progression.grant_perk(&"agronom")
	var choice := _menu_choice(actor, item, &"Plant")
	_check(choice != null, "all seed packs and fruit expose Plant")
	if choice != null:
		choice.action.call()
	_check(controller.active and actor.status.action_runner.active and not actor.locks.allows(ControlLocks.ALL), "five second planting owns shared action clock and controls")
	var saved: Dictionary = actor.status.to_dict().action
	_check(saved.get("kind") == "planting" and saved.get("duration") == 5.0 and saved.sources.has_all(["item", "tool"]), "pending planting records resolvable item and equipped tool descriptions")
	actor.status.tick(4.99)
	var original := 10.0 if outcome == "last_use" and item is DurabilityItem else (1.0 if outcome == "last_use" else (100.0 if item is DurabilityItem else 2.0))
	_check(crops.is_empty() and (item.durability == original if item is DurabilityItem else item.number == original), "no crop or cost before five seconds")
	if outcome == "cancel":
		_check(actor.cancel_current_action(), "cancel through the shared player action entry")
	elif outcome == "hit":
		actor.damage_receiver.take_damage(DamageInfo.new(1.0, DamageInfo.Source.MELEE))
		_check(controller.active and actor.status.action_runner.active, "being hit keeps planting active")
	actor.status.tick(0.02)
	_check(not controller.active and actor.locks.allows(ControlLocks.ALL), "planting ends and releases its own action lock")
	if outcome == "cancel":
		_check(crops.is_empty() and (item.durability == 100.0 if item is DurabilityItem else item.number == 2), "cancel leaves sources and world unchanged")
		return
	_check(crops.size() == 1, "one crop appears at completion")
	if crops.is_empty():
		return
	var crop := crops[0]
	_check(crop.scene_file_path == SOURCES[resource][0] and crop.global_position == actor.global_position + Vector2(0, 10), "matching crop is published under Entities at the player's feet")
	_check(crop.progress == 0.0 and crop.frame_index() == 0 and not crop.mature, "planted crop starts in its first growth stage")
	if outcome == "last_use":
		_check(not actor.inventory.contains_instance(item) and not controller.start(item), "depleted seeds and final fruit are removed and cannot be planted again")
	else:
		_check(item.durability == 80.0 if item is DurabilityItem else item.number == 1, "seed costs twenty wear and fruit costs one unit")
	if outcome == "mature_harvest":
		crop.tick(1440.0)
		_check(crop.mature and not crop.withered, "the planter's agronomy prevents withering and allows maturity")
		await _frames(4)
		var harvested: Array[Array] = []
		var fruit_id: int = SOURCES[resource][1]
		var before := actor.inventory.count_item(fruit_id)
		crop.harvested.connect(func(_actor, id, quantity): harvested.append([id, quantity]))
		_check(crop.harvest(actor), "the grown crop can be harvested through its interaction")
		actor.status.tick(3.01)
		_check(harvested == [[fruit_id, 3]] and crop.withered, "harvest produces three of the independently named fruit and consumes the mature crop")
		_check(actor.inventory.count_item(fruit_id) == before + 3, "correct mature fruit reaches inventory")

func _plant_tool(resource: ItemResource, tool_name: String) -> void:
	var actor := _plant_player("none" if tool_name == "none" else ("shovel" if tool_name in ["broken", "ranged"] else tool_name))
	var item := _plant_item(actor, resource)
	if tool_name == "broken":
		(actor.weapon_hands.held_item() as DurabilityItem).durability = 0.0
	elif tool_name == "ranged":
		var rifle := ItemCreator.create_from_resource(load("res://item/res/ranged_weapon/akm.tres"))
		actor.inventory.put_to_inventory(rifle)
		actor.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
	var valid := tool_name in ["shovel", "pickaxe", "pitchfork"]
	_check((actor.plant_controller as PlantController).start(item) == valid, "only a currently held usable shovel, pickaxe or pitchfork permits planting")
	actor.cancel_current_action()
	_check(item.durability == 100.0 if item is DurabilityItem else item.number == 2, "tool rejection or cancellation spends nothing")

func _plant_source(resource: ItemResource, invalidation: String) -> void:
	var actor := _plant_player()
	var item := _plant_item(actor, resource)
	var controller := actor.plant_controller as PlantController
	if invalidation == "held_slot":
		actor.inventory.put_to_inventory(ItemCreator.create_from_resource(load("res://item/res/ranged_weapon/akm.tres")))
	var crops: Array[Crop] = []
	var flags := {"soil": &"", "vehicle": false, "restricted": false}
	controller.soil_query = func(_position): return flags.soil
	controller.vehicle_query = func(_actor): return flags.vehicle
	controller.restricted_query = func(_actor, _position): return flags.restricted
	controller.planted.connect(func(crop): crops.append(crop))
	_check(controller.start(item), "start with retained source and valid location")
	match invalidation:
		"item_state":
			if item is DurabilityItem: item.durability = 60.0
			else: item.number = 3
		"item_resource": item.resource = load("res://item/res/number_item/wood_sticks.tres")
		"inventory_generation": actor.inventory.replace_data(InventoryData.from_dict(actor.inventory.data.to_dict()))
		"tool_state": (actor.weapon_hands.held_item() as DurabilityItem).durability = 50.0
		"tool_instance": actor.inventory.equipment_slots[PlayerInventory.EquipmentType.MELEE_WEAPON] = ItemCreator.create_from_resource(PlantController.TOOLS[0])
		"held_slot": actor.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
		"actor_parent":
			var parent := Node2D.new()
			_host.add_child(parent)
			actor.reparent(parent)
		"entities":
			var parent := Node2D.new()
			_host.add_child(parent)
			controller.entities_root = parent
		"soil_rebound": controller.soil_query = func(_position): return &""
		"late_soil": flags.soil = &"not_soil"
		"late_vehicle": flags.vehicle = true
		"late_restricted": flags.restricted = true
		"late_warm":
			var heat := HeatSource.new()
			heat.is_warm_zone = true
			var shape := CollisionShape2D.new()
			var circle := CircleShape2D.new()
			circle.radius = 20.0
			shape.shape = circle
			heat.add_child(shape)
			_host.add_child(heat)
			await _frames(4)
		"provider":
			actor.inventory.item_actions.unregister_provider(&"planting")
			actor.inventory.item_actions.register_provider(PlantProvider.new())
		"other_lock": actor.locks.set_locked(self, ControlLocks.ITEMS, true)
		"disabled": actor.set_input_enabled(false)
		"queued_world": _host.queue_free()
	actor.status.tick(5.01)
	_check(crops.is_empty() and not controller.active, "stale sources, tool, world, provider or completion location reject publication")
	var expected := 60.0 if invalidation == "item_state" and item is DurabilityItem else 100.0
	_check(item.durability == expected if item is DurabilityItem else item.number == (3 if invalidation == "item_state" else 2), "failed completion keeps the material cost intact")
	if invalidation == "other_lock":
		_check(not actor.locks.allows(ControlLocks.ITEMS), "completion does not release independent locks")
		actor.locks.remove_lock(self)

func _plant_ground(surface: String, resource: ItemResource) -> void:
	var ground := Ground.new()
	var layer := TileMapLayer.new()
	var water := TileMapLayer.new()
	layer.tile_set = load("res://environment/ground_terrain.tres")
	water.tile_set = layer.tile_set
	layer.position = Vector2(250, 50)
	layer.scale = Vector2(2, 2)
	water.position = layer.position
	water.scale = layer.scale
	_host.add_child(layer)
	_host.add_child(water)
	ground.ground_layer = layer
	ground.water_layer = water
	var tiles := {"grass": Vector2i(1, 1), "overlay": Vector2i(1, 4), "path": Vector2i(0, 3), "mixed_path": Vector2i(0, 0), "sand": Vector2i(11, 6)}
	if surface != "missing":
		layer.set_cell(Vector2i.ZERO, Ground.GROUND_SOURCE_ID, tiles.get(surface, Vector2i(1, 1)))
	if surface == "water":
		water.set_cell(Vector2i.ZERO, Ground.GROUND_SOURCE_ID, Vector2i(11, 1))
	var expected: StringName = &"" if surface in ["grass", "overlay"] else (&"water" if surface == "water" else (&"map_edge" if surface in ["sand", "missing"] else &"not_soil"))
	_check(ground.planting_surface_reason(layer.to_global(Vector2(30, 30))) == expected, "tile custom data and transformed water layers determine natural soil")
	_check(ground.planting_surface_reason(Vector2(INF, 0)) == &"invalid_context", "nonfinite positions cannot identify soil")
	var actor := _plant_player()
	actor.global_position = layer.to_global(Vector2(30, 30))
	var item := _plant_item(actor, resource)
	var controller := actor.plant_controller as PlantController
	controller.soil_query = ground.planting_surface_reason
	var crops: Array[Crop] = []
	controller.planted.connect(func(crop): crops.append(crop))
	_check(controller.start(item) == (expected == &""), "actual transformed soil query governs the complete planting entry")
	actor.status.tick(5.01)
	_check(crops.size() == int(expected == &""), "only natural ground allows world publication")
	ground.free()

func _plant_environment(resource: ItemResource, condition: String) -> void:
	var actor := _plant_player()
	var item := _plant_item(actor, resource)
	var controller := actor.plant_controller as PlantController
	var heat := HeatSource.new()
	heat.is_warm_zone = true
	heat.position = Vector2(100, 0) if condition == "actor_moved_into_warm" else Vector2.ZERO
	heat.active = condition != "inactive_heat"
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0
	shape.shape = circle
	heat.add_child(shape)
	if condition == "foreign_heat":
		add_child(heat)
	else:
		_host.add_child(heat)
	if condition == "warm_edge": heat.position = Vector2(-10.5, -1)
	elif condition == "heat_moved_away":
		await _frames(4)
		heat.position = Vector2(100, 0)
	elif condition in ["missing_query", "vehicle", "restricted"]:
		heat.position = Vector2(100, 0)
		if condition == "missing_query": controller.soil_query = Callable()
		elif condition == "vehicle": controller.vehicle_query = func(_actor): return true
		else: controller.restricted_query = func(_actor, _position): return true
	var valid := condition in ["inactive_heat", "foreign_heat", "heat_moved_away", "actor_moved_into_warm"]
	var crops: Array[Crop] = []
	controller.planted.connect(func(crop): crops.append(crop))
	_check(controller.start(item) == valid, "current warm shapes, world scope and location queries govern planting")
	if condition == "actor_moved_into_warm": actor.position = Vector2(100, 0)
	actor.status.tick(5.01)
	var completes := valid and condition != "actor_moved_into_warm"
	_check(crops.size() == int(completes), "completion rechecks current warm shapes after movement")
	if not completes:
		_check(item.durability == 100.0 if item is DurabilityItem else item.number == 2, "location refusal has no material cost")
	if condition == "foreign_heat": heat.queue_free()

func _plant_seed_wear(resource: ItemResource) -> void:
	var actor := _plant_player()
	var item := _plant_item(actor, resource) as DurabilityItem
	var controller := actor.plant_controller as PlantController
	var crops: Array[Crop] = []
	controller.planted.connect(func(crop): crops.append(crop); crop.set_physics_process(false))
	for index in range(5):
		_check(controller.start(item), "seed pack can be planted five times")
		actor.status.tick(5.01)
		_check(item.durability == 100.0 - 20.0 * (index + 1) and crops.size() == index + 1, "each completed planting spends exactly twenty durability")
	_check(not actor.inventory.contains_instance(item) and not controller.start(item), "zero durability pack is removed and cannot be reused")

func _plant_menu() -> void:
	var first := _plant_player()
	var second := _plant_player()
	var item := _plant_item(first, PlantController.SEED_PACKS[0])
	var foreign := _plant_item(second, PlantController.SEED_PACKS[0])
	_check(_menu_choice(first, foreign, &"Plant") == null, "another player's equal seed id cannot authorize planting")
	var context := first.inventory.item_actions.create_context(_host)
	var saved: ItemActions.ItemAction
	for choice in context.create_options(item):
		if choice.name == &"Plant": saved = choice
	context.release()
	if saved != null: saved.action.call()
	_check(not first.plant_controller.active, "released UI binding rejects its saved menu action")
	var stale := _menu_choice(first, item, &"Plant")
	first.inventory.replace_data(InventoryData.from_dict(first.inventory.data.to_dict()))
	if stale != null: stale.action.call()
	_check(not first.plant_controller.active, "inventory replacement invalidates saved planting actions")

func _plant_ui() -> void:
	var first := _plant_player()
	var second := _plant_player()
	var item := _plant_item(first, PlantController.SEED_PACKS[0])
	var foreign := _plant_item(second, PlantController.SEED_PACKS[0])
	var ui := load("res://gui/inventory_ui.tscn").instantiate() as InventoryUI
	_host.add_child(ui)
	ui.setup(first)
	ui.open_inventory()
	_check(first.plant_controller.start(item) and not ui.is_open, "planting closes the current player's inventory")
	first.cancel_current_action()
	ui.setup(second)
	ui.open_inventory()
	_check(first.plant_controller.start(item) and ui.is_open, "former player cannot close a rebound inventory")
	first.cancel_current_action()
	_check(second.plant_controller.start(foreign) and not ui.is_open, "current player closes rebound inventory when planting")
	second.cancel_current_action()

func _plant_publication() -> void:
	var actor := _plant_player()
	var item := _plant_item(actor, PlantController.SEED_PACKS[0])
	var controller := actor.plant_controller as PlantController
	var observed: Array[bool] = []
	item.changed.connect(func():
		var crops := _host.get_children().filter(func(node): return node is Crop)
		observed.append(crops.size() == 1 and item.durability == 80.0)
		_check(not controller.start(item) and actor.inventory.commit_action([]).is_empty(), "inventory notifications reject reentrant planting and commands"))
	_check(controller.start(item), "begin planting before observing the commit")
	actor.status.tick(5.01)
	_check(not observed.is_empty() and observed.all(func(value): return value), "listeners see the complete crop and cost together")

func _plant_agronomy() -> void:
	var first := _plant_player()
	var second := _plant_player()
	second.progression.grant_perk(&"agronom")
	var crops: Array[Crop] = []
	for actor in [first, second]:
		actor.plant_controller.planted.connect(func(crop): crops.append(crop); crop.set_physics_process(false))
		actor.plant_controller.start(_plant_item(actor, PlantController.SEED_PACKS[0]))
		actor.status.tick(5.01)
	_check(crops.size() == 2, "two players can independently complete planting")
	if crops.size() != 2: return
	var seed_value := 0
	var probe := RandomNumberGenerator.new()
	for candidate in range(100):
		probe.seed = candidate
		if probe.randi_range(1, 4) == 1:
			seed_value = candidate
			break
	for crop in crops:
		crop.rng.seed = seed_value
		crop.tick(540.0)
	_check(crops[0].withered and not crops[1].withered, "agronomy belongs to the planter and blocks the same withering draw")

func _plant_feedback() -> void:
	var actor := _plant_player("none")
	var item := _plant_item(actor, PlantController.SEED_PACKS[0])
	var controller := actor.plant_controller as PlantController
	var messages: Array[String] = []
	actor.message_requested.connect(func(message, _tone): messages.append(message))
	controller.vehicle_query = func(_actor): return true
	_check(not controller.start(item) and controller.placement_reason() == &"in_vehicle", "vehicle refusal precedes tool refusal")
	controller.vehicle_query = Callable()
	_check(not controller.start(item) and controller.placement_reason() == &"requires_gardening_tool", "missing held tool is reported")
	_check(messages.size() == 2 and messages[0] != messages[1], "each refusal reports its specific reason")
