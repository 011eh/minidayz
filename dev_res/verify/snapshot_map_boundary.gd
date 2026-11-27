extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const SlotGuard = preload("res://dev_res/verify/snapshot_slot_guard.gd")
const OUTPUT_DIR := "res://dev_res/verify/out/map_boundary"
const WINDOW_SIZES := {"desktop": Vector2i(1280, 672), "mobile": Vector2i(1280, 576)}
const VIEWS := {
	"west": Vector2(-110, 8000), "east": Vector2(16550, 8000),
	"north": Vector2(8000, 65), "south": Vector2(8000, 16265),
	"north_west": Vector2(30, 65), "north_east": Vector2(16290, 65),
	"south_west": Vector2(30, 16265), "south_east": Vector2(16290, 16265),
}

var _slots := SlotGuard.new()
var _log := Support.EngineLog.new()
var _errors := 0


func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")


func _finalize() -> void:
	_slots.finish()


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void: quit(1))
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--out"], [])
	if args.has("error"):
		print("FAIL " + args.error)
		quit(1)
		return
	var output: String = args.get("--out", OUTPUT_DIR)
	if not _slots.begin(self):
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.position = Vector2i(40, 40)
	var config := root.get_node("GameConfig")
	config.map_seed = 1
	config.level = 0
	var world: Node2D = load("res://world.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	while not world.is_world_ready:
		await process_frame
	world.process_mode = Node.PROCESS_MODE_DISABLED
	var camera := world.player.get_node("Camera2D") as Camera2D
	DirAccess.make_dir_recursive_absolute(output)
	for profile in WINDOW_SIZES:
		root.size = WINDOW_SIZES[profile]
		for view in VIEWS:
			world.player.global_position = VIEWS[view]
			camera.reset_smoothing()
			camera.force_update_scroll()
			for frame in range(4):
				await process_frame
			await RenderingServer.frame_post_draw
			var path := output.path_join(profile + "_" + view + ".png")
			var result := root.get_texture().get_image().save_png(path)
			_errors += int(result != OK)
			print("BOUNDARY_SNAPSHOT profile=%s view=%s zoom=%s path=%s error=%s" % [profile, view, camera.zoom, path, result])
	world.queue_free()
	await process_frame
	await process_frame
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_errors += 1
			print("FAIL ENGINE " + event.message)
	OS.remove_logger(_log)
	print("BOUNDARY_SNAPSHOTS=%d ERRORS=%d" % [WINDOW_SIZES.size() * VIEWS.size(), _errors])
	quit(1 if _errors > 0 else 0)
