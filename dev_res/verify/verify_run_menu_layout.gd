extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const SlotGuard = preload("res://dev_res/verify/snapshot_slot_guard.gd")
const OUTPUT_DIRECTORY := "res://dev_res/verify/out/run_menu_layout"
const LAYOUT_SLOT := 17009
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
	var menu = world.run_menu
	_check(menu.open_pause(), "open live pause menu")
	for settlement in [false, true]:
		if settlement:
			menu.close()
			actor.status.health = 0.0
			menu._on_died()
			await _settle()
			_check(menu.is_death_screen and menu.is_open and paused, "death opens with captured record and pause")
			_check(menu.death_record.size() == 8, "all existing death record fields preserved")
		for index in DIMENSIONS.size():
			var dimensions: Vector2i = DIMENSIONS[index]
			root.size = dimensions
			menu.layout.safe_area_override = Rect2(100, 30, 2160, 1000) if index == 5 else Rect2()
			await create_timer(0.2).timeout
			await _settle()
			_check(root.size == dimensions, "requested client dimensions " + str(dimensions))
			_check(_layout_errors(menu).is_empty(), str(_layout_errors(menu)))
			for label in [menu.stats_label, menu.stat_names] if settlement else [menu._pause_stats]:
				_check(_label_fits(label), "text fits " + str(label.text))
			_check(menu.resume_button.visible != settlement and menu.save_button.visible != settlement,
				"resume and save visibility follows live or dead state")
			if args.has("--capture") or args.has("--capture-primary"):
				var kind := "settlement" if settlement else "pause"
				var suffix := "safe-area" if index == 5 else "%dx%d" % [dimensions.x, dimensions.y]
				RenderingServer.force_draw()
				var path := output.path_join(kind + "-" + suffix + ".png")
				_check(root.get_texture().get_image().save_png(path) == OK, "save " + path)
				print("RUN_MENU_SCREENSHOT=" + path)
			print("RUN_MENU_LAYOUT settlement=%s window=%s scale=%d" % [settlement, root.size, menu.layout.art_scale])
		if not settlement:
			var position: Vector2 = menu.pause_panel.position
			menu.pause_panel.position.x = -menu.pause_panel.size.x
			_check(_layout_errors(menu).has("panel outside safe area"), "reject offscreen panel counterexample")
			menu.pause_panel.position = position
			var saved_button: Vector2 = menu.save_button.position
			menu.save_button.position = menu.sound_button.position
			_check(_layout_errors(menu).has("buttons overlap"), "reject overlapping buttons counterexample")
			menu.save_button.position = saved_button
			menu.pause_background.scale = Vector2(1.1, 1.1)
			_check(_layout_errors(menu).has("background art dimensions"), "reject fractional art counterexample")
			menu.pause_background.scale = Vector2.ONE
			_check(_layout_errors(menu).is_empty(), "layout recovers after counterexamples")
			await _click(menu.resume_button)
			_check(not menu.is_open and not paused, "real mouse resume releases pause")
			_check(menu.open_pause(), "reopen after mouse resume")
			menu.setup(world, actor)
			_check(menu.is_open and paused, "same actor binding keeps pause")
		else:
			var record: Dictionary = menu.death_record.duplicate(true)
			menu.close()
			_check(menu.is_open and paused and menu.death_record == record, "settlement resists resume and preserves record")
			_check(menu.save_game() == ERR_UNAVAILABLE, "settlement cannot save")
			menu.setup(world, null)
			_check(not menu.is_open and not paused and not menu.overlay.visible, "null binding releases pause and hides overlay")
	_check(_slots.finish() == OK, "temporary slot cleanup")
	_finish()

func _layout_errors(menu: Control) -> PackedStringArray:
	var failures := PackedStringArray()
	var safe := _screen_rect(menu.layout.content).grow(0.01)
	var panel: Control = menu.death_panel if menu.is_death_screen else menu.pause_panel
	if not safe.encloses(_screen_rect(panel)):
		failures.append("panel outside safe area")
	if not safe.encloses(_screen_rect(menu.message_label)):
		failures.append("message outside safe area")
	var art: TextureRect = menu.death_banner if menu.is_death_screen else menu.pause_background
	if not _screen_rect(art).size.is_equal_approx(art.texture.get_size() * menu.layout.art_scale):
		failures.append("background art dimensions")
	var buttons: Array = [menu.home_button] if menu.is_death_screen else [menu.home_button, menu.sound_button, menu.save_button, menu.resume_button]
	var previous: Array[Rect2] = []
	for button in buttons:
		var rect := _screen_rect(button)
		if not safe.encloses(rect):
			failures.append("button outside safe area")
		if not rect.size.is_equal_approx(Vector2(160, 39) * menu.layout.art_scale):
			failures.append("button art dimensions")
		if not rect.position.is_equal_approx(rect.position.round()):
			failures.append("fractional physical origin")
		for earlier in previous:
			if rect.grow(-0.01).intersects(earlier):
				failures.append("buttons overlap")
		previous.append(rect)
		if rect.grow(-0.01).intersects(_screen_rect(menu.message_label)):
			failures.append("message overlaps button")
		if not menu.is_death_screen and rect.grow(-0.01).intersects(_screen_rect(menu._pause_stats)):
			failures.append("pause statistics overlap button")
		var font: Font = button.get_theme_font(&"font")
		if font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size(&"font_size")).x > button.size.x - 20:
			failures.append("button text clipped")
	return failures

func _label_fits(label: Label) -> bool:
	var height := 0.0
	for line in label.get_line_count():
		height += label.get_line_height(line)
	height += (label.get_line_count() - 1) * label.get_theme_constant(&"line_spacing")
	if height > label.size.y + 0.1:
		print("TEXT_METRICS height=%s size=%s lines=%s line_height=%s spacing=%s" % [height, label.size, label.get_line_count(), label.get_line_height(), label.get_theme_constant(&"line_spacing")])
		return false
	var font: Font = label.get_theme_font(&"font")
	for line in label.text.split("\n"):
		if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size(&"font_size")).x > label.size.x + 0.1:
			return false
	return true

func _screen_rect(control: Control) -> Rect2:
	return root.get_screen_transform() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func _settle() -> void:
	for frame in 8:
		await process_frame
	await create_timer(0.05).timeout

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
	print("RUN_MENU_LAYOUT checks=%d errors=%d" % [_checks, _errors])
	quit(0 if _errors == 0 else 1)
