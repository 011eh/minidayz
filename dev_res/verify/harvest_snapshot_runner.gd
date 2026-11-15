extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT := "res://dev_res/verify/out/harvest"
const BERRY_COLORS := ["red", "blue", "yellow"]
const CROP_KINDS := ["pepper", "squash", "tomato"]

var _log := Support.EngineLog.new()
var _errors := 0
var _captures := 0
var _world: GameWorld
var _camera: Camera2D

func _ready() -> void:
	OS.add_logger(_log)
	_run.call_deferred()

func _run() -> void:
	var window := get_tree().root
	window.mode = Window.MODE_WINDOWED
	window.size = Vector2i(1280, 672)
	_check(DirAccess.make_dir_recursive_absolute(OUTPUT) == OK, "screenshot directory created")
	GameConfig.map_seed = 1
	GameConfig.level = 0
	TimeSystem.set_physics_process(false)
	_world = load("res://world.tscn").instantiate() as GameWorld
	window.add_child(_world)
	for frame in range(90):
		if _world.is_world_ready:
			break
		await _frames(1)
	_check(_world.is_world_ready, "world ready")
	if not _world.is_world_ready:
		await _finish()
		return
	_world.player.set_physics_process(false)
	_world.player.status.set_physics_process(false)
	_world.creature_spawner.process_mode = Node.PROCESS_MODE_DISABLED
	for creature in _world.creature_spawner.creatures():
		creature.process_mode = Node.PROCESS_MODE_DISABLED
	TimeSystem.reset_run(720)
	WeatherSystem.set_weather(false, GameWeather.Precipitation.RAIN)
	_world.atmosphere.advance(10.0)
	_camera = _world.player.get_node("Camera2D") as Camera2D
	_camera.zoom = Vector2(6, 6)
	var backpack := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_MOUNTAIN_BACKPACK)
	_check(_world.player.inventory.put_to_inventory(backpack), "mountain backpack provides sample inventory capacity")
	var clearing := _world.player.global_position
	for color in BERRY_COLORS:
		var bush := load("res://environment/objects/berry_bush_%s.tscn" % color).instantiate() as BerryBush
		_world.entities.add_child(bush)
		bush.global_position = clearing
		await _move_player(clearing + Vector2(-12, 6))
		_check(bush.has_berries, "berry scene starts with fruit " + color)
		await _capture("berry_%s_before" % color)
		await _interact()
		_check(_world.player.status.action_runner.active, "interaction starts berry harvest " + color)
		_check(NodePath(str(_world.player.status.to_dict().action.get("target", ""))) == bush.get_path(), "interaction selects sample berry " + color)
		_world.player.status.tick(1.5)
		await _capture("berry_%s_progress" % color)
		_world.player.status.tick(_world.player.status.item_use_remaining + 0.001)
		_check(not bush.has_berries, "completed harvest empties berry scene " + color)
		await _capture("berry_%s_after" % color)
		_world.player.floating_log.clear()
		bush.queue_free()
		await _frames(3)
	_world.player.progression.grant_perk(&"agronom")
	var crops: Array[Crop] = []
	for index in range(CROP_KINDS.size()):
		var crop := load("res://environment/objects/crop_%s.tscn" % CROP_KINDS[index]).instantiate() as Crop
		crop.perk_query = _world.player.progression.has_perk
		crop.rng.seed = 73
		_world.entities.add_child(crop)
		crop.global_position = clearing + Vector2((index - 1) * 40, 0)
		crop.set_physics_process(false)
		crop.tick(Crop.MATURE_SECONDS)
		_check(crop.mature and crop.frame_index() == Crop.MATURE_FRAME, "mature crop " + CROP_KINDS[index])
		crops.append(crop)
	_camera.zoom = Vector2(4, 4)
	await _move_player(clearing + Vector2(0, 44))
	await _capture("crops_mature")
	_camera.zoom = Vector2(6, 6)
	for crop in crops:
		crop.queue_free()
	await _frames(3)
	var nest: FishNest
	for candidate in get_tree().get_nodes_in_group(FishNest.GROUP):
		if candidate is FishNest and candidate.kind == FishNest.Kind.POND and _world.ground.is_ancestor_of(candidate):
			nest = candidate
			break
	_check(nest != null, "generated pond has a fish nest")
	if nest != null:
		var slot := nest.get_parent() as FishNestSlot
		var outward := (nest.global_position - slot.to_global(slot.pond_center)).normalized()
		await _move_player(nest.global_position + outward * 40.0)
		nest.set_physics_process(false)
		nest.tick(FishNest.RIPPLE_INTERVAL)
		_check(FishNest.overlapping(_world.player).has(nest), "player sensor overlaps generated shore nest")
		await _capture("pond_fish_spot")
		var rod := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_BASIC_FISHING_ROD) as DurabilityItem
		_check(_world.player.inventory.store_item(rod), "basic fishing rod stored")
		var provider: FishingProvider
		for registered in _world.player.inventory.item_actions.providers:
			if registered is FishingProvider:
				provider = registered
				break
		_check(provider != null, "player has a registered fishing provider")
		provider.rng = RandomNumberGenerator.new()
		provider.rng.seed = 379137
		var caught := [FishCatchTable.NO_CATCH]
		nest.fished.connect(func(_actor: Node, project_item_id: int) -> void: caught[0] = project_item_id)
		var options := _world.inventory_ui.item_actions.create_options(rod)
		var fishing_action: ItemActions.ItemAction
		for option in options:
			if option.name == &"Fish":
				fishing_action = option
		_check(fishing_action != null, "rod menu offers fishing")
		if fishing_action != null:
			fishing_action.action.call()
			_check(_world.player.status.action_runner.active, "rod menu starts shared action")
			_world.player.status.tick(2.0)
			_check(is_equal_approx(rod.durability, 100.0) and nest.present, "waiting preserves fishing costs")
			await _capture("pond_fishing_progress")
			_world.player.status.tick(_world.player.status.item_use_remaining + 0.001)
			_check(not nest.present and is_equal_approx(rod.durability, 75.0), "fishing completion consumes nest and rod durability")
			_check(caught[0] in [ItemTestIds.PROJECT_RUFFE, ItemTestIds.PROJECT_PERCH], "fixed stream catches a pond fish")
			await _capture("pond_fishing_result")
			print("HARVEST_FISH_RESULT project_item_id=%d name=%s" % [caught[0], ItemCreator.get_resource(caught[0]).item_name if caught[0] != FishCatchTable.NO_CATCH else "no catch"])
	await _finish()

func _move_player(position: Vector2) -> void:
	_world.player.halt()
	_world.player.global_position = position
	_camera.reset_smoothing()
	_camera.force_update_scroll()
	await _frames(5)

func _interact() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(1)
	event = InputEventAction.new()
	event.action = &"interact"
	event.pressed = false
	Input.parse_input_event(event)
	await _frames(1)

func _capture(name: String) -> void:
	await _frames(36 if name.ends_with("_after") or name.ends_with("_result") else 3)
	await RenderingServer.frame_post_draw
	var picture := get_tree().root.get_texture().get_image()
	var path := OUTPUT.path_join(name + ".png")
	_check(not picture.is_empty() and picture.save_png(path) == OK, "screenshot saved " + name)
	_captures += 1
	print("HARVEST_SCREENSHOT name=%s path=%s" % [name, path])

func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		print("FAIL " + message)

func _finish() -> void:
	if is_instance_valid(_world):
		_world.queue_free()
		await _frames(4)
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_check(false, event.message)
	OS.remove_logger(_log)
	print("HARVEST_SCREENSHOTS=%d ERRORS=%d" % [_captures, _errors])
	get_tree().quit(int(_errors > 0))
