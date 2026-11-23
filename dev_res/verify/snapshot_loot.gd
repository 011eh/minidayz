extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const SlotGuard = preload("res://dev_res/verify/snapshot_slot_guard.gd")
const OUTPUT_PATH := "res://dev_res/verify/out/loot/open_vehicle.png"

var _log := Support.EngineLog.new()
var _errors := 0
var _slots := SlotGuard.new()

func _finalize() -> void:
	_slots.finish()

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	if not _slots.begin(self):
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(OUTPUT_PATH.get_base_dir())
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1080, 720)
	var config := root.get_node("GameConfig")
	config.map_seed = 1
	config.level = 0
	var world: Node2D = load("res://world.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	for frame in range(60):
		if world.is_world_ready:
			break
		await _frames(1)
	_check(world.is_world_ready, "主场景就绪")
	if not world.is_world_ready:
		_finish(world)
		return
	world.player.status.process_mode = Node.PROCESS_MODE_DISABLED
	world.player.set_physics_process(false)
	await _frames(4)
	var vehicle: Vehicle
	for node in world.ground.locations_root.find_children("*", "", true, false):
		if node is Vehicle and node.scene_file_path.ends_with("car_regular.tscn"):
			vehicle = node
			break
	_check(vehicle != null, "主场景有可搜索车辆")
	if vehicle == null:
		_finish(world)
		return
	var search := vehicle.get_node("InteractionArea") as SearchableInteraction
	var point := vehicle.get_node("LootAnchors/LootPoint") as LootPoint
	# 截图需要车旁有物品；临时去掉车辆搜索的 50% 空搜索门。
	var service: Node = point.get_service()
	_check(service != null, "车辆锚点绑定战利品调度器")
	if service == null:
		_finish(world)
		return
	var table := (service.get("table") as LootTable).duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as LootTable
	table.pools[point.pool.key].spawn_chance = 1.0
	service.set("table", table)
	world.player.global_position = search.global_position + Vector2(0, 42)
	world.player.set_physics_process(true)
	Input.action_press(&"move_up")
	await _frames(24)
	Input.action_release(&"move_up")
	world.player.set_physics_process(false)
	world.player.velocity = Vector2.ZERO
	await _frames(3)
	_check(world.player.detection_area.get_interactable_list().has(search), "实际行走可触发车辆搜索")
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	world.player.detection_area._unhandled_input(event)
	await _frames(3)
	var item := WorldItem.data_of(point.get_spawned_item())
	_check(vehicle.is_opened() and item != null and ItemTestWorld.parent(item) == world.entities, "打开车辆旁有真实落地战利品")
	if item != null:
		world.player.global_position = ItemTestWorld.position(item, true) + Vector2(-35, 25)
		var camera := world.player.get_node("Camera2D") as Camera2D
		camera.reset_smoothing()
		camera.force_update_scroll()
		await _frames(5)
		await RenderingServer.frame_post_draw
		var picture := root.get_texture().get_image()
		var saved := picture.save_png(OUTPUT_PATH)
		_check(saved == OK and picture.get_size() == Vector2i(1080, 720), "截图尺寸与保存成功")
		var metrics: Dictionary = world.loot_service.metrics(world)
		print("LOOT_SNAPSHOT path=%s vehicle_open=%s item=本项目物品id:%d(%s) points_registered=%d ground_items=%d peak_ground_items=%d" % [
			OUTPUT_PATH, vehicle.is_opened(), item.get_item_id(), item.get_item_name(),
			metrics.points, metrics.ground_items, metrics.peak_ground_items])
		var file := FileAccess.open("res://dev_res/verify/out/loot/snapshot_metrics.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(metrics, "\t"))
		await _finish(world)

func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame
		await create_timer(0.0, true, true, true).timeout

func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		print("FAIL " + message)

func _finish(world: Node) -> void:
	Input.action_release(&"move_up")
	world.queue_free()
	await _frames(2)
	_check(_slots.finish() == OK, "Temporary snapshot slot is removed before restoring the active slot")
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_errors += 1
			print("FAIL ENGINE " + event.message)
	print("LOOT_SNAPSHOTS=1 ERRORS=%d" % _errors)
	OS.remove_logger(_log)
	quit(1 if _errors > 0 else 0)
