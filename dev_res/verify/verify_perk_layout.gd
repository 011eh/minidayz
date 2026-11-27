extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const SlotGuard = preload("res://dev_res/verify/snapshot_slot_guard.gd")
const OUTPUT_DIRECTORY := "res://dev_res/verify/out/perk_layout"
const LAYOUT_SLOT := 17011
const DIMENSIONS := [Vector2i(1280, 720), Vector2i(2340, 1080), Vector2i(1024, 768),
	Vector2i(2560, 1080), Vector2i(960, 540), Vector2i(2340, 1080)]
const EXPECTED_ORDER := [&"metabolism", &"spotter", &"runner", &"header", &"meleedef", &"meleeatk", &"trunkster", &"agronom", &"sweethome", &"snowborn", &"hamster", &"regen", &"farmer", &"camel", &"hunter", &"eye"]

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
	var panel = world.perk_panel
	world.experience_hud.perks_button.pressed.emit()
	_check(panel.is_open and not actor.locks.allows(ControlLocks.MOVE | ControlLocks.COMBAT), "existing perk entry acquires movement and combat locks")
	_check(panel.grid.columns == 8 and panel.buttons.keys() == EXPECTED_ORDER, "original two rows and eight columns in named order")
	var before: Dictionary = actor.progression.to_dict().duplicate(true)
	for index in DIMENSIONS.size():
		root.size = DIMENSIONS[index]
		panel.layout.safe_area_override = Rect2(100, 30, 2160, 1000) if index == 5 else Rect2()
		await create_timer(0.2).timeout
		await _settle()
		_check(root.size == DIMENSIONS[index], "requested window dimensions")
		var motion := InputEventMouseMotion.new()
		motion.position = Vector2.ONE
		motion.global_position = Vector2.ONE
		root.push_input(motion, true)
		panel.grid_scroll.scroll_horizontal = 0
		panel.select_perk(&"metabolism")
		await _settle()
		_check(panel.buttons[panel.selected].has_focus(), "programmatic selection focuses current icon")
		_check(_layout_errors(panel).is_empty(), str(_layout_errors(panel)))
		if args.has("--capture") or args.has("--capture-primary"):
			_capture(output, "first", index)
		var bar: HScrollBar = panel.grid_scroll.get_h_scroll_bar()
		if bar.visible:
			await _drag(bar, Vector2(bar.size.x * 0.1, bar.size.y / 2), Vector2(bar.size.x * 0.9, bar.size.y / 2))
			_check(panel.grid_scroll.scroll_horizontal > 0, "real mouse drags icon scrollbar")
		for id in EXPECTED_ORDER:
			var button: Button = panel.buttons[id]
			panel.grid_scroll.ensure_control_visible(button)
			await _settle()
			await _click(button)
			_check(panel.selected == id, "real mouse selects " + String(id))
			_check(button.has_focus(), "selected icon owns keyboard focus " + String(id))
			_check(_text_fits(panel.description_label) and _text_fits(panel.detail_title), "selected text fits " + String(id))
			_check(panel.grid_scroll.get_global_rect().grow(0.01).encloses(button.get_global_rect()), "selected icon reachable " + String(id) + " viewport=" + str(panel.grid_scroll.get_global_rect()) + " icon=" + str(button.get_global_rect()))
		_check(_layout_errors(panel).is_empty(), str(_layout_errors(panel)))
		if args.has("--capture"):
			_capture(output, "last", index)
	_check(actor.progression.to_dict() == before, "selection and scrolling preserve progression data")
	var position: Vector2 = panel.window.position
	panel.window.position.x = -1000
	_check(_layout_errors(panel).has("window outside safe area"), "reject offscreen window counterexample")
	panel.window.position = position
	var close_position: Vector2 = panel.close_button.position
	panel.close_button.position = panel.buy_button.position
	_check(_layout_errors(panel).has("controls overlap"), "reject overlapping controls counterexample")
	panel.close_button.position = close_position
	panel.window.scale = Vector2(1.1, 1.1)
	_check(_layout_errors(panel).has("noninteger icon art"), "reject fractional art counterexample")
	panel.window.scale = Vector2.ONE
	_check(_layout_errors(panel).is_empty(), "layout recovers after counterexamples")
	panel.select_perk(&"metabolism")
	_check(panel.buy_button.disabled, "unaffordable purchase disabled")
	actor.progression.add_xp(184)
	await _settle()
	_check(not panel.buy_button.disabled, "existing threshold enables purchase")
	await _click(panel.buy_button)
	_check(actor.progression.has_perk(&"metabolism") and panel.buy_button.disabled, "real mouse learns once through existing purchase entry")
	_check(actor.progression.experience == 200, "purchase preserves cumulative score")
	await _click(panel.close_button)
	_check(not panel.is_open and actor.locks.allows(ControlLocks.ALL), "real mouse closes and releases existing locks")
	panel.select_perk(&"eye")
	_check(not panel.buttons[panel.selected].has_focus(), "hidden selection preserves external focus")
	_check(_slots.finish() == OK, "temporary slot cleanup")
	_finish()

func _capture(output: String, kind: String, index: int) -> void:
	var suffix := "safe-area" if index == 5 else "%dx%d" % [root.size.x, root.size.y]
	RenderingServer.force_draw()
	var path := output.path_join(kind + "-" + suffix + ".png")
	_check(root.get_texture().get_image().save_png(path) == OK, "save screenshot " + path)
	print("PERK_SCREENSHOT=" + path)

func _layout_errors(panel: Control) -> PackedStringArray:
	var failures := PackedStringArray()
	var safe := _screen_rect(panel.layout.content).grow(0.01)
	if not safe.encloses(_screen_rect(panel.window)):
		failures.append("window outside safe area")
	var controls: Array[Control] = [panel.close_button, panel.buy_button, panel.grid_scroll,
		panel.experience_label, panel.detail_title, panel.description_label, panel.cost_label]
	var rects: Array[Rect2] = []
	for control in controls:
		var rect := _screen_rect(control)
		if not safe.encloses(rect):
			failures.append("control outside safe area")
		for earlier in rects:
			if rect.grow(-0.01).intersects(earlier):
				failures.append("controls overlap")
		rects.append(rect)
	for button in panel.buttons.values():
		var rect := _screen_rect(button)
		if not rect.size.is_equal_approx(Vector2(95, 95) * panel.layout.art_scale):
			failures.append("noninteger icon art")
		if not rect.position.is_equal_approx(rect.position.round()):
			failures.append("fractional physical origin")
	var center := _screen_rect(panel.window).get_center()
	if center.distance_to(_screen_rect(panel.layout.content).get_center()) > panel.layout.art_scale:
		failures.append("window off center")
	return failures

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
	print("PERK_LAYOUT checks=%d errors=%d" % [_checks, _errors])
	quit(0 if _errors == 0 else 1)
