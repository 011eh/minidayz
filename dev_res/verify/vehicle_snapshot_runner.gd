extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT := "res://dev_res/verify/out/vehicles"
const STARTUP_FRAMES := 180
const DRIVE_FRAMES := 36
const COAST_FRAMES := 180
const FENCE_DISTANCE := 180.0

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
	for frame in range(STARTUP_FRAMES):
		if _world.is_world_ready: break
		await _frames(1)
	_check(_world.is_world_ready, "main world ready")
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
	_camera = _world.player.get_node(^"Camera2D") as Camera2D
	_camera.zoom = Vector2(4, 4)
	for car in _world.vehicle_spawner.vehicles():
		await _demonstrate(car)
	await _occlusion()
	await _finish()

func _demonstrate(car: DrivableVehicle) -> void:
	var key := String(car.resource.key)
	var forward := Vector2.from_angle(car.global_rotation)
	var parked := car.global_position
	await _move_player(parked + forward.orthogonal() * 24.0)
	await _capture(key + "_found")
	if car.fuel == 0.0:
		_check(car.refuel(VehicleMaintenanceProvider.REFUEL_AMOUNT), "provide fuel for driving sample " + key)
	await _interact()
	_check(car.driver == _world.player and _world.player.is_driving(), "real interaction enters " + key)
	if car.driver != _world.player: return
	await _capture(key + "_entered")
	Input.action_press(&"move_up")
	await _frames(DRIVE_FRAMES)
	_check(car.global_position.distance_to(parked) > 20.0 and car.motion.speed > DrivableVehicle.CRUSH_SPEED, "real forward input moves " + key)
	await _capture(key + "_driving")
	Input.action_release(&"move_up")
	await _frames(20)
	var fence := load("res://environment/objects/obst_fence_h.tscn" if absf(forward.y) > 0.5 \
		else "res://environment/objects/obst_fence_v.tscn").instantiate() as StaticBody2D
	_world.entities.add_child(fence)
	fence.global_position = car.global_position + forward * FENCE_DISTANCE
	VehicleObstacle.install(_world.entities)
	await _frames(3)
	await _capture(key + "_fence_before")
	var health_before := car.health
	Input.action_press(&"move_up")
	for frame in range(120):
		if not is_instance_valid(fence): break
		await _frames(1)
	Input.action_release(&"move_up")
	_check(not is_instance_valid(fence), "actual sliding collision destroys fence " + key)
	_check(is_equal_approx(car.health, health_before - 15.0), "fence collision applies one vehicle cost " + key)
	for frame in range(COAST_FRAMES):
		if is_zero_approx(car.motion.speed): break
		await _frames(1)
	_check(is_zero_approx(car.motion.speed), "released accelerator stops before maintenance " + key)
	await _capture(key + "_fence_after")
	await _interact()
	_check(not _world.player.is_driving(), "real interaction exits " + key)
	await _move_player(car.global_position + forward.orthogonal() * 20.0)
	var gasoline := ItemCreator.create_from_resource(VehicleMaintenanceProvider.GASOLINE) as NumberItem
	_check(_world.player.inventory.store_item(gasoline), "store Gasoline, project item id 31")
	var selected: ItemActions.ItemAction
	for option in _world.inventory_ui.item_actions.create_options(gasoline):
		if option.name == &"Refuel": selected = option
	_check(selected != null, "real inventory menu offers refuelling " + key)
	if selected != null:
		var before := car.fuel
		selected.action.call()
		_check(_world.player.status.action_runner.active, "menu begins refuelling " + key)
		_world.player.status.tick(VehicleMaintenanceProvider.REFUEL_SECONDS / 2.0)
		await _capture(key + "_refuelling")
		_world.player.status.tick(_world.player.status.item_use_remaining + 0.001)
		_check(gasoline.number == 0 and is_equal_approx(car.fuel, minf(car.resource.max_fuel, before + 50.0)), "real maintenance completion applies fuel and item cost " + key)
	await _capture(key + "_exited_refuelled")
	_world.player.floating_log.clear()
	print("VEHICLE_DEMO type=%s position=%s health=%.2f fuel=%.2f driver_detached=%s" % [key, car.global_position, car.health, car.fuel, not _world.player.is_driving()])

func _move_player(position: Vector2) -> void:
	_world.player.halt()
	_world.player.global_position = position
	_camera.reset_smoothing()
	_camera.force_update_scroll()
	await _frames(5)

func _occlusion() -> void:
	var building: Building
	for candidate in get_tree().get_nodes_in_group(&"world_building"):
		if candidate is Building and _world.ground.is_ancestor_of(candidate) \
				and candidate.scene_file_path.get_file().begins_with("city_house"):
			building = candidate
			break
	_check(building != null, "generated building available for occlusion")
	if building == null: return
	var tree: Node2D
	var pending: Array[Node] = [_world.ground]
	while not pending.is_empty():
		var node := pending.pop_back() as Node
		if node is Node2D and node.scene_file_path.get_file().begins_with("tree"):
			tree = node
			break
		pending.append_array(node.get_children())
	_check(tree != null, "generated tree available for occlusion")
	for car in _world.vehicle_spawner.vehicles():
		var parked := car.global_position
		var angle := car.global_rotation
		car.set_physics_process(false)
		car.motion.reset(0.0)
		car.global_rotation = 0.0
		for target in [building, tree]:
			if target == null: continue
			var kind := "building" if target == building else "tree"
			for side in [-1.0, 1.0]:
				var point: Vector2 = target.global_position + Vector2(0, side * 20.0)
				if target == building:
					var outside := building.get_node(^"Outside") as Sprite2D
					var bounds := outside.global_transform * outside.get_rect()
					point.x = bounds.get_center().x
					point.y = bounds.position.y - 20.0 if side < 0.0 else building.global_position.y + 20.0
				car.global_position = point
				await _move_player(car.global_position + Vector2(0, 24))
				_check(car.enter(_world.player), "attach driver for y-sort view")
				await _capture(String(car.resource.key) + "_" + kind + ("_behind" if side < 0.0 else "_front"))
				_check(_world.player.is_driving() and _world.player.get_node(^"Sprites").visible == false, "occlusion view keeps driver hidden")
				if target == building:
					_check(not building.has_players_inside(), "driver does not fade generated building interior")
				car.exit()
		car.global_position = parked
		car.global_rotation = angle
		car.motion.reset(angle)
		car.set_physics_process(true)

func _interact() -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(1)

func _capture(name: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	var picture := get_tree().root.get_texture().get_image()
	var path := OUTPUT.path_join(name + ".png")
	_check(not picture.is_empty() and picture.save_png(path) == OK, "screenshot saved " + name)
	_captures += 1
	print("VEHICLE_SCREENSHOT name=%s path=%s" % [name, path])

func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		print("FAIL " + message)

func _finish() -> void:
	Input.action_release(&"move_up")
	if is_instance_valid(_world):
		_world.queue_free()
		await _frames(4)
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_check(false, event.message)
	OS.remove_logger(_log)
	print("VEHICLE_SCREENSHOTS=%d ERRORS=%d" % [_captures, _errors])
	get_tree().quit(int(_errors > 0))
