extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const SlotGuard = preload("res://dev_res/verify/snapshot_slot_guard.gd")
const OUTPUT_DIRECTORY := "res://dev_res/verify/out/notebook_layout"
const LAYOUT_SLOT := 17010
const DIMENSIONS := [Vector2i(1280, 720), Vector2i(2340, 1080), Vector2i(1024, 768),
	Vector2i(2560, 1080), Vector2i(960, 540), Vector2i(2340, 1080)]

var _checks := 0
var _errors := 0
var _log := Support.EngineLog.new()
var _slots := SlotGuard.new()

func _initialize() -> void:
	OS.add_logger(_log)
	_run.call_deferred()

func _finalize() -> void:
	_slots.finish()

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
	root.get_node("GameConfig").map_seed = 1
	root.get_node("GameConfig").level = 0
	var world = load("res://world.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await world.world_ready
	var actor = world.player
	actor.status.process_mode = Node.PROCESS_MODE_DISABLED
	actor.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
	var notebook = world.minimap
	notebook.toggle()
	_check(notebook.is_open and not actor.locks.allows(ControlLocks.MOVE), "notebook opens through existing entry point")
	for index in DIMENSIONS.size():
		root.size = DIMENSIONS[index]
		notebook.layout.safe_area_override = Rect2(100, 30, 2160, 1000) if index == 5 else Rect2()
		await create_timer(0.2).timeout
		await _settle()
		_check(root.size == DIMENSIONS[index], "requested window dimensions")
		for tab in [3, 1, 2, 0]:
			await _click(notebook.tab_buttons[tab])
			_check(notebook.selected_tab == tab and notebook.is_open, "real mouse selects tab " + str(tab))
			_check(_layout_errors(notebook).is_empty(), str(_layout_errors(notebook)))
			_check(notebook.canvas.size == Vector2(320, 320) and notebook.frames.size() == 256, "map coordinates and full grid preserved")
			_check(notebook.map_scroll.visible == (tab == 3), "map visibility follows selected tab")
			if tab == 3:
				await _check_map_input(notebook)
				notebook._center_map()
				await _settle()
			if tab == 0:
				_check(notebook.page_text.text.is_empty(), "task content remains empty")
			if args.has("--capture") or (args.has("--capture-primary") and tab == 3):
				var suffix := "safe-area" if index == 5 else "%dx%d" % [root.size.x, root.size.y]
				var kind: String = ["tasks", "guides", "crafting", "map"][tab]
				RenderingServer.force_draw()
				var path := output.path_join(kind + "-" + suffix + ".png")
				_check(root.get_texture().get_image().save_png(path) == OK, "save screenshot " + path)
				print("NOTEBOOK_SCREENSHOT=" + path)
		for tab in [1, 2]:
			notebook.select_tab(tab)
			var count: int = notebook._page_count()
			for page in count:
				notebook._turn_page(1 if page > 0 else 0)
				await _settle()
				_check(_text_fits(notebook.page_title) and _text_fits(notebook.page_text), "page text fits tab=%d page=%d" % [tab, page])
				_check(_layout_errors(notebook).is_empty(), "page layout fits tab=%d page=%d" % [tab, page])
			_check(not notebook.next_button.visible, "last page has no next action")
			for page in count:
				notebook._turn_page(-1)
			_check(notebook.page_index == 0 and not notebook.previous_button.visible, "previous page clamps at start")
		print("NOTEBOOK_LAYOUT window=%s scale=%d" % [root.size, notebook.layout.art_scale])
	notebook.select_tab(1)
	await _settle()
	var position: Vector2 = notebook.paper.position
	notebook.paper.position.x = -500
	_check(_layout_errors(notebook).has("paper outside safe area"), "reject offscreen paper counterexample")
	notebook.paper.position = position
	var close_position: Vector2 = notebook.close_button.position
	notebook.close_button.position = notebook.page_text.position
	_check(_layout_errors(notebook).has("close overlaps content"), "reject overlapping close counterexample")
	notebook.close_button.position = close_position
	var title_size: Vector2 = notebook.page_title.size
	notebook.page_title.size.x += 12
	_check(_layout_errors(notebook).has("close overlaps title"), "reject overlapping title counterexample")
	notebook.page_title.size = title_size
	notebook.paper.scale = Vector2(1.1, 1.1)
	_check(_layout_errors(notebook).has("paper art dimensions"), "reject fractional art counterexample")
	notebook.paper.scale = Vector2.ONE
	_check(_layout_errors(notebook).is_empty(), "layout recovers after counterexamples")
	var frames: PackedInt32Array = notebook.frames.duplicate()
	await _click(notebook.next_button)
	_check(notebook.page_index == 1, "real mouse turns guide page")
	await _click(notebook.previous_button)
	_check(notebook.page_index == 0, "real mouse returns to first page")
	await _click(notebook.close_button)
	_check(not notebook.is_open and actor.locks.allows(ControlLocks.ALL), "real mouse close releases existing locks")
	_check(notebook.frames == frames, "read-only pages preserve map data")
	_check(_slots.finish() == OK, "temporary slot cleanup")
	_finish()

func _layout_errors(notebook: Control) -> PackedStringArray:
	var failures := PackedStringArray()
	var safe := _screen_rect(notebook.layout.content).grow(0.01)
	if not safe.encloses(_screen_rect(notebook.paper)):
		failures.append("paper outside safe area")
	if not _screen_rect(notebook.paper).size.is_equal_approx(Vector2(202, 246) * notebook.layout.art_scale):
		failures.append("paper art dimensions")
	var controls: Array[Control] = []
	controls.assign(notebook.tab_buttons)
	controls.append(notebook.close_button)
	if notebook.previous_button.visible:
		controls.append(notebook.previous_button)
	if notebook.next_button.visible:
		controls.append(notebook.next_button)
	var rects: Array[Rect2] = []
	for control in controls:
		var rect := _screen_rect(control)
		if not safe.encloses(rect):
			failures.append("control outside safe area")
		if not rect.position.is_equal_approx(rect.position.round()):
			failures.append("fractional physical origin")
		for earlier in rects:
			if rect.grow(-0.01).intersects(earlier):
				failures.append("buttons overlap")
		rects.append(rect)
	var content: Control = notebook.map_scroll if notebook.selected_tab == 3 else notebook.page_text
	if _screen_rect(notebook.close_button).grow(-0.01).intersects(_screen_rect(content)):
		failures.append("close overlaps content")
	if _screen_rect(notebook.close_button).grow(-0.01).intersects(_screen_rect(notebook.page_title)):
		failures.append("close overlaps title")
	if not _screen_rect(notebook.paper).grow(0.01).encloses(_screen_rect(content)):
		failures.append("content outside paper")
	return failures

func _check_map_input(notebook: Control) -> void:
	var scroll: ScrollContainer = notebook.map_scroll
	var horizontal := scroll.get_h_scroll_bar()
	var vertical := scroll.get_v_scroll_bar()
	_check(horizontal.get_theme_stylebox(&"grabber") is StyleBoxTexture
		and vertical.get_theme_stylebox(&"grabber") is StyleBoxTexture, "map scrollbars use project textures")
	_check(_screen_rect(scroll).grow(0.01).encloses(_screen_rect(horizontal))
		and _screen_rect(scroll).grow(0.01).encloses(_screen_rect(vertical)), "scrollbars stay inside map viewport")
	scroll.scroll_vertical = 0
	scroll.scroll_horizontal = 0
	await _settle()
	await _wheel(scroll, MOUSE_BUTTON_WHEEL_DOWN)
	_check(scroll.scroll_vertical > 0, "real mouse wheel scrolls map down")
	await _wheel(scroll, MOUSE_BUTTON_WHEEL_UP)
	_check(scroll.scroll_vertical == 0, "real mouse wheel scrolls map back to top")
	await _drag(horizontal, Vector2(horizontal.size.x * 0.2, horizontal.size.y / 2),
		Vector2(horizontal.size.x * 0.7, horizontal.size.y / 2))
	_check(scroll.scroll_horizontal > 0, "real mouse drag scrolls map horizontally")
	_check(notebook.is_open and notebook.selected_tab == 3, "map input keeps notebook open")

func _wheel(control: Control, button: MouseButton) -> void:
	var point := control.get_global_transform_with_canvas() * (control.size / 2)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = button
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await _settle()

func _drag(control: Control, from: Vector2, to: Vector2) -> void:
	var start := control.get_global_transform_with_canvas() * from
	var end := control.get_global_transform_with_canvas() * to
	var motion := InputEventMouseMotion.new()
	motion.position = start
	motion.global_position = start
	root.push_input(motion, true)
	var button := InputEventMouseButton.new()
	button.position = start
	button.global_position = start
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = true
	root.push_input(button, true)
	await process_frame
	motion = InputEventMouseMotion.new()
	motion.position = end
	motion.global_position = end
	motion.relative = end - start
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	await process_frame
	button = InputEventMouseButton.new()
	button.position = end
	button.global_position = end
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = false
	root.push_input(button, true)
	await _settle()

func _text_fits(label: Label) -> bool:
	var height := 0.0
	for line in label.get_line_count():
		height += label.get_line_height(line)
	height += (label.get_line_count() - 1) * label.get_theme_constant(&"line_spacing")
	return height <= label.size.y + 0.1

func _screen_rect(control: Control) -> Rect2:
	return root.get_screen_transform() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func _settle() -> void:
	for frame in 4:
		await process_frame

func _click(control: Control) -> void:
	var point := control.get_global_transform_with_canvas() * (control.size / 2)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await _settle()

func _check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_errors += 1
		print("ERROR " + message)

func _finish() -> void:
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			_errors += 1
			print("ERROR ENGINE " + event.message)
	OS.remove_logger(_log)
	print("NOTEBOOK_LAYOUT checks=%d errors=%d" % [_checks, _errors])
	quit(0 if _errors == 0 else 1)
