extends Node

const SLOT := 17005
const C = CharacterUnlocks.Character
var _suite: Node
var _freeze_on_binding := false

func register(suite: Node, entries: Dictionary) -> void:
	_suite = suite
	entries["menu_all_modes_characters_and_unavailable_reasons"] = _options
	entries["menu_character_unlock_conditions_and_independent_browsing"] = _unlock_details
	entries["menu_seed_validation_and_casual_forced_difficulty"] = _seed_and_difficulty
	entries["menu_seed_mode_difficulty_choices"] = _mode_difficulty_choices
	entries["menu_seed_new_run_and_existing_slot_difficulties"] = _mode_difficulty_runs
	entries["menu_character_preference_return_reload_and_slot_identity"] = _character_preference
	entries["menu_new_run_confirmation_cancel_preserves_existing_slot"] = _confirmation
	entries["menu_new_run_save_return_and_continue_replaces_player"] = _new_and_continue
	entries["menu_pause_freezes_world_clock_and_preserves_other_locks"] = _pause
	entries["menu_failed_save_keeps_world_pause_and_previous_file"] = _save_failure
	entries["menu_death_snapshot_and_casual_bypass"] = _death
	entries["menu_breach_death_preserves_wave_and_translation"] = _breach_death
	entries["menu_missing_corrupt_and_incompatible_slot_return_with_message"] = _load_errors
	entries["menu_same_player_rebind_and_null_binding_release_pause"] = _bindings
	entries["menu_world_and_home_reentry_restores_subscriptions"] = _reentry
	entries["menu_sound_settings_round_trip_and_corrupt_file_protection"] = _settings

func _check(value: bool, message: String) -> void:
	_suite._check(value, message)

func _frames(count := 2) -> void:
	for index in count:
		await get_tree().process_frame

func _menu() -> MainMenu:
	await SaveSystem._release_scene()
	SaveSystem.delete_slot(SLOT)
	var menu := load("res://gui/main_menu.tscn").instantiate() as MainMenu
	menu.slot = SLOT
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	await _frames()
	return menu

func _end() -> void:
	if SaveSystem.world_changed.is_connected(_freeze):
		SaveSystem.world_changed.disconnect(_freeze)
	_freeze_on_binding = false
	await SaveSystem._release_scene()
	get_tree().paused = false
	SaveSystem.delete_slot(SLOT)
	SaveSystem.active_slot = SaveSystem.DEFAULT_SLOT
	await _frames()

func _freeze(world: GameWorld) -> void:
	if not _freeze_on_binding or not WorldActionContext.is_live(world):
		return
	world._suspend_player_ticks(world.player)
	world.persistent_nodes.suspend_ticks()
	world.surface_services.suspend_ticks(world)
	world.airdrop_system.set_physics_process(false)
	world.vehicle_spawner.set_physics_process(false)
	world.creature_spawner.set_physics_process(false)
	if WorldActionContext.is_live(world.casual_respawn_controller):
		world.casual_respawn_controller.set_physics_process(false)
	for entity in world.entities.get_children():
		if entity is CreatureBody or entity is DrivableVehicle:
			entity.set_physics_process(false)

func _wait_world() -> GameWorld:
	for frame in 600:
		var world := get_tree().current_scene as GameWorld
		if WorldActionContext.is_live(world) and world.is_world_ready and not SaveSystem._busy:
			return world
		await get_tree().process_frame
	_check(false, "world becomes ready after the menu request")
	return null

func _begin(mode := GameConfig.GameMode.NORMAL, frozen := true) -> GameWorld:
	var menu := await _menu()
	_freeze_on_binding = frozen
	SaveSystem.world_changed.connect(_freeze)
	menu.show_new_game()
	menu.seed_input.text = "1"
	menu.mode_choice.select(MainMenu.MODE_ORDER.find(mode))
	menu.mode_choice.item_selected.emit(menu.mode_choice.selected)
	menu.start_button.pressed.emit()
	return await _wait_world()

func _options() -> void:
	_check(CharacterRoster._profile_path != CharacterUnlocks.PROFILE_PATH,
		"menu actions use an isolated account file")
	var menu := await _menu()
	_check(menu.home.visible and not menu.new_game.visible and menu.continue_button.disabled,
		"missing slot shows home with disabled continue")
	_check(menu.mode_choice.item_count == 9 and menu.character_choice.item_count == 15,
		"all normal and seed modes and all character identities appear")
	var expected := [GameConfig.GameMode.NORMAL, GameConfig.GameMode.CASUAL, GameConfig.GameMode.STALKER,
		GameConfig.GameMode.PUBG, GameConfig.GameMode.VIP, GameConfig.GameMode.GUNNER_ZEDS,
		GameConfig.GameMode.MORE_ZEDS, GameConfig.GameMode.WILDLIFE, GameConfig.GameMode.TARGET_DROP]
	for index in expected.size():
		_check(menu.mode_choice.get_item_id(index) == expected[index], "mode order matches independent menu data")
		var mode: int = expected[index]
		var unavailable := mode in [GameConfig.GameMode.VIP, GameConfig.GameMode.PUBG]
		_check(menu.mode_choice.is_item_disabled(index) == unavailable, "dependent modes cannot be selected")
		if unavailable:
			_check(not menu.mode_choice.get_popup().get_item_tooltip(index).is_empty(), "unavailable modes have a feature reason")
	for id in range(CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID + 1):
		_check(menu.character_choice.get_item_id(id - 1) == id, "every character has stable identity")
		_check(menu.character_choice.is_item_disabled(id - 1) == not CharacterRoster.can_select(id), "locked and unavailable characters cannot be selected")
		if not CharacterRoster.can_select(id):
			_check(not menu.character_choice.get_popup().get_item_tooltip(id - 1).is_empty(), "unavailable characters have a reason")
	var config := menu.selected_config()
	config.game_mode = GameConfig.GameMode.PUBG
	_check(await SaveSystem.start_new_run(config, SLOT) == ERR_UNAVAILABLE and get_tree().current_scene == menu,
		"public new-run entry also rejects unavailable modes without changing scenes")
	await _end()

func _unlock_details() -> void:
	var previous := CharacterRoster.to_dict()
	var embedded := get_tree().root.gui_embed_subwindows
	var window_mode := get_tree().root.mode
	var window_size := get_tree().root.size
	get_tree().root.mode = Window.MODE_WINDOWED
	get_tree().root.size = Vector2i(1280, 672)
	get_tree().root.gui_embed_subwindows = true
	_check(CharacterRoster.from_dict({"version": 1, "unlocked": []}), "use an account with only default characters")
	var menu := await _menu()
	menu.show_new_game()
	var expected := {
		C.REDNECK: ["击杀 5 只普通僵尸", "任意霰弹枪", "任意难度"],
		C.DOC: ["绷带", "6 次", "任意难度"],
		C.BOXER: ["拳头", "10 只僵尸", "任意难度"],
		C.MANIAC: ["未开放", "待确认"],
		C.BIKER: ["Pipe Wrench", "Jacket", "Moto Helmet", "普通或老兵"],
		C.BANDIT: ["Magnum", "3 名匪徒", "普通或老兵"],
		C.HANZO: ["5 名持枪匪徒", "老兵"],
		C.SURVIVALIST: ["第 8 天 06:00", "老兵"],
		C.VETERAN: ["Gorka Pants", "Gorka Jacket", "Gorka Helmet", "老兵"],
		C.KATE: ["第 4 岛", "UAZ", "Volga", "老兵"],
		C.JASMINE: ["最低", "最高", "老兵"],
		C.AIKA: ["3 次", "任务", "老兵"],
	}
	for id in expected:
		var tooltip := menu.character_choice.get_popup().get_item_tooltip(id - 1)
		for fragment in expected[id]:
			_check(tooltip.contains(fragment), "locked %s tooltip states %s" % [CharacterRoster.character_name(id), fragment])
	_check(menu.character_choice.get_popup().get_item_tooltip(3).contains("任意霰弹枪"),
		"Redneck describes the lethal shotgun requirement")
	var button := menu.find_child("CharacterDetails", true, false) as Button
	_check(button != null, "new-game page exposes character information without unlocking a character")
	if button != null:
		button.pressed.emit()
		await _frames()
		var browser = menu.get("character_browser")
		_check(browser != null and not browser is OptionButton and browser is Control, "character browser uses an independent panel")
		if browser != null and not browser is OptionButton and browser is Control:
			_check(browser.is_open and browser.item_count == CharacterProfile.LAST_ID - CharacterProfile.WHITE_ID + 1,
				"browse all character identities including locked characters")
			var selected := menu.character_choice.get_selected_id()
			for id in range(CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID + 1):
				browser.select(id - CharacterProfile.WHITE_ID)
				await _frames(3)
				var window_bounds: Rect2 = browser.get_panel_rect()
				var viewport_bounds := get_tree().root.get_visible_rect()
				_check(viewport_bounds.encloses(window_bounds), "character information window fits the viewport for every identity")
				_check(window_bounds.size.is_equal_approx(Vector2(488, 250) * menu.layout.art_scale),
					"character panel keeps the source dimensions")
				_check(window_bounds.encloses(browser.back_button.get_global_rect()),
					"character browser Back button stays inside the visible window")
				_check(browser.preview_frame.texture != null and browser.preview.texture != null,
					"character browser shows selection frame and skin preview")
				_check(browser.preview_frame.size.is_equal_approx(Vector2(37, 41)) and browser.preview.size.is_equal_approx(Vector2(32, 32)),
					"character preview uses the 37 by 41 frame and 32 by 32 skin region")
				_check(browser.description_label.get_line_count() > 0
					and browser.description_label.get_line_count() * browser.description_label.get_line_height() <= browser.description_label.size.y + 1.0,
					"every character requirement fits its visible label")
				if not viewport_bounds.encloses(window_bounds):
					print("CHARACTER_WINDOW id=%d position=%s size=%s minimum=%s label_size=%s lines=%d" % [
						id, browser.position, browser.size, browser.panel.size, browser.description_label.size, browser.description_label.get_line_count()])
				_check(browser.name_label.text == tr(CharacterRoster.character_name(id)), "browser names the chosen identity")
				_check(browser.left_button.disabled == (id == CharacterProfile.WHITE_ID)
					and browser.right_button.disabled == (id == CharacterProfile.LAST_ID),
					"character navigation buttons enforce first and last boundaries")
				if expected.has(id):
					for fragment in expected[id]:
						_check(browser.description_label.text.contains(fragment), "browsed %s explains %s" % [CharacterRoster.character_name(id), fragment])
				else:
					_check(browser.description_label.text.contains("默认可用"), "default identities need no unlock action")
				_check(menu.character_choice.get_selected_id() == selected and int(menu.selected_config().character_id) == selected,
					"browsing never replaces the actual new-run identity")
			browser.close()
			await _frames()
			_check(not browser.is_open, "the character browser can be closed normally")
	_check(CharacterRoster.from_dict({"version": 1, "unlocked": [5, 6]}), "unlock two characters without reopening the menu")
	_check(not menu.character_choice.is_item_disabled(4) and not menu.character_choice.is_item_disabled(5),
		"account notification refreshes actual character availability")
	_check(CharacterRoster.from_dict(previous), "restore the account after character information checks")
	await _end()
	get_tree().root.gui_embed_subwindows = embedded
	get_tree().root.mode = window_mode
	get_tree().root.size = window_size

func _seed_and_difficulty() -> void:
	var menu := await _menu()
	menu.show_new_game()
	for text in ["", "1", "-2", "9223372036854775807", "-9223372036854775808"]:
		menu.seed_input.text = text
		var config := menu.selected_config()
		_check(not config.is_empty() and config.map_seed == ("0" if text.is_empty() else text), "valid seed retains exact 64-bit text")
	for text in ["1.25", "abc", "9223372036854775808", "01"]:
		menu.seed_input.text = text
		_check(menu.selected_config().is_empty() and not menu.message_label.text.is_empty(), "invalid seed reports an error without starting")
	menu.seed_input.text = "1"
	menu.difficulty_choice.select(GameConfig.Difficulty.VETERAN)
	menu.mode_choice.select(MainMenu.MODE_ORDER.find(GameConfig.GameMode.CASUAL))
	menu.mode_choice.item_selected.emit(menu.mode_choice.selected)
	_check(menu.difficulty_choice.disabled and menu.selected_config().difficulty == GameConfig.Difficulty.NOVICE,
		"casual selection forces novice and disables difficulty editing")
	menu.mode_choice.select(0)
	menu.mode_choice.item_selected.emit(0)
	_check(not menu.difficulty_choice.disabled, "normal mode restores difficulty editing")
	await _end()

func _confirmation() -> void:
	var menu := await _menu()
	var bytes := "existing slot is preserved until confirmed".to_utf8_buffer()
	_write(SaveSystem.slot_path(SLOT), bytes)
	menu.show_new_game()
	menu.start_button.pressed.emit()
	_check(menu.overwrite_dialog.visible and get_tree().current_scene == menu, "existing file requires explicit new-run confirmation")
	menu.overwrite_dialog.canceled.emit()
	menu.overwrite_dialog.hide()
	_check(menu._pending_config.is_empty() and FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT)) == bytes,
		"cancelling preserves bytes and clears the pending configuration")
	await _end()

func _mode_difficulty_choices() -> void:
	var menu := await _menu()
	menu.show_new_game()
	menu.seed_input.text = "1"
	for mode in [GameConfig.GameMode.GUNNER_ZEDS, GameConfig.GameMode.MORE_ZEDS,
			GameConfig.GameMode.WILDLIFE, GameConfig.GameMode.STALKER, GameConfig.GameMode.CASUAL]:
		menu.mode_choice.select(MainMenu.MODE_ORDER.find(mode))
		menu.mode_choice.item_selected.emit(menu.mode_choice.selected)
		var expected := GameConfig.Difficulty.NOVICE if mode == GameConfig.GameMode.CASUAL else GameConfig.Difficulty.VETERAN
		_check(menu.difficulty_choice.disabled and menu.selected_config().difficulty == expected,
			"seed mode fixes the original menu difficulty")
		menu.difficulty_choice.select(GameConfig.Difficulty.REGULAR)
		_check(menu.selected_config().difficulty == expected,
			"new-run configuration retains mode difficulty after a programmatic selection")
		menu.mode_choice.select(MainMenu.MODE_ORDER.find(GameConfig.GameMode.NORMAL))
		menu.mode_choice.item_selected.emit(menu.mode_choice.selected)
		_check(not menu.difficulty_choice.disabled, "normal survival restores difficulty editing")
		for difficulty in [GameConfig.Difficulty.NOVICE, GameConfig.Difficulty.REGULAR, GameConfig.Difficulty.VETERAN]:
			menu.difficulty_choice.select(difficulty)
			_check(menu.selected_config().difficulty == difficulty, "normal survival preserves every chosen difficulty")
	await _end()

func _mode_difficulty_runs() -> void:
	for mode in [GameConfig.GameMode.NORMAL, GameConfig.GameMode.CASUAL, GameConfig.GameMode.GUNNER_ZEDS,
			GameConfig.GameMode.MORE_ZEDS, GameConfig.GameMode.WILDLIFE, GameConfig.GameMode.STALKER]:
		var world := await _begin(mode)
		if world == null:
			await _end()
			continue
		get_tree().paused = true
		var expected := GameConfig.Difficulty.VETERAN
		if mode == GameConfig.GameMode.NORMAL:
			expected = GameConfig.Difficulty.REGULAR
		elif mode == GameConfig.GameMode.CASUAL:
			expected = GameConfig.Difficulty.NOVICE
		var density := 3 if expected == GameConfig.Difficulty.NOVICE else (4 if expected == GameConfig.Difficulty.REGULAR else 5)
		var zombie_damage := 6 if expected == GameConfig.Difficulty.NOVICE else (9 if expected == GameConfig.Difficulty.REGULAR else 10)
		var inspected := SaveSystem.inspect_slot(SLOT)
		_check(GameConfig.difficulty == expected and GameConfig.zed_per_base() == density
				and GameConfig.profile.zed_dmg == zombie_damage, "real menu world has original difficulty, opening density and zombie damage")
		_check(inspected.error == OK and int(inspected.data.config.difficulty) == expected,
			"automatic slot records the menu difficulty")
		if mode not in [GameConfig.GameMode.NORMAL, GameConfig.GameMode.CASUAL] and inspected.error == OK:
			var legacy: Dictionary = inspected.data.duplicate(true)
			legacy.config.difficulty = GameConfig.Difficulty.REGULAR
			_check(JsonStore.write_record(SaveSystem.slot_path(SLOT), legacy) == OK, "prepare a playable existing regular seed slot")
			_check(await SaveSystem.load_slot(SLOT) == OK and GameConfig.difficulty == GameConfig.Difficulty.REGULAR
					and GameConfig.profile.zed_dmg == 9, "existing seed slots retain their saved difficulty")
		await _end()
	var menu := await _menu()
	menu.seed_input.text = "1"
	var requested := menu.selected_config()
	requested.game_mode = GameConfig.GameMode.STALKER
	requested.difficulty = GameConfig.Difficulty.REGULAR
	_freeze_on_binding = true
	SaveSystem.world_changed.connect(_freeze)
	_check(await SaveSystem.start_new_run(requested, SLOT) == OK
			and GameConfig.difficulty == GameConfig.Difficulty.VETERAN and GameConfig.profile.zed_dmg == 10,
		"public new-run entry applies mode difficulty without mutating the caller")
	_check(requested.difficulty == GameConfig.Difficulty.REGULAR, "new-run normalization preserves the input record")
	await _end()

func _new_and_continue() -> void:
	var world := await _begin()
	if world == null:
		await _end()
		return
	_check(GameConfig.level == 0 and GameConfig.map_seed == 1 and GameConfig.character_id == CharacterProfile.WHITE_ID,
		"actual menu start applies new-run identity and first level")
	var record := world.player.to_dict()
	var old_player: WeakRef = weakref(world.player)
	_check(SaveSystem.has_slot(SLOT) and world.run_menu.open_pause(), "new world has an automatic slot and can pause")
	world.run_menu.home_button.pressed.emit()
	for frame in 30:
		await get_tree().process_frame
		if get_tree().current_scene is MainMenu and not SaveSystem._busy:
			break
	var menu := get_tree().current_scene as MainMenu
	_check(menu != null and old_player.get_ref() == null and not get_tree().paused, "return frees old player and restores unpaused menu")
	if menu != null:
		menu.slot = SLOT
		menu.refresh_continue()
		_check(not menu.continue_button.disabled, "saved slot enables continue")
		menu.continue_button.pressed.emit()
		world = await _wait_world()
		_check(world != null and world.player.to_dict() == record, "continue restores the player aggregate without repeating starting rewards")
	await _end()

func _character_preference() -> void:
	var account_before := CharacterRoster.to_dict()
	var path_before := CharacterRoster._profile_path
	var blocked_before := CharacterRoster._storage_blocked
	var message_before := CharacterRoster.last_message
	var path := "res://dev_res/verify/out/modes/menu_character_preference.json"
	_check(JsonStore.write_record(path, {"version": 1, "unlocked": []}) == OK
			and CharacterRoster.load_profile(path) == OK, "isolated legacy account defaults to White")
	var menu := await _menu()
	menu.show_new_game()
	menu.seed_input.text = "1"
	menu.character_choice.select(CharacterUnlocks.Character.YELLOW - CharacterUnlocks.Character.WHITE)
	menu.character_choice.item_selected.emit(menu.character_choice.selected)
	_freeze_on_binding = true
	SaveSystem.world_changed.connect(_freeze)
	menu.start_button.pressed.emit()
	var world := await _wait_world()
	if world != null:
		_check(world.player.character_id == CharacterUnlocks.Character.YELLOW, "confirmed choice starts Yellow")
		_check(world.run_menu.open_pause(), "selected character can pause")
		world.run_menu.home_button.pressed.emit()
		for frame in 60:
			await _frames(1)
			if get_tree().current_scene is MainMenu and not SaveSystem._busy:
				break
		menu = get_tree().current_scene as MainMenu
		_check(menu != null, "selected character returns to a new main menu")
		if menu != null:
			menu.slot = SLOT
			menu.show_new_game()
			_check(menu.character_choice.get_selected_id() == CharacterUnlocks.Character.YELLOW,
				"next new game remembers the confirmed Yellow choice")
			var account := JsonStore.read_record(path)
			_check(account.error == OK and account.data.get("preferred_character") == CharacterUnlocks.Character.YELLOW,
				"confirmed choice is persisted independently of the run slot")
			for round_index in 2:
				_check(CharacterRoster.from_dict({"version": 1, "unlocked": []}) and CharacterRoster.load_profile(path) == OK,
					"account reload restores preferences after in-memory reset")
				await SaveSystem._release_scene()
				_check(SaveSystem._show_menu("") == OK, "fresh menu is built after account reload")
				await _frames()
				menu = get_tree().current_scene as MainMenu
				menu.slot = SLOT
				menu.show_new_game()
				_check(menu.character_choice.get_selected_id() == CharacterUnlocks.Character.YELLOW,
					"fresh menus after both file reloads select Yellow")
			if CharacterRoster.has_method("remember_character"):
				var slot_bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT))
				var account_bytes := FileAccess.get_file_as_bytes(path)
				menu.character_choice.select(CharacterUnlocks.Character.BLACK - CharacterUnlocks.Character.WHITE)
				menu.seed_input.text = "invalid"
				menu.request_start()
				_check(FileAccess.get_file_as_bytes(path) == account_bytes, "invalid setup does not confirm a new preference")
				menu.seed_input.text = "1"
				menu.request_start()
				menu.overwrite_dialog.canceled.emit()
				menu.overwrite_dialog.hide()
				_check(FileAccess.get_file_as_bytes(path) == account_bytes, "cancelled overwrite does not confirm a new preference")
				menu.request_start()
				CharacterRoster._storage_blocked = true
				menu.overwrite_dialog.confirmed.emit(null)
				menu.overwrite_dialog.hide()
				await _frames()
				_check(get_tree().current_scene == menu and not menu._busy and not menu.message_label.text.is_empty()
						and FileAccess.get_file_as_bytes(path) == account_bytes
						and FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT)) == slot_bytes,
					"failed preference persistence preserves menu, account and existing run")
				CharacterRoster._storage_blocked = false
				_check(CharacterRoster.call("remember_character", CharacterUnlocks.Character.BLACK) == OK,
					"independent next-run preference can differ from the saved run")
			menu.show_home()
			menu.refresh_continue()
			menu.continue_button.pressed.emit()
			world = await _wait_world()
			_check(world != null and world.player.character_id == CharacterUnlocks.Character.YELLOW
					and GameConfig.character_id == CharacterUnlocks.Character.YELLOW,
				"continue restores the saved Yellow identity independently of next-run preference")
	await _end()
	CharacterRoster._profile_path = path_before
	CharacterRoster._storage_blocked = blocked_before
	CharacterRoster.from_dict(account_before)
	CharacterRoster.last_message = message_before

func _pause() -> void:
	var world := await _begin(GameConfig.GameMode.NORMAL, false)
	if world == null:
		await _end()
		return
	var foreign_lock := Node.new()
	world.add_child(foreign_lock)
	world.player.locks.set_locked(foreign_lock, ControlLocks.COMBAT, true)
	TimeSystem.set_physics_process(true)
	_check(world.run_menu.open_pause() and get_tree().paused and not world.player.locks.allows(ControlLocks.ALL), "pause owns tree pause and all player permissions")
	var before := world.to_dict()
	var clock := TimeSystem.to_dict()
	var weather := WeatherSystem.to_dict()
	var stats := Stats.to_dict()
	_check(not before.is_empty(), "paused world can be captured")
	Input.action_press(&"move_right")
	for frame in 30:
		await get_tree().physics_frame
		await get_tree().process_frame
	Input.action_release(&"move_right")
	_check(world.to_dict() == before and TimeSystem.to_dict() == clock and WeatherSystem.to_dict() == weather \
		and Stats.to_dict() == stats, "automatic world, player, service timers, progression, vehicles and clocks stay frozen")
	_check(world.run_menu.save_game() == OK and get_tree().paused, "manual saving while paused does not resume gameplay")
	world.run_menu.close()
	_check(not get_tree().paused and world.player.locks.allows(ControlLocks.MOVE) \
		and not world.player.locks.allows(ControlLocks.COMBAT), "unpausing removes only the menu lock")
	TimeSystem.set_physics_process(false)
	await _end()

func _save_failure() -> void:
	var world := await _begin()
	if world == null:
		await _end()
		return
	var before := FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT))
	_check(world.run_menu.open_pause(), "pause before a write failure")
	SaveSystem.active_slot = -1
	world.run_menu.home_button.pressed.emit()
	await _frames()
	_check(get_tree().current_scene == world and get_tree().paused and world.run_menu.is_open \
		and not world.run_menu.message_label.text.is_empty(), "save failure stays in the paused world and reports its reason")
	_check(FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT)) == before, "failed save preserves the prior slot bytes")
	SaveSystem.active_slot = SLOT
	await _end()

func _death() -> void:
	var world := await _begin()
	if world == null:
		await _end()
		return
	_check(Stats.from_dict(load("res://dev_res/verify/gameplay_stats.gd")._record()), "complete independent statistics fixture")
	TimeSystem.reset_run()
	TimeSystem.advance(300)
	_check(world.player.progression.from_dict({"experience": 816, "learned": ["runner"], "bought_count": 1,
		"passive_elapsed": 4.5, "energy_remaining": 0.0, "notification_shown": true}), "independent experience fixture")
	world.player.status.take_damage(DamageInfo.new(1000.0))
	await _frames()
	_check(world.run_menu.is_death_screen and get_tree().paused and not SaveSystem.has_slot(SLOT), "normal death shows settlement and removes the active slot")
	_check(world.run_menu.death_record == {"experience": 800, "minutes": 5, "days": 0,
		"zombies": 17, "bandits": 9, "karma": 53, "difficulty": GameConfig.Difficulty.REGULAR, "mode": GameConfig.GameMode.NORMAL},
		"settlement reads independent score, survival minutes, kills, karma, days and difficulty")
	_check(not world.run_menu.resume_button.visible and not world.run_menu.save_button.visible \
		and world.run_menu.save_game() == ERR_UNAVAILABLE, "dead run cannot resume or save")
	world.run_menu.close()
	_check(world.run_menu.is_open and get_tree().paused, "Escape cannot dismiss death settlement")
	await _end()
	world = await _begin(GameConfig.GameMode.CASUAL)
	if world != null:
		world.player.status.take_damage(DamageInfo.new(1000.0))
		await _frames()
		_check(not world.run_menu.is_open and not world.run_menu.is_death_screen and world.run_menu.death_record.is_empty() \
			and not get_tree().paused and SaveSystem.has_slot(SLOT), "casual death bypasses settlement and preserves its last live slot")
	await _end()

func _breach_death() -> void:
	var language := TranslationServer.get_locale()
	var world := await _begin(GameConfig.GameMode.TARGET_DROP)
	if world == null:
		await _end()
		return
	world.breach_controller.set_physics_process(false)
	_check(world.breach_controller.press_button(), "Breach starts the first wave before death")
	world.player.status.take_damage(DamageInfo.new(1000.0))
	await _frames()
	_check(world.run_menu.is_death_screen and get_tree().paused and not SaveSystem.has_slot(SLOT),
		"Breach death opens settlement and removes the active slot")
	_check(world.run_menu.death_record.get("breach_wave") == 1, "Breach settlement captures the reached wave")
	world.breach_controller.wave_number = 99
	for locale in ["en", "zh"]:
		TranslationServer.set_locale(locale)
		await _frames()
		_check(world.run_menu.stats_label.text.ends_with(tr("Breach (Wave %d)") % 1),
			"Breach settlement translates the captured wave in %s" % locale)
	TranslationServer.set_locale(language)
	await _end()

func _load_errors() -> void:
	for bytes in [PackedByteArray(), "{".to_utf8_buffer(), "[]".to_utf8_buffer(), "{\"version\":2}".to_utf8_buffer()]:
		var menu := await _menu()
		if bytes.is_empty():
			_check(menu.continue_button.disabled, "missing save cannot be continued")
			_check(await SaveSystem.load_slot(SLOT) != OK, "missing save reports an error through the menu")
		else:
			_write(SaveSystem.slot_path(SLOT), bytes)
			menu.refresh_continue()
			menu.continue_button.pressed.emit()
		for frame in 30:
			await get_tree().process_frame
			if get_tree().current_scene is MainMenu and get_tree().current_scene != menu and not SaveSystem._busy:
				break
		var restored := get_tree().current_scene as MainMenu
		_check(restored != null and not restored.message_label.text.is_empty() \
			and restored._message.source_text() == SaveSystem.last_message
			and restored.message_label.text == SaveSystem.display_message.translated()
			and not get_tree().paused, "load failure returns a visible menu message")
		_check(not SaveSystem.has_slot(SLOT) if bytes.is_empty() else FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT)) == bytes,
			"missing or damaged slot is never rewritten")
		await _end()

func _bindings() -> void:
	var world := await _begin()
	if world == null:
		await _end()
		return
	var actor := world.player
	_check(world.run_menu.open_pause(), "pause before rebind")
	world.bind_player(actor)
	_check(world.run_menu.is_open and get_tree().paused, "same-player binding preserves the current pause")
	world.bind_player(null)
	_check(not get_tree().paused and not world.run_menu.is_open and not world.run_menu.overlay.visible \
		and world.run_menu.player == null and actor.locks.allows(ControlLocks.ALL), "explicit null binding releases pause and its own player lock")
	world.bind_player(actor)
	_check(world.run_menu.player == actor and world.run_menu.open_pause(), "new binding can pause again without stale UI")
	await _end()
	_check(not get_tree().paused, "scene release cannot leave the main menu paused")

func _reentry() -> void:
	var storage_before := SaveSystem.menu_transition_failed.get_connections().size()
	var world := await _begin()
	if world == null:
		await _end()
		return
	var actor := world.player
	var menu := world.run_menu
	var controls := menu.get_child_count()
	world.bind_player(null)
	_check(not actor.died.is_connected(menu._on_died), "null binding disconnects the old player")
	world.bind_player(actor)
	for round_index in 2:
		_check(menu.open_pause(), "world can pause before leaving the tree")
		get_tree().root.remove_child(world)
		_check(not get_tree().paused and actor.locks.allows(ControlLocks.ALL),
			"leaving the tree releases the menu pause and lock")
		_check(not actor.died.is_connected(menu._on_died)
			and not SaveSystem.menu_transition_failed.is_connected(menu._show_error),
			"world outside the tree retains no menu subscriptions")
		get_tree().root.add_child(world)
		get_tree().current_scene = world
		# Mirror the scene-change notification that SaveSystem normally receives.
		get_tree().scene_changed.emit()
		await _frames(4)
		_check(SaveSystem._world == world and SaveSystem._player == actor, "reentered world is bound to storage")
		var slot_bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT))
		_check(world.is_world_ready and world.player == actor and menu.player == actor
			and menu.get_child_count() == controls, "reentry preserves world, player and menu controls")
		_check(actor.died.is_connected(menu._on_died)
			and actor.tree_exiting.is_connected(menu._on_player_exiting)
			and SaveSystem.menu_transition_failed.is_connected(menu._show_error),
			"reentry restores death, player exit and storage subscriptions")
		_check(menu.open_pause(), "reentered world can pause")
		for repeat in 2:
			menu.setup(world, actor)
		_check(menu.is_open and get_tree().paused and menu.get_child_count() == controls
			and SaveSystem.menu_transition_failed.get_connections().size() == storage_before + 1,
			"same-player setup preserves pause and binds storage only once")
		menu.message_label.text = ""
		SaveSystem.menu_transition_failed.emit("storage subscription restored")
		_check(menu.message_label.text == "storage subscription restored", "storage notification reaches the reentered menu")
		SaveSystem.active_slot = -1
		menu.return_home()
		await _frames()
		_check(get_tree().current_scene == world and menu.is_open and get_tree().paused
			and menu._message.source_text() == SaveSystem.last_message
			and menu.message_label.text == SaveSystem.display_message.translated()
			and FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT)) == slot_bytes,
			"real failed transition reports its error and preserves pause and saved bytes")
		SaveSystem.active_slot = SLOT
		menu.close()
	actor.status.take_damage(DamageInfo.new(1000.0))
	await _frames(4)
	_check(menu.is_death_screen and menu.overlay.visible and get_tree().paused
		and menu.death_record.size() == 8 and not SaveSystem.has_slot(SLOT),
		"actual death after reentry shows settlement and removes the slot")
	await _end()
	_check(SaveSystem.menu_transition_failed.get_connections().size() == storage_before,
		"released world leaves no storage listener")
	var home := await _menu()
	controls = home.get_child_count()
	for round_index in 2:
		get_tree().root.remove_child(home)
		_check(not CharacterRoster.changed.is_connected(home._refresh_characters)
			and not CharacterRoster.storage_failed.is_connected(home._show_account_error),
			"home outside the tree retains no account listeners")
		get_tree().root.add_child(home)
		get_tree().current_scene = home
		await _frames()
		_check(home.get_child_count() == controls
			and CharacterRoster.changed.is_connected(home._refresh_characters)
			and CharacterRoster.storage_failed.is_connected(home._show_account_error),
			"home reentry restores account listeners without rebuilding controls")
		CharacterRoster.storage_failed.emit("account subscription restored")
		_check(home.message_label.text == "account subscription restored", "account errors reach the reentered home")
	await _end()

func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "fixture file can be opened")
	if file != null:
		file.store_buffer(bytes)
		file.close()

func _settings() -> void:
	var existed := FileAccess.file_exists(SoundSettings.PATH)
	var before := FileAccess.get_file_as_bytes(SoundSettings.PATH) if existed else PackedByteArray()
	var sound_before := SoundSettings.is_enabled()
	if existed:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SoundSettings.PATH))
	_check(SoundSettings.set_enabled(false) == OK and not SoundSettings.is_enabled(), "sound toggle writes settings and mutes the Master bus")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), false)
	_check(SoundSettings.apply_saved().is_empty() and not SoundSettings.is_enabled(), "saved sound setting is applied again after reset")
	_check(SoundSettings.set_enabled(true) == OK and SoundSettings.is_enabled(), "sound can be enabled and persisted")
	for bytes in ["{".to_utf8_buffer(), "{\"version\":2,\"sound_enabled\":false}".to_utf8_buffer(),
		"{\"version\":1,\"sound_enabled\":0}".to_utf8_buffer()]:
		_write(SoundSettings.PATH, bytes)
		_check(not SoundSettings.apply_saved().is_empty() and SoundSettings.set_enabled(false) != OK \
			and SoundSettings.is_enabled() and FileAccess.get_file_as_bytes(SoundSettings.PATH) == bytes,
			"invalid settings retain the bus value and original file")
	if existed:
		_write(SoundSettings.PATH, before)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SoundSettings.PATH))
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), not sound_before)
