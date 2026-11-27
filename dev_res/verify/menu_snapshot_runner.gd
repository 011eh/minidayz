extends Node

const OUTPUT := "res://dev_res/verify/out/menu/"
const SLOT := 17007
var _output := OUTPUT
var _expected := OUTPUT + "saved_run_expected.json"
const MAX_PLAY_FRAMES_PER_SECOND := 120
var _failed := false
var _pause_when_bound := false

func run(args: Dictionary) -> int:
	_output = str(args.get("--out", OUTPUT)).trim_suffix("/") + "/"
	_expected = _output + "saved_run_expected.json"
	if DisplayServer.get_name() == "headless":
		_check(false, "screenshots require a rendering display")
		return 1
	var operation: String = args.get("--operation", "capture")
	var duration_text: String = args.get("--play-seconds", "180")
	if operation not in ["capture", "create", "restore", "diagnose"] or not duration_text.is_valid_int() \
			or duration_text.to_int() < 0 or duration_text.to_int() > 180:
		_check(false, "invalid menu capture operation or play duration")
		return 1
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_output))
	_check(CharacterRoster._profile_path != CharacterUnlocks.PROFILE_PATH,
		"menu screenshots use an isolated account file")
	if _failed:
		return 1
	get_tree().root.mode = Window.MODE_WINDOWED
	get_tree().root.size = Vector2i(1280, 672)
	var menu := load("res://gui/main_menu.tscn").instantiate() as MainMenu
	menu.slot = SLOT
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	SaveSystem.world_changed.connect(_on_world_changed)
	await _frames(3)
	match operation:
		"capture": await _capture(menu)
		"create": await _create(menu, duration_text.to_int())
		"restore": await _restore(menu)
		"diagnose":
			var expected := JsonStore.read_record(_expected)
			_check(expected.error == OK and JsonStore.write_record(SaveSystem.slot_path(SLOT), expected.data) == OK,
				"recreate the isolated diagnostic slot from the recorded quit snapshot")
			await _restore(menu)
	SaveSystem.world_changed.disconnect(_on_world_changed)
	print("MENU_CAPTURE operation=%s RESULT=%s" % [operation, "FAIL" if _failed else "PASS"])
	return int(_failed)

func _check(value: bool, message: String) -> void:
	if not value:
		_failed = true
		print("ERROR " + message)

func _frames(count: int) -> void:
	for frame in count:
		await get_tree().process_frame

func _snapshot(name: String) -> void:
	print("SCREENSHOT_REQUEST=" + name)
	await _frames(3)
	# Hidden Windows processes can stop automatic redraws while the paused world is static.
	RenderingServer.force_draw()
	var bitmap := get_viewport().get_texture().get_image()
	_check(bitmap.save_png(_output + name + ".png") == OK, "save screenshot " + name)
	print("SCREENSHOT=" + _output + name + ".png")

func _on_world_changed(world: GameWorld) -> void:
	if _pause_when_bound and WorldActionContext.is_live(world):
		_check(world.run_menu.open_pause(), "pause immediately after completed world assembly")

func _start(menu: MainMenu) -> GameWorld:
	SaveSystem.delete_slot(SLOT)
	menu.show_new_game()
	menu.seed_input.text = "1"
	menu.difficulty_choice.select(GameConfig.Difficulty.NOVICE)
	menu.start_button.pressed.emit()
	return await _world()

func _world() -> GameWorld:
	for frame in 600:
		var world := get_tree().current_scene as GameWorld
		if WorldActionContext.is_live(world) and world.is_world_ready and not SaveSystem._busy:
			return world
		await get_tree().process_frame
	var scene := get_tree().current_scene
	var world := scene as GameWorld
	print("MENU_LOAD_DIAGNOSTIC scene=%s busy=%s message=%s prepared=%s failed=%s startup_error=%s" % [
		scene.scene_file_path if is_instance_valid(scene) else "", SaveSystem._busy, SaveSystem.last_message,
		world.is_world_prepared if is_instance_valid(world) else false,
		world.restore_failed if is_instance_valid(world) else false,
		world.startup_error if is_instance_valid(world) else ""])
	_check(false, "menu starts or continues a ready world")
	return null

func _capture(menu: MainMenu) -> void:
	SaveSystem.delete_slot(SLOT)
	menu.refresh_continue()
	await _snapshot("main_menu")
	menu.show_new_game()
	menu.seed_input.text = "1"
	await _snapshot("new_game")
	menu.show_character_details()
	var browser = menu.character_browser
	if browser == null or browser is OptionButton:
		_check(false, "character browser uses an independent panel")
		return
	browser.select(CharacterUnlocks.Character.DOC - CharacterProfile.WHITE_ID)
	await _frames(3)
	_check(browser.is_open and get_viewport().get_visible_rect().encloses(browser.get_panel_rect()),
		"initial character browser panel fits the capture viewport")
	for id in range(CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID + 1):
		browser.select(id - CharacterProfile.WHITE_ID)
		await _frames(3)
		_check(get_viewport().get_visible_rect().encloses(browser.get_panel_rect()),
			"each character browser panel fits the capture viewport")
		_check(browser.preview_frame.texture != null and browser.preview.texture != null,
			"each character screenshot includes the selection frame and skin preview")
		_check(browser.description_label.get_line_count() * browser.description_label.get_line_height() <= browser.description_label.size.y + 1.0,
			"each character requirement fits its rendered label")
		_check(browser.get_panel_rect().encloses(browser.back_button.get_global_rect()),
			"each character browser keeps its Back button visible")
	browser.select(CharacterUnlocks.Character.DOC - CharacterProfile.WHITE_ID)
	await _frames(3)
	var bandage_requirement := CharacterRoster.requirement_message(CharacterUnlocks.Character.DOC).translated()
	_check(browser.is_open and browser.description_label.text.contains(bandage_requirement),
		"character information shows the concrete bandage requirement")
	_check(get_viewport().get_visible_rect().encloses(browser.get_panel_rect()),
		"character browser fits the capture height")
	_check(browser.get_panel_rect().encloses(browser.back_button.get_global_rect()),
		"character browser keeps its close button visible")
	await _snapshot("character_unlocks")
	browser.close()
	_pause_when_bound = true
	var world := await _start(menu)
	if world == null:
		return
	await _snapshot("pause_menu")
	world.run_menu.close()
	world.player.status.take_damage(DamageInfo.new(1000.0))
	await _frames(2)
	_check(world.run_menu.is_death_screen, "normal death opens settlement")
	await _snapshot("death_summary")
	await SaveSystem._release_scene()
	get_tree().paused = false
	SaveSystem.delete_slot(SLOT)

func _create(menu: MainMenu, seconds: int) -> void:
	_pause_when_bound = false
	var world := await _start(menu)
	if world == null:
		return
	var fixture: Node = load("res://dev_res/verify/gameplay_save.gd").new()
	_check(world.player.inventory.replace_data(fixture._nested_inventory()), "display recursive equipment with loaded ammunition and partial portions")
	fixture.free()
	if seconds > 0:
		Input.action_press(&"move_down")
		await get_tree().create_timer(0.5).timeout
		Input.action_release(&"move_down")
		for frame in seconds * MAX_PLAY_FRAMES_PER_SECOND:
			if world.player.status.health <= 0.0 or TimeSystem.survival_seconds >= float(seconds):
				break
			await get_tree().physics_frame
	print("MENU_PLAY_SIMULATION requested_seconds=%d actual_seconds=%s health=%s" % [
		seconds, TimeSystem.survival_seconds, world.player.status.health])
	_check(world.player.status.health > 0.0 and TimeSystem.survival_seconds >= float(seconds), "live run advances the requested real play duration")
	_check(world.run_menu.open_pause(), "freeze the live run before save and visual comparison")
	_check(SaveSystem.save_slot(SLOT) == OK, "manual save before quitting")
	var result := SaveSystem.inspect_slot(SLOT)
	var expected_file := FileAccess.open(_expected, FileAccess.WRITE)
	_check(result.error == OK and expected_file != null, "record complete independent process expectation")
	if expected_file != null:
		_check(expected_file.store_buffer(FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT))), "preserve the exact prior-process slot bytes")
		expected_file.flush()
		expected_file.close()
	world.run_menu.overlay.hide()
	await _snapshot("world_before_quit")
	world.inventory_ui.show()
	await _snapshot("inventory_before_quit")
	world.inventory_ui.hide()
	_check(SaveSystem.quit_game() == OK, "quit saves the living paused world through the production entry")

func _restore(menu: MainMenu) -> void:
	var expected := JsonStore.read_record(_expected)
	_check(expected.error == OK and SaveSystem.has_slot(SLOT), "separate process finds the prior live save")
	if expected.error != OK or not SaveSystem.has_slot(SLOT):
		return
	var bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT))
	_pause_when_bound = true
	menu.refresh_continue()
	menu.continue_button.pressed.emit()
	var world := await _world()
	if world == null:
		return
	var actual := SaveSystem.inspect_slot(SLOT)
	_check(actual.error == OK and actual.data == expected.data, "separate process restores every saved section")
	var runtime_record := SaveSystem._globals()
	runtime_record["version"] = SaveSystem.VERSION
	runtime_record["world"] = world.to_dict()
	var actual_path := _output + "restored_run_actual.json"
	var write_error := JsonStore.write_record(actual_path, runtime_record)
	if write_error != OK:
		print("RESTORE_WRITE_ERROR=%d WORLD_EMPTY=%s SAVE_ERROR=%s" % [write_error, runtime_record.world.is_empty(), world.save_error])
		for key in runtime_record:
			print("RESTORE_JSON_SECTION=%s VALID=%s" % [key, SaveRecord.json_value(runtime_record[key])])
	_check(write_error == OK, "encode the full live aggregate with exact numeric precision")
	var decoded := JsonStore.read_record(actual_path)
	_check(decoded.error == OK and decoded.data == expected.data \
		and FileAccess.get_file_as_bytes(actual_path) == FileAccess.get_file_as_bytes(_expected),
		"all restored runtime fields and exact file bytes match the prior process")
	if decoded.error == OK and decoded.data != expected.data:
		for key in decoded.data:
			if decoded.data[key] != expected.data.get(key):
				print("RESTORE_MISMATCH_SECTION=" + key)
	print("RESTORE_RUNTIME_EQUAL=%s RESTORE_BYTES_IDENTICAL=%s" % [decoded.error == OK and decoded.data == expected.data,
		FileAccess.get_file_as_bytes(actual_path) == FileAccess.get_file_as_bytes(_expected)])
	_check(FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT)) == bytes, "continuing does not rewrite the prior file")
	world.run_menu.overlay.hide()
	await _snapshot("world_after_continue")
	world.inventory_ui.show()
	await _snapshot("inventory_after_continue")
	world.inventory_ui.hide()
	await SaveSystem._release_scene()
	get_tree().paused = false
	if not _failed:
		SaveSystem.delete_slot(SLOT)
	SaveSystem.active_slot = SaveSystem.DEFAULT_SLOT
