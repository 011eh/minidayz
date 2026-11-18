extends SceneTree

const Support := preload("res://dev_res/verify/verify_support.gd")
const SlotGuard = preload("res://dev_res/verify/snapshot_slot_guard.gd")
const OUTPUT_DIR := "res://dev_res/verify/out/events"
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
	create_timer(120.0).timeout.connect(func(): quit(1))
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1080, 720)
	var config := root.get_node("GameConfig")
	config.map_seed = 1
	config.level = 3
	var world: Node2D = load("res://world.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await _frames(12)
	_check(world.is_world_ready, "World ready for location captures")
	if not world.is_world_ready:
		quit(1)
		return
	var actor: Node2D = world.player
	actor.set_physics_process(false)
	actor.status.set_physics_process(false)
	var clock := root.get_node("TimeSystem")
	var weather := root.get_node("WeatherSystem")
	clock.reset_run(12 * 60)
	clock.set_physics_process(false)
	weather.set_weather(false, weather.rains_level)
	await _frames(6)
	var entrance: Node2D
	var helicopter: Node2D
	var armored: Node2D
	for site in world.event_sites:
		if site.scene_file_path.ends_with("bunker_entrance.tscn"):
			entrance = site
		elif site.scene_file_path.ends_with("heli_crash.tscn"):
			helicopter = site
		elif site.scene_file_path.contains("hammer_crash"):
			armored = site
	_check(entrance != null and helicopter != null and armored != null, "All surface location kinds exist")
	if entrance == null or helicopter == null or armored == null:
		quit(1)
		return
	for entry in [[helicopter, "helicopter_wreck"], [armored, "armored_wreck"]]:
		actor.global_position = entry[0].global_position + Vector2(0, 100)
		await _capture(actor, entry[1])
	actor.global_position = helicopter.global_position + Vector2(0, 100)
	await _frames(3)
	world.minimap_state.scan(actor)
	actor.global_position = entrance.global_position
	await _frames(3)
	_check(world.bunker_host.dialog.visible, "Entrance contact opens confirmation before the location capture")
	world.bunker_host.dialog.cancel()
	await _capture(actor, "bunker_entrance")
	world.bunker_host.request_entry(actor, entrance)
	_check(world.bunker_host.dialog.visible, "Entry confirmation visible")
	world.bunker_host.dialog.confirmed.emit(null)
	await _frames(50)
	_check(world.world_state.in_bunker and not world.bunker_host.transitioning, "Bunker transition completes")
	if world.world_state.in_bunker:
		await _capture(actor, "bunker_interior")
		world.inventory_ui.open_inventory()
		await _capture(actor, "bunker_inventory")
		world.inventory_ui.close_inventory()
		actor.global_position = world.bunker_host.bunker.get_node("Exit").global_position
		await _frames(3)
		world.bunker_host.request_exit(actor)
		world.bunker_host.dialog.confirmed.emit(null)
		await _frames(50)
	_check(not world.world_state.in_bunker, "Player returns to surface")
	world.airdrop_system.set_physics_process(false)
	var crate: Node2D = world.airdrop_system.drop(actor.global_position + Vector2(100, -40))
	_check(crate != null, "Mode-facing drop interface creates a crate")
	if crate != null:
		world.airdrop_system.tick(4.0)
		_check(crate.is_landed() and crate.get_node("Parachute").modulate.a == 0.0, "Landed crate has finished folding its parachute")
		await _capture(actor, "airdrop_landed")
	world.minimap.toggle()
	await _capture(actor, "minimap")
	world.minimap.close()
	var panel: Node2D
	for node in world.ground.locations_root.find_children("*", "", true, false):
		if node.scene_file_path.ends_with("shooting_range_panel.tscn"):
			panel = node
			break
	_check(panel != null, "Shooting range exists in generated world")
	if panel != null:
		actor.global_position = panel.global_position
		await _frames(3)
		_check(panel.press(actor), "Actual range panel raises both targets")
		await _capture(actor, "shooting_range", Vector2(0, -130), Vector2(1.5, 1.5))
	world.queue_free()
	await _frames(3)
	_check(_slots.finish() == OK, "Temporary snapshot slot is removed before restoring the active slot")
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_check(false, event.message)
	print("EVENT_CAPTURES=8 ERRORS=%d" % _errors)
	OS.remove_logger(_log)
	quit(1 if _errors else 0)

func _frames(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame

func _capture(actor: Node2D, filename: String, offset := Vector2.ZERO, zoom := Vector2(2, 2)) -> void:
	var camera := actor.get_node("Camera2D") as Camera2D
	camera.offset = offset
	camera.zoom = zoom
	camera.position_smoothing_enabled = false
	camera.reset_smoothing()
	camera.force_update_scroll()
	await _frames(5)
	await RenderingServer.frame_post_draw
	var path := OUTPUT_DIR.path_join(filename + ".png")
	_check(root.get_texture().get_image().save_png(path) == OK, "Image saved: " + filename)
	print("CAPTURE=" + path)

func _check(value: bool, message: String) -> void:
	if not value:
		_errors += 1
		print("FAIL " + message)
