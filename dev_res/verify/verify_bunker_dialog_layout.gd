extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const SlotGuard = preload("res://dev_res/verify/snapshot_slot_guard.gd")
const OUTPUT_DIRECTORY := "res://dev_res/verify/out/bunker_dialog_layout"
const LAYOUT_SLOT := 17013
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
	create_timer(120.0).timeout.connect(func():
		_check(false, "layout verification timed out")
		_finish())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.position = Vector2i(-20000, -20000)
	root.get_node("CharacterRoster").bind_stats(null)
	root.get_node("GameConfig").map_seed = 1
	root.get_node("GameConfig").level = 1
	var world = load("res://world.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await world.world_ready
	var actor = world.player
	actor.status.process_mode = Node.PROCESS_MODE_DISABLED
	actor.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
	world.creature_spawner.process_mode = Node.PROCESS_MODE_DISABLED
	for creature in world.creature_spawner.creatures():
		creature.process_mode = Node.PROCESS_MODE_DISABLED
	var entrance: Node2D
	for site in world.event_sites:
		if site.scene_file_path.ends_with("bunker_entrance.tscn"):
			entrance = site
	_check(entrance != null, "generated world has bunker entrance")
	if entrance == null:
		_finish()
		return
	var host = world.bunker_host
	var dialog: Dialog = host.dialog
	var camera: Camera2D = actor.get_node("Camera2D")
	var initial_zoom := camera.zoom
	actor.global_position = entrance.global_position
	await _settle()
	host.request_entry(actor, entrance)
	_check(dialog.visible and paused, "real entry contact opens paused confirmation")
	for leaving in [false, true]:
		for index in DIMENSIONS.size():
			root.size = DIMENSIONS[index]
			var layouts: Array[Node] = world.find_children("*", "Control", true, false)
			for layout in layouts:
				if layout is InterfaceLayout:
					layout.safe_area_override = Rect2(100, 30, 2160, 1000) if index == 5 else Rect2()
			await create_timer(0.2).timeout
			await _settle()
			_check(root.size == DIMENSIONS[index], "requested client dimensions")
			_check(dialog.layout.art_scale == (1 if index == 4 else 2), "shared integer scale")
			_check(_layout_errors(dialog).is_empty(), str(_layout_errors(dialog)))
			_check(dialog.get_node("%Title").text == dialog.tr("Leave bunker?" if leaving else "Enter bunker?"), "confirmation title")
			_check(dialog.get_node("%ButtonLabel").text == dialog.tr("Leave" if leaving else "Enter"), "confirmation action")
			_check(dialog.get_node("%Button").has_focus(), "default action focused")
			_check(paused and not actor.locks.allows(ControlLocks.ALL), "resize preserves modal pause and lock")
			_check(camera.zoom == initial_zoom, "resize preserves world camera zoom")
			if args.has("--capture") or (args.has("--capture-primary") and not leaving):
				_capture(output, "leave" if leaving else "enter", index)
		if not leaving:
			_counterexamples(dialog)
			await _click(dialog.get_node("%Button"))
			await _transition(host)
			_check(world.world_state.in_bunker and not paused, "real mouse confirmation enters bunker")
			if not world.world_state.in_bunker:
				_finish()
				return
			actor.global_position = host.bunker.get_node("Exit").global_position
			await _settle()
			host.request_exit(actor)
			_check(dialog.visible and paused, "real exit contact opens paused confirmation")
	var cancel_event := InputEventAction.new()
	cancel_event.action = &"ui_cancel"
	cancel_event.pressed = true
	root.push_input(cancel_event, true)
	await _settle()
	_check(not dialog.visible and not paused and actor.locks.allows(ControlLocks.ALL), "cancel input releases pause and lock")
	host.request_exit(actor)
	await _click(dialog.get_node("%Button"))
	await _transition(host)
	_check(not world.world_state.in_bunker and not paused and actor.locks.allows(ControlLocks.ALL), "real mouse exit restores surface and controls")
	_check(_slots.finish() == OK, "temporary slot cleanup")
	_finish()

func _counterexamples(dialog: Dialog) -> void:
	var position := dialog.background.position
	dialog.background.position.x = -dialog.background.size.x
	_check(_layout_errors(dialog).has("panel outside safe area"), "reject offscreen panel")
	dialog.background.position = position + Vector2(10, 0)
	_check(_layout_errors(dialog).has("panel is not centered"), "reject displaced panel")
	dialog.background.position = position
	var button: Button = dialog.get_node("%Button")
	var button_position := button.position
	button.position = dialog.get_node("%Title").position
	_check(_layout_errors(dialog).has("title overlaps action"), "reject title action overlap")
	button.position = button_position
	dialog.background.scale = Vector2(1.1, 1.1)
	_check(_layout_errors(dialog).has("noninteger panel art"), "reject fractional panel art")
	dialog.background.scale = Vector2.ONE
	_check(_layout_errors(dialog).is_empty(), "valid layout restored after counterexamples")

func _layout_errors(dialog: Dialog) -> PackedStringArray:
	var failures := PackedStringArray()
	var safe := _screen_rect(dialog.layout.content)
	var panel := _screen_rect(dialog.background)
	var title: Label = dialog.get_node("%Title")
	var button: Button = dialog.get_node("%Button")
	var label: Label = dialog.get_node("%ButtonLabel")
	if not safe.grow(0.01).encloses(panel):
		failures.append("panel outside safe area")
	if (safe.get_center() - panel.get_center()).abs().x > dialog.layout.art_scale or (safe.get_center() - panel.get_center()).abs().y > dialog.layout.art_scale:
		failures.append("panel is not centered")
	if not panel.size.is_equal_approx(Vector2(203, 221) * dialog.layout.art_scale):
		failures.append("noninteger panel art")
	if not panel.position.is_equal_approx(panel.position.round()):
		failures.append("fractional physical origin")
	for control in [title, button, label]:
		if not panel.grow(0.01).encloses(_screen_rect(control)):
			failures.append("component outside panel")
	for text_label in [title, label]:
		var font: Font = text_label.get_theme_font(&"font")
		if font.get_string_size(text_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_label.get_theme_font_size(&"font_size")).x > text_label.size.x + 0.01:
			failures.append("text clipped")
		if text_label.get_line_height() > text_label.size.y + 0.01:
			failures.append("text height clipped")
	if _screen_rect(title).grow(-0.01).intersects(_screen_rect(button)):
		failures.append("title overlaps action")
	if not _screen_rect(button).size.is_equal_approx(Vector2(160, 39) * dialog.layout.art_scale):
		failures.append("noninteger button art")
	return failures

func _screen_rect(control: Control) -> Rect2:
	return root.get_screen_transform() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func _capture(output: String, kind: String, index: int) -> void:
	var suffix := "safe-area" if index == 5 else "%dx%d" % [root.size.x, root.size.y]
	RenderingServer.force_draw()
	var path := output.path_join(kind + "-" + suffix + ".png")
	_check(root.get_texture().get_image().save_png(path) == OK, "save " + path)
	print("BUNKER_DIALOG_SCREENSHOT=" + path)

func _settle() -> void:
	for frame in 8:
		await process_frame
	await create_timer(0.05).timeout

func _transition(host: Node) -> void:
	for frame in 240:
		if not host.transitioning:
			return
		await process_frame
	_check(false, "bunker transition timed out")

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
	print("BUNKER_DIALOG_LAYOUT checks=%d errors=%d" % [_checks, _errors])
	quit(0 if _errors == 0 else 1)
