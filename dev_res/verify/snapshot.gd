extends SceneTree


const Support = preload("res://dev_res/verify/verify_support.gd")
const GroundScript = preload("res://environment/ground.gd")
const OUTPUT_DIR := "res://dev_res/verify/out"
const CAPTURE_SIZE := Vector2i(WorldGrid.BLOCK_PX, WorldGrid.BLOCK_PX)
const GRASS_COLOR := Color("526b35")
const FOOTPRINT_COLOR := Color(0.65, 0.58, 0.45, 0.4)

var _log := Support.EngineLog.new()
var _errors := 0
var _viewport: SubViewport


func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		_error("截图超时")
		_finish(1))
	var args := Support.parse_args(OS.get_cmdline_user_args(),
		["--template", "--seed", "--out", "--out-dir", "--level", "--block", "--blocks-wide"], ["--world"])
	if args.has("error"):
		_error(args.error)
		_finish(1)
		return
	var world_mode: bool = args.get("--world", false)
	if world_mode == args.has("--template"):
		_error("必须且只能选择 --template 或 --world")
	var seeds := Support.integer_list(args.get("--seed", "1"), -9223372036854775808, 9223372036854775807)
	var levels := Support.integer_list(args.get("--level", "0"), 0, 3)
	var widths := Support.integer_list(args.get("--blocks-wide", "3"), 1, WorldGrid.SIZE_IN_BLOCKS)
	var coordinates: String = args.get("--block", "")
	var block := Vector2i.ZERO
	if world_mode:
		var parts := coordinates.split(",", true)
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			_error("--world 必须指定 --block X,Y")
		else:
			block = Vector2i(parts[0].to_int(), parts[1].to_int())
			if block.x < 0 or block.y < 0 or block.x >= WorldGrid.SIZE_IN_BLOCKS or block.y >= WorldGrid.SIZE_IN_BLOCKS:
				_error("--block 超出世界范围")
	elif args.has("--block") or args.has("--level") or args.has("--blocks-wide"):
		_error("--block、--level、--blocks-wide 仅适用于 --world")
	if seeds.size() != 1 or 0 in seeds or levels.size() != 1 or widths.size() != 1:
		_error("种子、关卡、视野宽度必须各为一个有效整数")
	if _errors > 0:
		_finish(1)
		return
	var seed_value := seeds[0]
	var level_value := levels[0]
	var blocks_wide := widths[0] if world_mode else 1
	var path: String = "res://environment/ground.tscn" if world_mode else args["--template"]
	var output_dir: String = args.get("--out-dir", OUTPUT_DIR)
	var filename: String = args.get("--out", "")
	if filename.is_empty():
		filename = "world_seed%d_level%d_block%d_%d_wide%d.png" % [
			seed_value, level_value, block.x, block.y, blocks_wide] if world_mode else \
			"%s_seed%d.png" % [path.get_file().get_basename(), seed_value]
	if not filename.is_valid_filename() or not filename.ends_with(".png"):
		_error("--out 必须是输出目录内的 PNG 文件名")
		_finish(1)
		return
	root.size = Vector2i(128, 128)
	root.position = Vector2i(16, 16)
	_viewport = SubViewport.new()
	_viewport.size = CAPTURE_SIZE
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var host := Node2D.new()
	_viewport.add_child(host)
	var scene := load(path) as PackedScene
	if scene == null:
		_error("场景无法加载：%s" % path)
		_finish(1)
		return
	var instance := scene.instantiate()
	if world_mode:
		if instance.get_script() != GroundScript:
			_error("整图场景根脚本不是 Ground")
			instance.free()
			_finish(1)
			return
		instance.map_seed = seed_value
		instance.level = level_value
		host.add_child(instance)
		_disable_dev_views(instance)
	else:
		var template := instance as LocationTemplate
		if template == null:
			_error("模板根节点不是 LocationTemplate：%s" % path)
			instance.free()
			_finish(1)
			return
		_add_rect(host, Rect2(Vector2.ZERO, Vector2(CAPTURE_SIZE)), GRASS_COLOR)
		for cell in template.footprint_cells():
			_add_rect(host, Rect2(Vector2(cell) * WorldGrid.TILE_PX,
				Vector2.ONE * WorldGrid.TILE_PX), FOOTPRINT_COLOR)
		host.add_child(template)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		template.build(rng)
	var camera := Camera2D.new()
	camera.position = (Vector2(block) + Vector2.ONE * 0.5) * WorldGrid.BLOCK_PX
	camera.zoom = Vector2.ONE / blocks_wide
	host.add_child(camera)
	camera.make_current()
	for _frame in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	var captured := _viewport.get_texture().get_image()
	_collect_engine_errors()
	if captured == null or captured.is_empty():
		_error("视口没有图像数据；请用非 headless 模式运行")
	elif _errors == 0:
		if DirAccess.make_dir_recursive_absolute(output_dir) != OK:
			_error("无法创建截图目录")
		elif captured.save_png(output_dir.path_join(filename)) != OK:
			_error("无法保存 PNG")
		else:
			print("SNAPSHOT_SAVED %s size=%s" % [output_dir.path_join(filename), CAPTURE_SIZE])
	_viewport.queue_free()
	await process_frame
	_collect_engine_errors()
	_finish(1 if _errors > 0 else 0)


func _add_rect(parent: Node2D, rect: Rect2, color: Color) -> void:
	var polygon := Polygon2D.new()
	polygon.polygon = PackedVector2Array([rect.position,
		rect.position + Vector2(rect.size.x, 0), rect.end,
		rect.position + Vector2(0, rect.size.y)])
	polygon.color = color
	polygon.z_index = -5
	parent.add_child(polygon)


func _disable_dev_views(ground: Node) -> void:
	for node_name in ["DevCamera", "WorldInspector", "GroundDecorationDebugger"]:
		var dev := ground.get_node_or_null(NodePath(node_name))
		if dev != null:
			dev.process_mode = Node.PROCESS_MODE_DISABLED
			if dev is CanvasItem:
				dev.hide()
			dev.queue_free()


func _collect_engine_errors() -> void:
	for event in _log.take_events():
		if Support.is_dev_event(event):
			print("DEV_LOG ", Support.event_text(event))
		else:
			_error(Support.event_text(event))


func _error(message: String) -> void:
	_errors += 1
	print("ERROR ", message)


func _finish(code: int) -> void:
	OS.remove_logger(_log)
	quit(code)
