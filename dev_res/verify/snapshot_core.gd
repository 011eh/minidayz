extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const SlotGuard = preload("res://dev_res/verify/snapshot_slot_guard.gd")
const OUTPUT_DIR := "res://dev_res/verify/out/core"
const SAMPLE_FRAMES := 240
const MAX_INDOOR_WALK_FRAMES := 60
const PROJECT_ROPE := ItemTestIds.PROJECT_ROPE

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
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)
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
	_check(world.is_world_ready, "主场景在限定帧内可操作")
	if not world.is_world_ready:
		_finish()
		return
	await _frames(120)
	await _sample_performance(world)
	world.player.set_physics_process(false)
	world.player.status.process_mode = Node.PROCESS_MODE_DISABLED
	var examples := {"building": null, "tree": null, "vehicle": null}
	var house: Building
	for node in world.ground.locations_root.find_children("*", "", true, false):
		if node is Building:
			if examples.building == null: examples.building = node
			if node.scene_file_path.ends_with("village_yellow.tscn"): house = node
		elif node is ChoppableTree and examples.tree == null:
			examples.tree = node
		elif node is Vehicle and examples.vehicle == null:
			examples.vehicle = node
	for kind in examples:
		_check(examples[kind] != null, "世界中存在 y-sort 校验对象：" + kind)
		if examples[kind] != null:
			await _check_y_sort(world.player, examples[kind], kind)
	_check(house != null, "固定种子中存在黄色村屋")
	if house != null:
		world.player.global_position = house.to_global(Vector2(51, 25))
		await _frames(4)
		_reset_camera(world.player)
		await _save_image("outdoor")
		world.player.set_physics_process(true)
		Input.action_press(&"move_up")
		for frame in range(MAX_INDOOR_WALK_FRAMES):
			await _frames(1)
			if house.has_players_inside():
				break
		Input.action_release(&"move_up")
		world.player.set_physics_process(false)
		world.player.velocity = Vector2.ZERO
		await _frames(4)
		_check(house.has_players_inside(), "实际行走进入黄色村屋")
		_check(house.get_node("Outside").self_modulate.a == 0.0, "室内屋顶由脚下探测器进入信号隐藏")
		_reset_camera(world.player)
		await _save_image("indoor")
		print("BUILDING=%s PLAYER_INDOOR=%s ROOF_ALPHA=%.1f" % [house.get_path(), world.player.global_position, house.get_node("Outside").self_modulate.a])
		await _check_main_interactions(world, house)
	world.queue_free()
	await _frames(2)
	_finish()

func _sample_performance(world: Node2D) -> void:
	var process_ms: Array[float] = []
	var physics_ms: Array[float] = []
	var frame_ms: Array[float] = []
	var previous := Time.get_ticks_usec()
	for frame in range(SAMPLE_FRAMES):
		await process_frame
		var now := Time.get_ticks_usec()
		frame_ms.append((now - previous) / 1000.0)
		previous = now
		process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	var result := {"seed": world.ground.world_seed, "startup_ms": world.startup_ms,
		"nodes": get_node_count(), "sample_frames": SAMPLE_FRAMES,
		"process_monitor_ms": _stats(process_ms), "physics_monitor_ms": _stats(physics_ms), "frame_interval_ms": _stats(frame_ms)}
	var file := FileAccess.open(OUTPUT_DIR.path_join("performance.json"), FileAccess.WRITE)
	_check(file != null, "可写入性能记录")
	if file != null:
		file.store_string(JSON.stringify(result, "\t"))
	print("PERFORMANCE=" + JSON.stringify(result))

func _stats(values: Array[float]) -> Dictionary:
	values.sort()
	var total := 0.0
	for value in values: total += value
	return {"mean": total / values.size(), "p95": values[ceili(values.size() * 0.95) - 1], "max": values.back()}

func _check_y_sort(player: Node2D, object: Node2D, kind: String) -> void:
	var player_probe := _probe(Color.WHITE)
	var object_probe := _probe(Color.RED)
	player.add_child(player_probe)
	object.add_child(object_probe)
	for in_front in [false, true]:
		player.global_position = object.global_position + Vector2(0, 6 if in_front else -6)
		_reset_camera(player)
		await _frames(3)
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var point := root.get_stretch_transform() * object_probe.get_global_transform_with_canvas().origin
		var pixel := Vector2i(point)
		_check(Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel), "遮挡采样位于画面：" + kind)
		if Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel):
			var actual := image.get_pixel(pixel.x, pixel.y)
			var expected := Color.WHITE if in_front else Color.RED
			_check(absf(actual.g - expected.g) < 0.01 and absf(actual.b - expected.b) < 0.01,
				"真实节点链的前后遮挡：%s in_front=%s actual=%s" % [kind, in_front, actual])
			print("Y_SORT=%s IN_FRONT=%s PIXEL=%s COLOR=%s" % [kind, in_front, pixel, actual])
		image.save_png(OUTPUT_DIR.path_join("y_sort_%s_%s.png" % [kind, "front" if in_front else "back"]))
	player_probe.free()
	object_probe.free()

func _probe(color: Color) -> Sprite2D:
	var image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	image.fill(color)
	var sprite := Sprite2D.new()
	sprite.texture = ImageTexture.create_from_image(image)
	sprite.z_index = 20
	sprite.z_as_relative = false
	return sprite

func _check_main_interactions(world: Node2D, house: Building) -> void:
	world.player.global_position = house.to_global(Vector2(51, -29))
	await _frames(3)
	world.player.detection_area.request_interaction()
	await _frames(3)
	var door_open: bool = house.get_node("Door").opened
	_check(door_open, "非 headless 主场景可交互开门")
	world.player.global_position = house.to_global(Vector2(10, -18))
	var creator: GDScript = load("res://item/item_creator.gd")
	var rope_item: Item = creator.create_item_from_id(PROJECT_ROPE)
	var rope := WorldItem.create(rope_item)
	world.entities.add_child(rope)
	rope.global_position = world.player.global_position
	await _frames(3)
	world.player.detection_area.request_interaction()
	await _frames(3)
	var picked_up: bool = world.player.inventory.find_item(PROJECT_ROPE) == rope_item
	_check(picked_up, "非 headless 主场景拾取绳子（本项目物品 id 17，Rope）")
	world.inventory_ui._input(_action(&"toggle_inventory"))
	var inventory_open: bool = world.inventory_ui.visible
	_check(inventory_open, "非 headless 主场景可打开背包")
	world.inventory_ui._input(_action(&"toggle_inventory"))
	print("MAIN_INTERACTIONS door_open=%s picked_up=%s inventory_open=%s" % [door_open, picked_up, inventory_open])

func _action(name: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = name
	event.pressed = true
	return event

func _reset_camera(player: Node2D) -> void:
	var camera := player.get_node("Camera2D") as Camera2D
	camera.reset_smoothing()
	camera.force_update_scroll()

func _save_image(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := OUTPUT_DIR.path_join(name + ".png")
	_check(root.get_texture().get_image().save_png(path) == OK, "写入截图：" + path)
	print("SNAPSHOT=" + path)

func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame
		await create_timer(0.0, true, true, true).timeout

func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		print("ERROR " + message)

func _finish() -> void:
	Input.action_release(&"move_up")
	_check(_slots.finish() == OK, "Temporary snapshot slot is removed before restoring the active slot")
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_errors += 1
			print("ERROR " + event.message)
	print("SNAPSHOTS=2 Y_SORT_PAIRS=3 ERRORS=%d" % _errors)
	OS.remove_logger(_log)
	quit(1 if _errors > 0 else 0)
