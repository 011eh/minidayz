extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT := "res://dev_res/verify/out/progression"
var _errors := 0
var _log := Support.EngineLog.new()

func _ready() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	var window := get_tree().root
	window.mode = Window.MODE_WINDOWED
	window.size = Vector2i(1280, 672)
	_check(DirAccess.make_dir_recursive_absolute(OUTPUT) == OK, "screenshot directory created")
	GameConfig.map_seed = 1
	GameConfig.level = 0
	TimeSystem.set_physics_process(false)
	var world: GameWorld = load("res://world.tscn").instantiate()
	window.add_child(world)
	for frame in range(90):
		if world.is_world_ready:
			break
		await _frames(1)
	_check(world.is_world_ready, "world ready")
	if not world.is_world_ready:
		_finish()
		return
	world.player.set_physics_process(false)
	world.player.status.set_physics_process(false)
	world.creature_spawner.process_mode = Node.PROCESS_MODE_DISABLED
	for creature in world.creature_spawner.creatures():
		creature.process_mode = Node.PROCESS_MODE_DISABLED
	TimeSystem.reset_run(720)
	WeatherSystem.set_weather(false, GameWeather.Precipitation.RAIN)
	world.atmosphere.advance(10.0)
	var panel := world.perk_panel
	var progression := world.player.progression
	progression.add_xp(184)
	panel.toggle()
	_check(panel.state_for(&"metabolism") == &"affordable", "affordable panel state")
	await _capture("perk_affordable")
	panel.buy_selected()
	_check(panel.state_for(&"metabolism") == &"learned", "learned panel state")
	await _capture("perk_learned")
	panel.select_perk(&"runner")
	_check(panel.state_for(&"runner") == &"locked", "unaffordable panel state")
	await _capture("perk_unaffordable")
	panel.select_perk(&"spotter")
	await _capture("survivor_detection_perk")
	panel.close()
	TimeSystem.reset_run(120)
	world.atmosphere.set_night_strength(1.0)
	await _capture("night_before")
	var before := world.atmosphere.tint.color
	progression.grant_perk(&"eye")
	_check(world.atmosphere.tint.color.r > before.r, "night vision visibly brightens world")
	await _capture("night_after")
	TimeSystem.reset_run(720)
	progression.reset()
	var annotation := Label.new()
	annotation.position = Vector2(440, 100)
	world.get_node("UI").add_child(annotation)
	var start := world.player.global_position
	for speed in [130.0, 100.0]:
		world.player.global_position = start
		world.player.halt()
		world.player.status.speed = speed
		world.player.set_physics_process(true)
		Input.action_press(&"move_right")
		await _frames(60)
		Input.action_release(&"move_right")
		world.player.set_physics_process(false)
		var distance := world.player.global_position.distance_to(start)
		annotation.text = "Movement speed: %.0f px/s | 60 physics frames: %.1f px" % [speed, distance]
		print("MOVEMENT speed=%.0f displacement=%.3f" % [speed, distance])
		_check(distance > 0.0, "movement comparison advances player")
		await _capture("movement_%.0f" % speed)
	world.player.status.speed = 100.0
	world.queue_free()
	await _frames(3)
	_finish()

func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _capture(name: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	var path := OUTPUT.path_join(name + ".png")
	var error := get_tree().root.get_texture().get_image().save_png(path)
	_check(error == OK, "screenshot saved " + name)
	print("PROGRESSION_SCREENSHOT name=%s error=%d path=%s" % [name, error, path])

func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		print("FAIL " + message)

func _finish() -> void:
	Input.action_release(&"move_right")
	for entry in _log.take_events():
		if entry.type != Logger.ERROR_TYPE_WARNING:
			_check(false, entry.message)
	OS.remove_logger(_log)
	print("PROGRESSION_SNAPSHOT ERRORS=%d" % _errors)
	get_tree().quit(int(_errors > 0))
