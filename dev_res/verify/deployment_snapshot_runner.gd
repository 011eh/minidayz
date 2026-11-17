extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT := "res://dev_res/verify/out/deployment"
const DAY_MINUTE := 720
const NIGHT_MINUTE := 120
const BEAR_TRAP_NORMAL_ZOMBIE_DAMAGE := 200.0

var _world: GameWorld
var _camera: Camera2D
var _errors := 0
var _captures := 0
var _log := Support.EngineLog.new()
var _built: Array[Node2D] = []

func _ready() -> void:
	OS.add_logger(_log)
	_run.call_deferred()

func _run() -> void:
	var window := get_tree().root
	window.size = Vector2i(1280, 720)
	_check(DirAccess.make_dir_recursive_absolute(OUTPUT) == OK, "create deployment screenshot directory")
	GameConfig.map_seed = 1
	GameConfig.level = 0
	TimeSystem.set_physics_process(false)
	_world = load("res://world.tscn").instantiate() as GameWorld
	window.add_child(_world)
	for frame in range(90):
		if _world.is_world_ready: break
		await _frames(1)
	_check(_world.is_world_ready, "main world becomes ready")
	if not _world.is_world_ready:
		await _finish()
		return
	var actor := _world.player
	actor.set_physics_process(false)
	actor.status.set_physics_process(false)
	_world.creature_spawner.process_mode = Node.PROCESS_MODE_DISABLED
	for creature in _world.creature_spawner.creatures():
		creature.process_mode = Node.PROCESS_MODE_DISABLED
	_camera = actor.get_node(^"Camera2D") as Camera2D
	_camera.zoom = Vector2(5, 5)
	TimeSystem.reset_run(DAY_MINUTE)
	WeatherSystem.set_weather(false, GameWeather.Precipitation.RAIN)
	_world.atmosphere.advance(10.0)
	var controller := actor.deploy_controller as DeployController
	controller.follow_mouse = false
	controller.deployed.connect(func(node): _built.append(node))
	var bag := ItemCreator.create_from_resource(load("res://item/res/gear/bag.tres")) as Gear
	_check(actor.inventory.put_to_inventory(bag), "equip a sample inventory container")
	var sticks := _store("res://item/res/number_item/wood_sticks.tres", 5)
	var piles := _store("res://item/res/number_item/wood_piles.tres")
	var fence_choice: ItemActions.ItemAction
	for choice in _world.inventory_ui.item_actions.create_crafting_options(sticks, piles):
		if choice.name == &"Build fence": fence_choice = choice
	_check(fence_choice != null, "main inventory exposes paired fence building")
	if fence_choice != null:
		fence_choice.action.call()
		var target := _legal_position(&"fence")
		controller.set_preview_position(target)
		_check(controller.refresh() == &"", "main world fence preview is legal")
		await _capture("fence_preview_valid")
		controller.set_preview_position(actor.global_position)
		_check(controller.refresh() != &"", "main world fence preview rejects player overlap")
		await _capture("fence_preview_invalid")
		controller.set_preview_position(target)
		_check(controller.confirm(), "confirm main world fence construction")
		actor.status.tick(controller.catalog.for_key(&"fence").build_seconds + 0.01)
		_check(not _built.is_empty() and _built.back() is DestructibleStructure, "fence is published after completion")
		await _capture("fence_deployed")
		if not _built.is_empty(): _built.back().queue_free()
		await _frames(4)
	var fire_item := _store("res://item/res/number_item/campfire_kit.tres")
	var fire := await _deploy(fire_item, &"campfire") as Campfire
	var matches := _store("res://item/res/number_item/matches.tres")
	var light := _choice(matches, &"Light")
	_check(light != null, "main inventory offers lighting near the deployed fire")
	if light != null:
		light.action.call()
		actor.status.tick(CampfireProvider.LIGHT_SECONDS + 0.01)
	TimeSystem.reset_run(NIGHT_MINUTE)
	_world.atmosphere.advance(10.0)
	_check(TimeSystem.is_night() and _world.atmosphere.tint.color != Color.WHITE, "main world uses its actual night clock and tint")
	_check(fire != null and fire.is_available(true), "campfire burns at night after actual Light action")
	await _capture("campfire_night")
	if fire != null: fire.queue_free()
	await _frames(4)
	TimeSystem.reset_run(DAY_MINUTE)
	_world.atmosphere.advance(10.0)
	var tool := ItemCreator.create_from_resource(PlantController.TOOLS[0])
	_check(actor.inventory.put_to_inventory(tool), "equip the gardening shovel")
	actor.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
	var seeds := _store("res://item/res/craft/tomato_seeds_pack.tres")
	actor.progression.grant_perk(&"agronom")
	var crops: Array[Crop] = []
	actor.plant_controller.planted.connect(func(crop): crops.append(crop); crop.set_physics_process(false))
	var plant := _choice(seeds, &"Plant")
	_check(plant != null, "main inventory exposes planting")
	if plant != null:
		plant.action.call()
		actor.status.tick(PlantController.PLANT_SECONDS + 0.01)
	_check(crops.size() == 1, "main world planting publishes a stage zero crop on natural soil")
	await _capture("crop_planted")
	if not crops.is_empty():
		crops[0].tick(Crop.MATURE_SECONDS)
		_check(crops[0].mature, "the planted crop grows to maturity")
		await _capture("crop_mature")
		crops[0].queue_free()
	await _frames(4)
	_check(actor.inventory.drop(ItemSlotRef.equipment(actor.inventory, PlayerInventory.EquipmentType.BACKPACK), bag), "temporarily drop equipped bag with its contents")
	var tent_item := ItemCreator.create_from_resource(load("res://item/res/gear/civilian_tent.tres"))
	_check(actor.inventory.put_to_inventory(tent_item), "equip civilian tent for deployment")
	var tent := await _deploy(tent_item, &"tent") as Tent
	_check(tent != null and tent.heat_source.is_warm_zone and tent.shelter.is_in_group(&"loot_cull_shelter"), "real tent has its heat and ground-item protection")
	await _capture("tent_deployed")
	if tent != null: tent.queue_free()
	await _frames(4)
	_check(actor.inventory.put_to_inventory(bag), "pick up the original bag after tent deployment")
	var trap_item := _store("res://item/res/number_item/bear_trap.tres")
	var trap := await _deploy(trap_item, &"bear_trap") as Trap
	if trap != null:
		trap.advance(3.0)
		var data := load("res://creature/resources/zed_normal.tres") as CreatureResource
		var creature := data.scene.instantiate() as CreatureBody
		creature.setup(data, controller.effect_rng)
		_world.entities.add_child(creature)
		creature.set_physics_process(false)
		creature.global_position = trap.global_position + Vector2(20, 0)
		await _capture("bear_trap_before_contact")
		var creature_id := creature.get_instance_id()
		var observed := {"target_id": 0, "source": -1, "amount": 0.0, "health_lost": 0.0, "dead": false}
		trap.triggered.connect(func(target): observed.target_id = target.get_instance_id())
		creature.damaged.connect(func(info, lost):
			observed.source = info.source
			observed.amount = info.amount
			observed.health_lost = lost)
		creature.died.connect(func(_target, _killer): observed.dead = true)
		creature.global_position = trap.global_position
		await _frames(4)
		_check(observed.target_id == creature_id and observed.source == DamageInfo.Source.TRAP \
				and observed.amount == BEAR_TRAP_NORMAL_ZOMBIE_DAMAGE and observed.health_lost > 0.0 \
				and observed.dead and not is_instance_valid(creature) and not is_instance_valid(trap),
				"real zombie contact triggers the bear trap, settles lethal damage and consumes the trap")
		print("BEAR_TRAP_CONTACT amount=%.1f health_lost=%.1f dead=%s" % [observed.amount, observed.health_lost, observed.dead])
		await _capture("bear_trap_after_contact")
	await _finish()

func _store(path: String, quantity := 1) -> Item:
	var item := ItemCreator.create_from_resource(load(path))
	if item is NumberItem: item.number = quantity
	_check(_world.player.inventory.store_item(item), "store " + String(item.resource.item_name))
	return item

func _choice(item: Item, title: StringName) -> ItemActions.ItemAction:
	for choice in _world.inventory_ui.item_actions.create_options(item):
		if choice.name == title: return choice
	return null

func _legal_position(key: StringName) -> Vector2:
	var actor := _world.player
	var controller := actor.deploy_controller as DeployController
	for distance in [50.0, 70.0, 90.0]:
		for direction in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
			var target: Vector2 = actor.global_position + direction * distance
			if PlacementRules.check(actor, controller.catalog.for_key(key), 0, target, 0.0, controller.surface_query, controller.restricted_query) == &"":
				return target
	_check(false, "find a legal main world placement for " + String(key))
	return actor.global_position + Vector2(50, 0)

func _deploy(item: Item, key: StringName) -> Node2D:
	var controller := _world.player.deploy_controller as DeployController
	var count := _built.size()
	var choice := _choice(item, &"Deploy")
	_check(choice != null, "main inventory exposes " + String(key) + " deployment")
	if choice == null: return null
	choice.action.call()
	var entry := controller.catalog.for_key(key)
	if entry.placement == DeployableResource.Placement.PREVIEW:
		controller.set_preview_position(_legal_position(key))
		_check(controller.confirm(), "confirm main world " + String(key))
	_world.player.status.tick(entry.build_seconds + 0.01)
	await _frames(4)
	_check(_built.size() == count + 1, "complete main world " + String(key))
	return _built.back() if _built.size() == count + 1 else null

func _capture(name: String) -> void:
	_camera.reset_smoothing()
	_camera.force_update_scroll()
	await _frames(4)
	await RenderingServer.frame_post_draw
	var picture := get_tree().root.get_texture().get_image()
	if name in ["fence_preview_valid", "fence_preview_invalid"]:
		var controller := _world.player.deploy_controller as DeployController
		var pixel_position := controller.ghost.get_global_transform_with_canvas() * Vector2(0, 6)
		var pixel := picture.get_pixelv(Vector2i(pixel_position))
		_check(pixel.g > 0.95 and pixel.r < 0.05 if name == "fence_preview_valid" else pixel.r > pixel.g * 1.2,
			"rendered preview is opaque green or visibly red over the ground")
		print("DEPLOYMENT_PREVIEW_PIXEL name=%s color=%s" % [name, pixel])
	var path := OUTPUT.path_join(name + ".png")
	_check(not picture.is_empty() and picture.save_png(path) == OK, "save " + name)
	_captures += 1
	print("DEPLOYMENT_SCREENSHOT name=%s path=%s" % [name, path])

func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _check(value: bool, message: String) -> void:
	if not value:
		_errors += 1
		print("FAIL " + message)

func _finish() -> void:
	_world.queue_free()
	await _frames(4)
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING: _check(false, event.message)
	OS.remove_logger(_log)
	print("DEPLOYMENT_SCREENSHOTS=%d ERRORS=%d" % [_captures, _errors])
	get_tree().quit(int(_errors > 0))
