extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT_DIRECTORY := "res://dev_res/verify/out/menu_layout"

var _checks := 0
var _errors := 0
var _log := Support.EngineLog.new()

func _initialize() -> void:
	OS.add_logger(_log)
	_run.call_deferred()

func _run() -> void:
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--out", "--locale"], ["--capture", "--capture-primary"])
	if args.has("error"):
		_check(false, args.error)
		_finish()
		return
	var locale: String = args.get("--locale", "en")
	if locale not in ["en", "zh"]:
		_check(false, "unsupported interface locale")
		_finish()
		return
	TranslationServer.set_locale(locale)
	var output: String = args.get("--out", OUTPUT_DIRECTORY)
	var sound_settings = load("res://game/sound_settings.gd")
	var had_settings := FileAccess.file_exists(sound_settings.PATH)
	var settings_bytes := FileAccess.get_file_as_bytes(sound_settings.PATH) if had_settings else PackedByteArray()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.position = Vector2i(-20000, -20000)
	root.gui_embed_subwindows = true
	var menu = load("res://gui/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	TranslationServer.set_locale(locale)
	for dimensions in [Vector2i(1280,720), Vector2i(2340,1080), Vector2i(1024,768), Vector2i(2560,1080), Vector2i(960,540), Vector2i(2340,1080)]:
		root.size = dimensions
		await create_timer(0.2).timeout
		var suffix := "%dx%d" % [dimensions.x, dimensions.y]
		if dimensions == Vector2i(2340,1080) and menu.layout.safe_area_override.has_area():
			suffix = "safe-area"
		await _settle()
		_check(root.size == dimensions, "requested client dimensions " + str(dimensions))
		menu.show_home()
		await _settle()
		_check(_home_errors(menu).is_empty(), "home " + str(_home_errors(menu)))
		if args.has("--capture") or args.has("--capture-primary"):
			await _capture(output.path_join("home-" + suffix + ".png"))
		menu.show_options()
		await _settle()
		_check(_inside_safe(menu.options, menu.layout), "options inside safe area")
		var sound_before: bool = menu._sound.button_pressed
		await _click(menu._sound)
		_check(menu._sound.button_pressed != sound_before, "sound responds to mouse input")
		await _click(menu._sound)
		_check(menu._sound.button_pressed == sound_before, "sound returns to its prior value")
		if args.has("--capture"):
			await _capture(output.path_join("options-" + suffix + ".png"))
		menu.show_new_game()
		await _settle()
		_check(_new_game_errors(menu).is_empty(), "new game " + str(_new_game_errors(menu)))
		var config: Dictionary = menu.selected_config()
		if args.has("--capture"):
			await _capture(output.path_join("new-game-" + suffix + ".png"))
		await _click(menu.mode_choice)
		var popup: PopupMenu = menu.mode_choice.get_popup()
		_check(popup.visible, "mode dropdown opens from mouse input")
		var popup_rect := root.get_screen_transform() * Rect2(popup.position, popup.size)
		_check(_screen_rect(menu.layout.content).grow(0.01).encloses(popup_rect), "mode dropdown inside safe area " + str(popup_rect))
		_check(is_equal_approx(popup.content_scale_factor * root.get_screen_transform().get_scale().x, menu.layout.art_scale), "dropdown uses shared integer art scale")
		if args.has("--capture"):
			await _capture(output.path_join("mode-choice-" + suffix + ".png"))
		await _key(KEY_DOWN)
		await _key(KEY_DOWN)
		await _key(KEY_ENTER)
		_check(menu.mode_choice.selected == 1 and menu.difficulty_choice.disabled, "keyboard dropdown selection applies mode difficulty " + str(menu.mode_choice.selected))
		menu.mode_choice.select(0)
		menu.mode_choice.item_selected.emit(0)
		menu.difficulty_choice.select(config.difficulty)
		popup.hide()
		await _settle()
		for choice in [menu.difficulty_choice, menu.character_choice]:
			await _check_popup(choice, menu.layout)
		menu.show_character_details()
		await _settle()
		var browser_errors := _character_browser_errors(menu)
		_check(browser_errors.is_empty(), "unlocks " + str(browser_errors))
		var browser_capture := output.path_join("unlock-choice-" + suffix + ".png") if args.has("--capture") else ""
		if not browser_capture.is_empty():
			await _capture(browser_capture)
		var browser = menu.character_browser
		if browser == null or browser is OptionButton:
			_check(false, "character browser is still an option button")
			continue
		var initial_id: int = browser.selected_id
		_check(browser.is_open and browser.get_parent() == menu.layout.content, "character browser is an independent menu layer")
		_check(browser.left_button.disabled and not browser.right_button.disabled, "first character disables previous navigation")
		await _click(browser.right_button)
		_check(browser.selected_id == initial_id + 1, "right navigation changes the browsed character")
		await _click(browser.left_button)
		_check(browser.selected_id == initial_id, "left navigation returns to the initial character")
		await _key(KEY_RIGHT)
		_check(browser.selected_id == initial_id + 1, "keyboard right browses exactly one character")
		await _key(KEY_LEFT)
		_check(browser.selected_id == initial_id, "keyboard left restores the browsed character")
		browser.select(browser.item_count - 1)
		await _settle()
		_check(browser.selected_id == CharacterProfile.LAST_ID and not browser.left_button.disabled and browser.right_button.disabled,
			"last character disables next navigation")
		await _click(browser.right_button)
		_check(browser.selected_id == CharacterProfile.LAST_ID, "next navigation stays at the last character")
		await _key(KEY_RIGHT)
		_check(browser.selected_id == CharacterProfile.LAST_ID, "keyboard right stays at the last character")
		browser.select(0)
		await _settle()
		await _click(browser.left_button)
		_check(browser.selected_id == CharacterProfile.WHITE_ID, "previous navigation stays at the first character")
		await _key(KEY_LEFT)
		_check(browser.selected_id == CharacterProfile.WHITE_ID, "keyboard left stays at the first character")
		for index in browser.item_count:
			browser.select(index)
			await _settle()
			var page_errors := _character_browser_errors(menu)
			_check(page_errors.is_empty(), "character page fits for %s %s" % [browser.get_item_text(index), page_errors])
		_check(menu.selected_config() == config, "independent unlock browsing preserves new game configuration")
		if args.has("--capture"):
			await _capture(output.path_join("unlocks-" + suffix + ".png"))
		browser.close()
		for dialog in [menu.overwrite_dialog, menu.quit_dialog]:
			dialog.popup_centered()
			await _settle()
			_check(_dialog_errors(dialog).is_empty(), "confirmation " + str(_dialog_errors(dialog)))
			if args.has("--capture"):
				var kind := "overwrite" if dialog == menu.overwrite_dialog else "quit"
				await _capture(output.path_join(kind + "-" + suffix + ".png"))
			await _click(dialog.cancel_button)
			_check(not dialog.visible, "confirmation cancels from mouse input")
		menu.overwrite_dialog.popup_centered()
		await _settle()
		await _click(menu.overwrite_dialog.get_ok_button())
		_check(not menu.overwrite_dialog.visible and current_scene == menu, "empty pending configuration confirmation closes through mouse input")
		print("MENU_LAYOUT window=%s scale=%d safe=%s" % [root.size, menu.layout.art_scale, menu.layout.safe_area_override])
		if dimensions == Vector2i(960,540):
			menu.layout.safe_area_override = Rect2(100,30,2160,1000)
	menu.show_home()
	await _settle()
	var saved: Vector2 = menu.home.position
	menu.home.position.x = -menu.home.size.x
	_check(_home_errors(menu).has("home outside safe area"), "reject offscreen home counterexample")
	menu.home.position = saved
	var next_button: Control = menu.home.get_child(1)
	var saved_button: Vector2 = next_button.position
	next_button.position = menu.continue_button.position
	_check(_home_errors(menu).has("home buttons overlap"), "reject overlapping button counterexample")
	next_button.position = saved_button
	menu._logo.scale = Vector2(1.1, 1.1)
	_check(_home_errors(menu).has("logo art dimensions"), "reject fractional art counterexample")
	menu._logo.scale = Vector2.ONE
	_check(_home_errors(menu).is_empty(), "home recovers after counterexamples")
	menu.show_character_details()
	await _settle()
	var browser = menu.character_browser
	var panel_size: Vector2 = browser.panel.size
	browser.panel.size.x += 20.0
	_check(_character_browser_errors(menu).has("character browser panel art dimensions"),
		"reject character panel size counterexample")
	browser.panel.size = panel_size
	var right_position: Vector2 = browser.right_button.position
	browser.right_button.position = browser.left_button.position
	_check(_character_browser_errors(menu).has("character navigation buttons overlap"),
		"reject character navigation overlap counterexample")
	browser.right_button.position = right_position
	var skin_texture: Texture2D = browser.preview.texture
	browser.preview.texture = null
	_check(_character_browser_errors(menu).has("character skin preview missing"),
		"reject missing character preview counterexample")
	browser.preview.texture = skin_texture
	_check(_character_browser_errors(menu).is_empty(), "character browser recovers after counterexamples")
	browser.close()
	menu.queue_free()
	await process_frame
	await process_frame
	if had_settings:
		var settings_file := FileAccess.open(sound_settings.PATH, FileAccess.WRITE)
		_check(settings_file != null and settings_file.store_buffer(settings_bytes), "restore exact settings bytes")
	else:
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(sound_settings.PATH)) == OK, "remove temporary sound settings")
	_finish()

func _home_errors(menu: Control) -> PackedStringArray:
	var failures := PackedStringArray()
	if not _inside_safe(menu.home, menu.layout):
		failures.append("home outside safe area")
	if not _inside_safe(menu._logo, menu.layout):
		failures.append("logo outside safe area")
	if not _screen_rect(menu._logo).size.is_equal_approx(Vector2(400,130) * menu.layout.art_scale):
		failures.append("logo art dimensions")
	var previous: Array[Rect2] = []
	for button in menu.home.get_children():
		var rect := _screen_rect(button)
		if not rect.size.is_equal_approx(Vector2(160,36) * menu.layout.art_scale):
			failures.append("home button art dimensions")
		for earlier in previous:
			if rect.grow(-0.01).intersects(earlier):
				failures.append("home buttons overlap")
		previous.append(rect)
	return failures

func _new_game_errors(menu: Control) -> PackedStringArray:
	var failures := PackedStringArray()
	if not _inside_safe(menu._new_panel, menu.layout):
		failures.append("new game panel outside safe area")
	var panel := _screen_rect(menu._new_panel)
	var previous: Array[Rect2] = []
	for control in [menu.difficulty_choice, menu.mode_choice, menu.character_choice, menu.seed_input, menu.portrait, menu.character_label, menu.mode_label, menu.start_button]:
		var rect := _screen_rect(control)
		if not panel.encloses(rect):
			failures.append("new game control outside panel")
		for earlier in previous:
			if rect.grow(-0.01).intersects(earlier):
				failures.append("new game controls overlap")
		previous.append(rect)
	for label in [menu.character_label, menu.mode_label]:
		if not _label_fits(label):
			failures.append("new game text clipped")
	return failures

func _dialog_errors(dialog: Control) -> PackedStringArray:
	var failures := PackedStringArray()
	if not _inside_safe(dialog.background, dialog.layout):
		failures.append("dialog outside safe area")
	var panel := _screen_rect(dialog.background)
	var previous: Array[Rect2] = []
	for control in [dialog.body, dialog.get_ok_button(), dialog.cancel_button]:
		if not control.visible:
			continue
		var rect := _screen_rect(control)
		if not panel.encloses(rect):
			failures.append("dialog control outside panel")
		for earlier in previous:
			if rect.grow(-0.01).intersects(earlier):
				failures.append("dialog controls overlap")
		previous.append(rect)
	return failures

func _character_browser_errors(menu: Control) -> PackedStringArray:
	var failures := PackedStringArray()
	var browser = menu.character_browser
	if browser == null or browser is OptionButton:
		failures.append("character browser is still an option button")
		return failures
	if not browser is Control or not browser.is_open:
		failures.append("character browser is not open")
		return failures
	var panel := browser.panel as Control
	if panel == null:
		failures.append("character browser panel is missing")
		return failures
	if not _inside_safe(panel, menu.layout):
		failures.append("character browser panel outside safe area")
	var expected_panel: Vector2 = Vector2(488, 250) * menu.layout.art_scale
	if not _screen_rect(panel).size.is_equal_approx(expected_panel):
		failures.append("character browser panel art dimensions")
	var preview_frame := browser.preview_frame as Control
	var preview := browser.preview as Control
	if preview_frame == null or preview_frame.texture == null or not preview_frame.is_visible_in_tree():
		failures.append("character selection frame missing")
	if preview == null or preview.texture == null or not preview.is_visible_in_tree():
		failures.append("character skin preview missing")
	if preview_frame == null or not _screen_rect(preview_frame).size.is_equal_approx(Vector2(37, 41) * menu.layout.art_scale):
		failures.append("character selection frame art dimensions")
	if preview == null or not _screen_rect(preview).size.is_equal_approx(Vector2(32, 32) * menu.layout.art_scale):
		failures.append("character skin preview art dimensions")
	for button in [browser.left_button, browser.right_button]:
		if button == null or not _screen_rect(button).size.is_equal_approx(Vector2(160, 39) * menu.layout.art_scale):
			failures.append("character navigation button art dimensions")
	if browser.left_button != null and browser.right_button != null \
			and _screen_rect(browser.left_button).grow(-0.01).intersects(_screen_rect(browser.right_button)):
		failures.append("character navigation buttons overlap")
	for label in [browser.name_label, browser.description_label]:
		if label == null or label.get_line_count() * label.get_line_height() > label.size.y + 1.0:
			failures.append("character browser text clipped")
	if browser.back_button == null or not _screen_rect(panel).encloses(_screen_rect(browser.back_button)):
		failures.append("character browser back button outside panel")
	return failures

func _label_fits(label: Label) -> bool:
	return label.get_line_count() * label.get_line_height() <= label.size.y + 0.1

func _inside_safe(control: Control, layout: Control) -> bool:
	return _screen_rect(layout.content).grow(0.01).encloses(_screen_rect(control))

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

func _key(keycode: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await _settle()

func _check_popup(choice: OptionButton, layout: Control, capture_path := "") -> void:
	var selected := choice.selected
	await _click(choice)
	_check(choice.selected == selected, "opening dropdown preserves selection " + choice.name)
	var popup := choice.get_popup()
	_check(popup.visible, "dropdown opens %s choice_visible=%s choice_rect=%s popup_rect=%s" % [choice.name, choice.is_visible_in_tree(), _screen_rect(choice), Rect2(popup.position, popup.size)])
	var rect := root.get_screen_transform() * Rect2(popup.position, popup.size)
	_check(_screen_rect(layout.content).grow(0.01).encloses(rect), "dropdown inside safe area " + choice.name)
	_check(is_equal_approx(popup.content_scale_factor * root.get_screen_transform().get_scale().x, layout.art_scale), "dropdown integer art scale " + choice.name)
	if not capture_path.is_empty():
		await _capture(capture_path)
	popup.hide()
	await _settle()

func _capture(path: String) -> void:
	RenderingServer.force_draw()
	var bitmap := root.get_texture().get_image()
	_check(bitmap.save_png(path) == OK, "save " + path)
	print("MENU_SCREENSHOT=" + path)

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
	print("MENU_LAYOUT checks=%d errors=%d" % [_checks, _errors])
	quit(0 if _errors == 0 else 1)
