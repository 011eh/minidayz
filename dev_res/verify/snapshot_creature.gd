extends SceneTree

## Creature survey in the real main scene (seed 1, level 1 by default), run without --headless:
##  1. pathing: 5 chasing normal zombies around a static player in a village, a city, a
##     military camp and a forest block for 60 s each; reach rate, stuck seconds, unstuck turns;
##  2. performance: the spawner running while the player is moved across the map, peak live
##     creatures and frame times, plus a 150-zombie stress around the player;
##  3. screenshots: chase, corpse with drop, forest animals.
## Output: <out>/survey_<timestamp>.json (or shots_<timestamp>.json with --shots-only) and *.png, where
## <out> is dev_res/verify/out/creature_survey or `-- --out <dir name under out/>`. Exit 1 on engine errors.

const Support = preload("res://dev_res/verify/verify_support.gd")
const SlotGuard = preload("res://dev_res/verify/snapshot_slot_guard.gd")
const DEFAULT_OUTPUT_DIR := "res://dev_res/verify/out/creature_survey"
var OUTPUT_DIR := DEFAULT_OUTPUT_DIR
const NORMAL := "res://creature/resources/zed_normal.tres"
const FORESTS := ["res://environment/location_template/wild/forest_1.tscn", "res://environment/location_template/wild/forest_2.tscn"]
const PATH_SECONDS := 60.0
const TOUR_HOP_USEC := 1_100_000
const TOUR_HOP_TIMEOUT_USEC := 10_000_000

var _log := Support.EngineLog.new()
var _errors := 0
var _slots := SlotGuard.new()

func _finalize() -> void:
	_slots.finish()
# Untyped: this SceneTree script compiles before autoloads exist, so it cannot name classes that use GameConfig.
var _world
var _rng := RandomNumberGenerator.new()

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	if not _slots.begin(self):
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var level := 1
	var level_index := args.find("--level")
	if level_index >= 0 and level_index + 1 < args.size():
		level = clampi(int(args[level_index + 1]), 0, 3)
	var out_index := args.find("--out")
	if out_index >= 0 and out_index + 1 < args.size():
		OUTPUT_DIR = "res://dev_res/verify/out/" + args[out_index + 1].validate_filename()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1080, 720)
	_rng.seed = 2025
	var config := root.get_node("GameConfig")
	config.map_seed = 1
	config.level = level
	_world = load("res://world.tscn").instantiate()
	root.add_child(_world)
	current_scene = _world
	for frame in range(120):
		if _world.is_world_ready:
			break
		await _frames(1)
	_check(_world.is_world_ready, "主场景就绪")
	if not _world.is_world_ready:
		_finish({})
		return
	var startup := {"ms": snappedf(_world.startup_ms, 0.01),
		"level": level, "nodes": get_node_count(), "static_memory_bytes": OS.get_static_memory_usage()}
	var report := {}
	var shots_only := "--shots-only" in OS.get_cmdline_user_args()
	var performance_only := "--performance-only" in OS.get_cmdline_user_args()
	if not shots_only:
		report["startup"] = startup
	if not shots_only and not performance_only:
		report["pathing"] = await _pathing()
	if not shots_only:
		report["performance"] = await _performance()
	if not performance_only:
		report["screenshots"] = await _screenshots()
	_finish(report)

# ---------- pathing ----------

func _pathing() -> Dictionary:
	var spawner = _world.creature_spawner
	spawner.set_physics_process(false)
	var player = _world.player
	player.set_physics_process(false)
	player.status.process_mode = Node.PROCESS_MODE_DISABLED
	# The survey measures creatures, not the player's death.
	player.status.max_health = 1000000
	player.status.health = 1000000.0
	var kinds := {"village": ["/village/"], "city": ["/city/"], "military": ["/military/"], "forest": FORESTS}
	var result := {}
	var all_reached := 0
	var all_count := 0
	var stuck_over_3 := 0
	for kind in kinds:
		_clear_creatures()
		var centre := _block_centre(kinds[kind])
		var spot := _free_spot_near(centre)
		if not is_finite(spot.x):
			_check(false, "找不到 %s 地块的玩家位置" % kind)
			continue
		player.global_position = spot
		await _frames(3)
		var zombies := []
		var attempts := 0
		while zombies.size() < 5 and attempts < 400:
			attempts += 1
			var at := spot + Vector2.RIGHT.rotated(_rng.randf() * TAU) * _rng.randf_range(150.0, 330.0)
			var zombie = spawner.spawn(load(NORMAL), at, true)
			if zombie != null:
				zombies.append(zombie)
		await _frames(1)
		for zombie in zombies:
			zombie.state_machine.set_state(&"Chase")
		var reached := {}
		var elapsed := 0.0
		while elapsed < PATH_SECONDS:
			await physics_frame
			elapsed += 1.0 / Engine.physics_ticks_per_second
			for zombie in zombies:
				if is_instance_valid(zombie) and not reached.has(zombie) and zombie.touching_target():
					reached[zombie] = elapsed
		var rows := []
		for zombie in zombies:
			if not is_instance_valid(zombie):
				continue
			rows.append({"reached": reached.has(zombie), "seconds_to_reach": reached.get(zombie, -1.0),
				"stuck_seconds": snappedf(zombie.stuck_seconds_total, 0.01), "unstuck_turns": zombie.unstuck_count,
				"final_state": String(zombie.current_state_name())})
			all_count += 1
			if reached.has(zombie):
				all_reached += 1
			if zombie.stuck_seconds_total > 3.0:
				stuck_over_3 += 1
		result[kind] = {"player": [snappedf(spot.x, 1), snappedf(spot.y, 1)], "zombies": rows}
		print("PATHING %s spawned=%d reached=%d rows=%s" % [kind, zombies.size(), reached.size(), rows])
	result["summary"] = {"zombies": all_count, "reached": all_reached, "stuck_over_3s": stuck_over_3,
		"reach_rate": snappedf(float(all_reached) / maxf(1.0, all_count), 0.01),
		"stuck_over_3s_rate": snappedf(float(stuck_over_3) / maxf(1.0, all_count), 0.01)}
	print("PATHING_SUMMARY %s" % [result.summary])
	_clear_creatures()
	return result

# ---------- performance ----------

func _performance() -> Dictionary:
	var spawner = _world.creature_spawner
	var player = _world.player
	player.status.health = player.status.max_health
	player.set_physics_process(false)
	player.status.process_mode = Node.PROCESS_MODE_DISABLED
	spawner.set_physics_process(false)
	# Frame time is measured as wall-clock time between consecutive process frames (Time.get_ticks_usec);
	# Performance TIME_* monitors do not measure these wall-clock frame intervals. V-sync is
	# switched off for this section so the numbers show frame cost rather than the monitor refresh.
	var vsync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_clear_creatures()
	await _frames(2)
	var idle := await _sample_frames(240)
	spawner.set_physics_process(true)
	# Slow frames can advance wall time before the spawner's physical poll completes.
	var peak := 0
	var visible_peak := 0
	var planned_hops := 0
	var hops := 0
	var hops_with_checks := 0
	var hop_samples: Array[Dictionary] = []
	var start_checks: int = spawner.metrics().checks
	var tour_frames: Array[float] = []
	var peak_frames: Array[float] = []
	var visible_peak_frames: Array[float] = []
	var map_px := float(WorldGrid.SIZE_IN_BLOCKS * WorldGrid.BLOCK_PX)
	for row in [0.3, 0.5, 0.7]:
		var x := 600.0
		while x < map_px - 600.0:
			x += 450.0
			planned_hops += 1
			var destination := _free_spot_near(_world.ground.to_global(Vector2(x, map_px * row)))
			if not is_finite(destination.x):
				continue
			hops += 1
			var previous_checks: int = spawner.metrics().checks
			player.global_position = destination
			player.status.health = player.status.max_health
			var last := Time.get_ticks_usec()
			var hop_started := last
			while Time.get_ticks_usec() - hop_started < TOUR_HOP_USEC or spawner.metrics().checks <= previous_checks:
				if Time.get_ticks_usec() - hop_started >= TOUR_HOP_TIMEOUT_USEC:
					break
				await process_frame
				var now := Time.get_ticks_usec()
				var frame_ms := (now - last) / 1000.0
				last = now
				tour_frames.append(frame_ms)
				var creatures: Array = spawner.creatures()
				var alive := creatures.size()
				var visible := 0
				for creature in creatures:
					if creature.is_visible_in_tree() and creature.get_viewport_rect().has_point(
							creature.get_global_transform_with_canvas().origin):
						visible += 1
				if alive > peak:
					peak = alive
					peak_frames.clear()
				if alive == peak:
					peak_frames.append(frame_ms)
				if visible > visible_peak:
					visible_peak = visible
					visible_peak_frames.clear()
				if visible == visible_peak:
					visible_peak_frames.append(frame_ms)
			var elapsed_usec := Time.get_ticks_usec() - hop_started
			var hop_checks: int = spawner.metrics().checks - previous_checks
			var timed_out := hop_checks <= 0
			hop_samples.append({"hop": hops, "elapsed_usec": elapsed_usec,
				"checks": hop_checks, "timed_out": timed_out})
			_check(elapsed_usec >= TOUR_HOP_USEC, "巡游跳点 %d 墙钟停留至少 1.1 秒" % hops)
			_check(not timed_out, "巡游跳点 %d 刷新检查等待超时 elapsed_usec=%d checks=%d" % [hops, elapsed_usec, hop_checks])
			if hop_checks > 0:
				hops_with_checks += 1
	var checks_during_tour: int = int(spawner.metrics().checks) - start_checks
	_check(planned_hops > 0, "性能巡游计划包含跳点")
	_check(hops > 0, "性能巡游至少完成一个有效跳点")
	_check(hops_with_checks == hops, "每个巡游跳点至少触发一次生物刷新检查")
	_check(not tour_frames.is_empty(), "性能巡游采集到帧样本")
	_check(not peak_frames.is_empty(), "生物在场峰值采集到帧样本")
	_check(not visible_peak_frames.is_empty(), "同屏生物峰值采集到帧样本")
	var tour := {"peak_alive": peak, "visible_peak": visible_peak, "frame_ms": _stats(tour_frames),
		"frame_ms_at_peak": _stats(peak_frames), "frame_ms_at_visible_peak": _stats(visible_peak_frames),
		"metrics": spawner.metrics(), "planned_hops": planned_hops,
		"hops": hops, "hops_with_checks": hops_with_checks,
		"checks_during_tour": checks_during_tour,
		"hop_samples": hop_samples, "hop_timeout_usec": TOUR_HOP_TIMEOUT_USEC,
		"static_memory_bytes": OS.get_static_memory_usage()}
	print("PERF_TOUR %s" % [tour])
	spawner.set_physics_process(false)
	_clear_creatures()
	var spot := _free_spot_near(player.global_position)
	player.global_position = spot
	player.status.max_health = 1000000
	player.status.health = 1000000.0
	await _frames(2)
	var baseline := await _sample_frames(240)
	# 150 zombies inside their 335 px sight with a clear line, so they acquire and chase on their own;
	# the chase is also forced once in case a few spawned behind cover.
	var zombies := []
	var attempts := 0
	while zombies.size() < 150 and attempts < 4000:
		attempts += 1
		var at := spot + Vector2.RIGHT.rotated(_rng.randf() * TAU) * _rng.randf_range(120.0, 320.0)
		var zombie = spawner.spawn(load(NORMAL), at, true)
		if zombie != null:
			zombies.append(zombie)
	await _frames(2)
	for zombie in zombies:
		zombie.state_machine.set_state(&"Chase")
	await _frames(5)
	var start_states := _state_histogram(zombies)
	var loaded := await _sample_frames(240)
	var end_states := _state_histogram(zombies)
	var stress := {"zombies": zombies.size(), "player_alive": player.status.health > 0.0,
		"frame_ms_without": baseline, "frame_ms_with": loaded, "states_at_start": start_states, "states_at_end": end_states}
	print("PERF_STRESS %s" % [stress])
	var stress_memory := OS.get_static_memory_usage()
	_clear_creatures()
	player.status.health = player.status.max_health
	DisplayServer.window_set_vsync_mode(vsync)
	return {"idle_frame_ms": idle, "tour": tour, "stress": stress,
		"static_memory_bytes_under_stress": stress_memory, "vsync_during_measure": "disabled"}

func _sample_frames(frames: int) -> Dictionary:
	var samples: Array[float] = []
	var last := Time.get_ticks_usec()
	for frame in range(frames):
		await process_frame
		var now := Time.get_ticks_usec()
		samples.append((now - last) / 1000.0)
		last = now
	return _stats(samples)

func _stats(samples: Array[float]) -> Dictionary:
	if samples.is_empty():
		return {}
	var sorted := samples.duplicate()
	sorted.sort()
	return {"frames": sorted.size(), "median": snappedf(sorted[sorted.size() / 2], 0.01),
		"p95": snappedf(sorted[mini(sorted.size() - 1, int(sorted.size() * 0.95))], 0.01), "max": snappedf(sorted[-1], 0.01)}

func _state_histogram(creatures: Array) -> Dictionary:
	var result := {}
	for creature in creatures:
		var key := String(creature.current_state_name()) if is_instance_valid(creature) else "freed"
		result[key] = result.get(key, 0) + 1
	return result

# ---------- screenshots ----------

func _screenshots() -> Dictionary:
	var spawner = _world.creature_spawner
	var player = _world.player
	var shots := {}
	var village := _free_spot_near(_block_centre(["/village/"]))
	player.global_position = village
	player.status.max_health = 1000000
	player.status.health = 1000000.0
	await _frames(3)
	for index in range(4):
		spawner.spawn(load(NORMAL), village + Vector2(160 + index * 25, -60 + index * 40), true)
	await _seconds(1.0)
	var nearby := []
	for creature in spawner.creatures():
		if creature.global_position.distance_to(village) < 400.0:
			nearby.append("%s:%s" % [creature.resource.id, creature.current_state_name()])
	# The standing / lying zombie figures on village roads are ground decoration tiles, not creatures.
	print("CHASE_NEARBY %s" % [nearby])
	shots["chase"] = await _save("chase")
	_clear_creatures()
	var victim
	for attempt in range(60):
		victim = spawner.spawn(load(NORMAL), village + Vector2(60, 30), true)
		if victim == null:
			break
		victim.set_physics_process(false)
		var before := _items_near(village)
		victim.kill(player)
		await _frames(2)
		if _items_near(village) > before:
			break
	await _frames(20)
	shots["corpse_and_drop"] = await _save("corpse_drop")
	var map_middle: Vector2 = _world.ground.to_global(Vector2.ONE * WorldGrid.SIZE_IN_BLOCKS * WorldGrid.BLOCK_PX * 0.5)
	var forests := _template_centres(FORESTS)
	forests.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(map_middle) < b.distance_to(map_middle))
	var forest := _free_spot_near(forests[0] if not forests.is_empty() else Vector2.INF)
	player.global_position = forest
	await _frames(2)
	var animals := {}
	for entry in [["wolf", Vector2(150, -60)], ["wolf", Vector2(170, -20)], ["deer", Vector2(-160, 40)],
			["rabbit", Vector2(-120, -90)], ["crow", Vector2(90, 110)]]:
		var creature = spawner.spawn(load("res://creature/resources/%s.tres" % entry[0]), forest + entry[1], true)
		if creature != null:
			creature.set_physics_process(false)
			animals[entry[0]] = animals.get(entry[0], 0) + 1
			print("ANIMAL %s at %s player %s" % [entry[0], creature.global_position, player.global_position])
	await _frames(10)
	shots["forest_animals"] = await _save("forest_animals")
	shots["animals"] = animals
	_clear_creatures()
	return shots

func _items_near(at: Vector2) -> int:
	var count := 0
	for child in _world.entities.get_children():
		if child is WorldItem and child.global_position.distance_to(at) < 120.0:
			count += 1
	return count

func _save(file_name: String) -> String:
	var camera := _world.player.get_node("Camera2D") as Camera2D
	camera.reset_smoothing()
	camera.force_update_scroll()
	await _frames(3)
	var image := root.get_viewport().get_texture().get_image()
	var path := OUTPUT_DIR + "/" + file_name + ".png"
	var error := image.save_png(ProjectSettings.globalize_path(path))
	_check(error == OK, "保存截图 " + path)
	print("SNAPSHOT=%s" % path)
	return path

# ---------- helpers ----------

## Centre of the first location template whose scene path contains one of `fragments`.
func _block_centre(fragments: Array) -> Vector2:
	var centres := _template_centres(fragments)
	return centres[0] if not centres.is_empty() else Vector2.INF

func _template_centres(fragments: Array) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for node in _world.ground.locations_root.get_children():
		if not node is LocationTemplate:
			continue
		for fragment in fragments:
			if fragment in node.scene_file_path:
				result.append(node.global_position + Vector2.ONE * WorldGrid.BLOCK_PX * 0.5)
				break
	return result

func _free_spot_near(centre: Vector2) -> Vector2:
	if not is_finite(centre.x):
		return Vector2.INF
	for radius in range(0, 600, 20):
		for step in range(16):
			var candidate := centre + Vector2.RIGHT.rotated(TAU * step / 16.0) * radius
			if _world.is_spawn_position_valid(candidate) or _clear(candidate):
				return candidate
	return Vector2.INF

func _clear(at: Vector2) -> bool:
	var shape := CircleShape2D.new()
	shape.radius = 16.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, at)
	query.collision_mask = 1 << 1
	return _world.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func _clear_creatures() -> void:
	for creature in _world.creature_spawner.creatures():
		creature.remove_quietly()
	for corpse in get_nodes_in_group(&"creature_corpse"):
		corpse.queue_free()

func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame
		await create_timer(0.0, true, true, true).timeout

func _seconds(seconds: float) -> void:
	for frame in range(roundi(seconds * Engine.physics_ticks_per_second)):
		await physics_frame

func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		print("FAIL " + message)

func _finish(report: Dictionary) -> void:
	_check(_slots.finish() == OK, "Temporary snapshot slot is removed before restoring the active slot")
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_errors += 1
			print("FAIL ENGINE %s:%d %s" % [event.source, event.line, event.message])
	report["machine"] = {"cpu": OS.get_processor_name(), "cores": OS.get_processor_count(),
		"gpu": RenderingServer.get_video_adapter_name(), "renderer": RenderingServer.get_current_rendering_driver_name(),
		"godot": Engine.get_version_info().string}
	# Each run writes its own file so later runs (e.g. --shots-only) never overwrite earlier evidence.
	var kind := "shots" if "--shots-only" in OS.get_cmdline_user_args() else (
		"performance" if "--performance-only" in OS.get_cmdline_user_args() else "survey")
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "")
	var path := ProjectSettings.globalize_path("%s/%s_%s.json" % [OUTPUT_DIR, kind, stamp])
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  "))
	print("SURVEY_JSON=%s" % path)
	print("CREATURE_SURVEY ERRORS=%d" % _errors)
	OS.remove_logger(_log)
	quit(1 if _errors > 0 else 0)
