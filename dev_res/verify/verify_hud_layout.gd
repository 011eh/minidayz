extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const SlotGuard = preload("res://dev_res/verify/snapshot_slot_guard.gd")
const OUTPUT_DIRECTORY := "res://dev_res/verify/out/hud_layout"
const DIMENSIONS := [Vector2i(1280, 720), Vector2i(2340, 1080), Vector2i(1024, 768),
	Vector2i(2560, 1080), Vector2i(960, 540), Vector2i(2340, 1080)]
const LAYOUT_SLOT := 17014
var _checks := 0
var _errors := 0
var _slots := SlotGuard.new()
var _log := Support.EngineLog.new()

func _initialize() -> void:
	OS.add_logger(_log)
	_run.call_deferred()
	create_timer(120.0).timeout.connect(func():
		_check(false, "HUD layout timed out")
		_finish())

func _run() -> void:
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--out", "--locale"], ["--capture", "--capture-primary"])
	if args.has("error") or not _slots.begin(self, LAYOUT_SLOT):
		_check(false, str(args.get("error", "temporary slot unavailable")))
		_finish()
		return
	var locale: String = args.get("--locale", "en")
	if locale not in ["en", "zh"]:
		_check(false, "unsupported interface locale")
		_finish()
		return
	TranslationServer.set_locale(locale)
	var output: String = args.get("--out", OUTPUT_DIRECTORY)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.position = Vector2i(-20000, -20000)
	root.get_node("CharacterRoster").bind_stats(null)
	var config = root.get_node("GameConfig")
	config.map_seed = 1
	config.level = 0
	for mode in [config.GameMode.NORMAL, config.GameMode.STALKER]:
		config.game_mode = mode
		var world = load("res://world.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		await world.world_ready
		world.player.set_input_enabled(false)
		world.player.status.process_mode = Node.PROCESS_MODE_DISABLED
		var camera_zoom: Vector2 = world.player.get_node("Camera2D").zoom
		world.time_ui._show_day(7)
		world.time_ui._advance(1.2)
		var clock = root.get_node("TimeSystem")
		var clock_mode: int = clock.process_mode
		clock.process_mode = Node.PROCESS_MODE_DISABLED
		for index in DIMENSIONS.size():
			root.size = DIMENSIONS[index]
			for layout in _layouts(world):
				layout.safe_area_override = Rect2(100, 30, 2160, 1000) if index == 5 else Rect2()
			await _settle()
			_check(root.size == DIMENSIONS[index], "requested HUD client dimensions")
			_check(_layout_errors(world).is_empty(), str(_layout_errors(world)))
			_check(world.player.get_node("Camera2D").zoom == camera_zoom, "HUD resizing preserves world camera zoom")
			_check(world.status_ui.panels.get_child_count() == (5 if mode == config.GameMode.STALKER else 4),
				"mode has the expected four or five status panels")
			if args.has("--capture") or args.has("--capture-primary"):
				RenderingServer.force_draw()
				var kind := "radiation" if mode == config.GameMode.STALKER else "normal"
				var suffix := "safe-area" if index == 5 else "%dx%d" % [root.size.x, root.size.y]
				var path := output.path_join(kind + "-" + suffix + ".png")
				_check(root.get_texture().get_image().save_png(path) == OK, "save HUD screenshot")
				print("HUD_SCREENSHOT=" + path)
		var panels: Control = world.status_ui.panels
		var saved_position := panels.position
		panels.position.x = -panels.size.x
		_check(_layout_errors(world).has("HUD control outside safe area"), "reject offscreen status panels")
		panels.position = saved_position
		var second: Control = panels.get_child(1)
		var second_position := second.position
		second.position = panels.get_child(0).position
		_check(_layout_errors(world).has("status panels overlap"), "reject overlapping status panels")
		second.position = second_position
		panels.scale = Vector2(1.1, 1.1)
		_check(_layout_errors(world).has("status art dimensions"), "reject fractional status art")
		panels.scale = Vector2.ONE
		var navigation: Control = world.hud_navigation.inventory_button
		var navigation_position := navigation.position
		navigation.position = navigation.get_parent().get_global_transform().affine_inverse() * panels.global_position
		_check(not _layout_errors(world).is_empty(), "reject misplaced navigation")
		navigation.position = navigation_position
		clock.process_mode = clock_mode
		world.queue_free()
		await process_frame
		await process_frame
	_finish()

func _layouts(node: Node) -> Array[Control]:
	var result: Array[Control] = []
	if node is InterfaceLayout:
		result.append(node)
	for child in node.get_children():
		result.append_array(_layouts(child))
	return result

func _layout_errors(world: Node) -> PackedStringArray:
	var errors := PackedStringArray()
	var layout: Control = world.status_ui.layout
	var safe := _screen_rect(layout.content)
	var client_safe := Rect2(Vector2.ZERO, Vector2(root.size))
	if layout.safe_area_override.has_area():
		client_safe = client_safe.intersection(layout.safe_area_override)
	var screen_safe := Rect2(root.get_screen_transform().origin + client_safe.position, client_safe.size)
	if not screen_safe.grow(0.01).encloses(safe):
		errors.append("HUD safe container outside display safe area")
	var controls: Array[Control] = [world.status_ui.panels, world.experience_hud.perks_button,
		world.experience_hud.experience_label, world.time_ui.time_label.get_parent(), world.time_ui.day_label,
		world.hud_navigation.inventory_button, world.hud_navigation.notebook_button, world.hud_navigation.pause_button]
	for index in controls.size():
		var rectangle := _screen_rect(controls[index])
		if not safe.grow(0.01).encloses(rectangle):
			errors.append("HUD control outside safe area")
		for earlier in index:
			if rectangle.grow(-0.01).intersects(_screen_rect(controls[earlier])):
				errors.append("HUD groups overlap: " + str(controls[index].name) + "/" + str(controls[earlier].name))
	var panels: Array[Rect2] = []
	for panel in world.status_ui.panels.get_children():
		var rectangle := _screen_rect(panel)
		if not rectangle.size.is_equal_approx(Vector2(60, 20) * layout.art_scale):
			errors.append("status art dimensions")
		for previous in panels:
			if rectangle.grow(-0.01).intersects(previous):
				errors.append("status panels overlap")
		panels.append(rectangle)
	for candidate in _layouts(world):
		if candidate.art_scale != layout.art_scale:
			errors.append("HUD uses inconsistent art scales")
	return errors

func _screen_rect(control: Control) -> Rect2:
	return root.get_screen_transform() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func _settle() -> void:
	for index in 8:
		await process_frame
	await create_timer(0.05).timeout

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		print("FAIL " + message)

func _finish() -> void:
	_slots.finish()
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_check(false, str(event))
	OS.remove_logger(_log)
	print("HUD_LAYOUT checks=%d errors=%d" % [_checks, _errors])
	quit(0 if _errors == 0 else 1)
