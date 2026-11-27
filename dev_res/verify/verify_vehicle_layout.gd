extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const SlotGuard = preload("res://dev_res/verify/snapshot_slot_guard.gd")
const OUTPUT_DIRECTORY := "res://dev_res/verify/out/vehicle_layout"
const LAYOUT_SLOT := 17012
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
	world.creature_spawner.process_mode = Node.PROCESS_MODE_DISABLED
	for creature in world.creature_spawner.creatures():
		creature.process_mode = Node.PROCESS_MODE_DISABLED
	var car = world.vehicle_spawner.vehicles()[0]
	car.set_physics_process(false)
	actor.global_position = car.global_position
	_check(car.enter(actor), "existing entry binds driver")
	var hud = world.vehicle_hud
	var camera: Camera2D = actor.get_node("Camera2D")
	var initial_zoom := camera.zoom
	var layouts: Array[Node] = world.get_node("UI").find_children("Layout", "Control", true, false)
	for index in DIMENSIONS.size():
		root.size = DIMENSIONS[index]
		for layout in layouts:
			if layout is InterfaceLayout:
				layout.safe_area_override = Rect2(100, 30, 2160, 1000) if index == 5 else Rect2()
		await create_timer(0.2).timeout
		await _settle()
		_check(root.size == DIMENSIONS[index], "requested window dimensions")
		_check(hud.layout.art_scale == (1 if index == 4 else 2), "central art scale")
		_check(_layout_errors(hud, world.experience_hud).is_empty(), str(_layout_errors(hud, world.experience_hud)))
		car.repair(car.resource.max_health)
		car._set_fuel(car.resource.max_fuel)
		await _settle()
		_check(hud.visible and hud.vehicle == car, "current driver displays gauge")
		_check(hud.health_bar.value == car.resource.max_health and hud.fuel_bar.value == car.resource.max_fuel, "full bars use type maxima")
		_check(not hud.health_warning.visible and not hud.fuel_warning.visible, "healthy full vehicle clears both icons")
		if args.has("--capture") or args.has("--capture-primary"):
			_capture(output, "full", index)
		car.take_damage(DamageInfo.new(car.resource.max_health * 0.8, DamageInfo.Source.BULLET))
		car._set_fuel(car.resource.max_fuel * 0.1)
		await _settle()
		_check(hud.health_warning.visible and hud.fuel_warning.visible, "damaged and low fuel icons coexist")
		_check(hud.health_bar.value == car.health and hud.fuel_bar.value == car.fuel, "partial bars track current values")
		_check(hud.fuel_warning.tooltip_text == hud.tr("Low fuel"), "nonzero fuel warning semantics")
		_check(_layout_errors(hud, world.experience_hud).is_empty(), str(_layout_errors(hud, world.experience_hud)))
		if args.has("--capture"):
			_capture(output, "warnings", index)
		car._set_fuel(0.0)
		_check(hud.fuel_warning.visible and hud.fuel_warning.tooltip_text == hud.tr("No fuel") and hud.fuel_bar.value == 0.0, "empty tank keeps icon and clears fill")
		_check(camera.zoom == initial_zoom, "UI resize preserves camera zoom")
	var position: Vector2 = hud.gauge.position
	hud.gauge.position.x = -1000
	_check(_layout_errors(hud, world.experience_hud).has("gauge outside safe area"), "reject offscreen gauge counterexample")
	hud.gauge.position = position
	var fuel_position: Vector2 = hud.fuel_bar.position
	hud.fuel_bar.position = hud.health_bar.position
	_check(_layout_errors(hud, world.experience_hud).has("bars overlap"), "reject overlapping bars counterexample")
	hud.fuel_bar.position = fuel_position
	hud.gauge.scale = Vector2(1.1, 1.1)
	_check(_layout_errors(hud, world.experience_hud).has("noninteger gauge art"), "reject fractional art counterexample")
	hud.gauge.scale = Vector2.ONE
	hud.gauge.position = Vector2(3, 2)
	_check(_layout_errors(hud, world.experience_hud).has("gauge overlaps portrait"), "reject portrait overlap counterexample")
	hud.gauge.position = position
	_check(_layout_errors(hud, world.experience_hud).is_empty(), "layout recovers after counterexamples")
	_check(car.exit() and not hud.visible and hud.fuel_bar.value == 0.0, "existing exit clears and hides gauge")
	_check(actor.locks.allows(ControlLocks.ALL), "gauge introduces no control lock")
	_check(_slots.finish() == OK, "temporary slot cleanup")
	_finish()

func _capture(output: String, kind: String, index: int) -> void:
	var suffix := "safe-area" if index == 5 else "%dx%d" % [root.size.x, root.size.y]
	RenderingServer.force_draw()
	var path := output.path_join(kind + "-" + suffix + ".png")
	_check(root.get_texture().get_image().save_png(path) == OK, "save screenshot " + path)
	print("VEHICLE_SCREENSHOT=" + path)

func _layout_errors(hud: Control, portrait: Control) -> PackedStringArray:
	var failures := PackedStringArray()
	var safe := _screen_rect(hud.layout.content).grow(0.01)
	var gauge := _screen_rect(hud.gauge)
	if not safe.encloses(gauge):
		failures.append("gauge outside safe area")
	if not gauge.size.is_equal_approx(Vector2(39, 53) * hud.layout.art_scale):
		failures.append("noninteger gauge art")
	if not gauge.position.is_equal_approx(gauge.position.round()):
		failures.append("fractional physical origin")
	for control in [hud.health_bar, hud.fuel_bar, hud.health_warning, hud.fuel_warning]:
		if not gauge.grow(0.01).encloses(_screen_rect(control)):
			failures.append("component outside gauge")
		if control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			failures.append("gauge consumes mouse input")
	for bar in [hud.health_bar, hud.fuel_bar]:
		if not _screen_rect(bar).size.is_equal_approx(Vector2(5, 35) * hud.layout.art_scale):
			failures.append("noninteger bar art")
		if bar.fill_mode != TextureProgressBar.FILL_BOTTOM_TO_TOP:
			failures.append("wrong fill direction")
	for icon in [hud.health_warning, hud.fuel_warning]:
		if not _screen_rect(icon).size.is_equal_approx(Vector2(11, 11) * hud.layout.art_scale):
			failures.append("noninteger warning art")
	if _screen_rect(hud.health_bar).grow(-0.01).intersects(_screen_rect(hud.fuel_bar)):
		failures.append("bars overlap")
	for control in [portrait.perks_button, portrait.experience_label, portrait.notification_icon]:
		if gauge.grow(-0.01).intersects(_screen_rect(control)):
			failures.append("gauge overlaps portrait")
	if _screen_rect(hud.health_warning).grow(-0.01).intersects(_screen_rect(hud.fuel_warning)):
		failures.append("warnings overlap")
	return failures

func _screen_rect(control: Control) -> Rect2:
	return root.get_screen_transform() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func _settle() -> void:
	for frame in 4:
		await process_frame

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
	print("VEHICLE_LAYOUT checks=%d errors=%d" % [_checks, _errors])
	quit(0 if _errors == 0 else 1)
