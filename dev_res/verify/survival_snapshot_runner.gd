extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
@onready var root: Window = get_tree().root
var _errors := 0
var _log := Support.EngineLog.new()
var _out := "res://dev_res/verify/out/survival"

func _ready() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	var config: Node = root.get_node("GameConfig")
	var clock: Node = root.get_node("TimeSystem")
	var weather: Node = root.get_node("WeatherSystem")
	var args := Support.parse_args(OS.get_cmdline_user_args(),["--out"])
	_out = "res://dev_res/verify/out/" + args.get("--out","survival")
	DirAccess.make_dir_recursive_absolute(_out)
	config.map_seed = 1
	config.level = 0
	clock.reset_run(720)
	clock.set_physics_process(false)
	var world := load("res://world.tscn").instantiate() as GameWorld
	root.add_child(world)
	for frame in range(90):
		if world.is_world_ready: break
		await _frames(1)
	_check(world.is_world_ready,"主世界就绪")
	world.player.set_physics_process(false)
	world.player.status.set_physics_process(false)
	world.creature_spawner.process_mode = Node.PROCESS_MODE_DISABLED
	for creature in world.creature_spawner.creatures(): creature.process_mode = Node.PROCESS_MODE_DISABLED
	var status := world.player.status
	status.hunger_decrease_rate = 0.0
	status.thirst_decrease_rate = 0.0
	status.hunger = 40.0
	status.thirst = 40.0
	var room: Building
	for building in get_tree().get_nodes_in_group("world_building"):
		if world.ground.is_ancestor_of(building) and building.scene_file_path == "res://environment/building/village_yellow.tscn":
			room = building
			break
	_check(room != null,"世界中存在暖屋")
	if room == null:
		get_tree().quit(1)
		return
	var interior := room.interior_zone.get_child(0) as CollisionShape2D
	world.player.global_position = interior.global_position + Vector2(0,200)
	world.player.get_node("Camera2D").reset_smoothing()
	await _frames(5)
	status.temperature = 50.0
	world.debug_advance(5.0)
	_check(status.temperature < 50.0,"室外降温")
	print("OUTDOOR temperature=%.3f instantaneous=%.3f" % [status.temperature,status.instantaneous_temperature])
	for name in ["down_jacket","warm_hat","hunter_pants"]:
		var resource: GearResource = load("res://item/res/gear/%s.tres" % name)
		world.player.inventory.put_to_inventory(ItemCreator.create_from_resource(resource))
	world.player.global_position = interior.global_position
	await _frames(5)
	status.temperature = 50.0
	world.debug_advance(5.0)
	_check(status.temperature > 50.0 and status.is_under_eave(),"穿保暖衣物进入暖屋回升")
	print("INDOOR temperature=%.3f instantaneous=%.3f" % [status.temperature,status.instantaneous_temperature])
	var start: float = clock.survival_seconds
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F6
	event.pressed = true
	for hour_step in range(24): world._unhandled_key_input(event)
	_check(is_equal_approx(clock.survival_seconds-start,2160.0),"调试按键走完整昼夜")
	print("DEBUG_DAY seconds=%.1f day=%d health=%.1f" % [clock.survival_seconds-start,clock.day_count,status.health])
	world.player.global_position = interior.global_position + Vector2(0,200)
	await _frames(5)
	for state in ["day","night","rain","blizzard"]:
		clock.reset_run(120 if state == "night" else 720)
		weather.set_weather(state in ["rain","blizzard"],GameWeather.Precipitation.BLIZZARD if state == "blizzard" else GameWeather.Precipitation.RAIN)
		world.atmosphere.advance(10.0)
		world.status_ui.update_status_ui()
		await _frames(120)
		await RenderingServer.frame_post_draw
		var path := _out.path_join(state + ".png")
		var error := root.get_texture().get_image().save_png(path)
		_check(error == OK,"截图保存")
		print("SURVIVAL_SCREENSHOT state=%s path=%s error=%d" % [state,path,error])
	world.queue_free()
	await _frames(4)
	for entry in _log.take_events():
		if entry.type != Logger.ERROR_TYPE_WARNING:
			_check(false,entry.message)
	print("SURVIVAL_SNAPSHOT ERRORS=%d" % _errors)
	OS.remove_logger(_log)
	get_tree().quit(int(_errors > 0))

func _check(value: bool, message: String) -> void:
	if not value:
		_errors += 1
		print("FAIL " + message)

func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout
