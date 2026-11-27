extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")

const DIAGNOSTIC_TRANSLATIONS := {
	"Invalid save slot.": "存档槽号无效。",
	"There is no active game to save.": "当前没有可保存的游戏。",
	"Game saved.": "游戏已保存。",
	"The saved configuration could not be restored.": "存档配置无法恢复。",
	"The saved world or player is invalid.": "存档中的世界或玩家记录无效。",
	"The game was closed while loading.": "载入期间游戏已关闭。",
	"The saved world could not be restored.": "存档世界无法恢复。",
	"Game loaded.": "游戏已载入。",
	"The new game configuration is invalid.": "开局配置无效。",
	"The selected mode is unavailable.": "所选模式尚未开放。",
	"The character is locked or requires unavailable features.": "角色尚未解锁或所需玩法未开放。",
	"The game scene could not be created.": "游戏场景无法创建。",
	"The game was closed while starting.": "开局期间游戏已关闭。",
	"World generation failed.": "世界生成失败。",
	"The save format is invalid.": "存档格式无效。",
	"This save version is incompatible. Please start a new game.": "存档版本不兼容，请开始新游戏。",
	"The old save could not be converted.": "旧存档转换失败。",
	"The saved configuration, clock, weather, statistics or world identity is invalid.": "存档配置、时钟、天气、统计或世界标识无效。",
	"The saved player is invalid or already dead.": "存档玩家无效或已经死亡。",
	"The save file could not be read.": "存档文件无法读取。",
	"The save contents are invalid.": "存档内容格式无效。",
	"This action cannot be saved yet. Finish or cancel it before saving.": "此进行中动作尚不能保存，请完成或取消后保存。",
	"Work inside a bunker cannot resume at the entrance. Finish or cancel it before saving.": "地堡中的进行中工作不能在入口续接，请完成或取消后保存。",
	"The action's item source has changed.": "动作的物品来源已改变。",
	"The action's item or portion has changed.": "动作的物品或份量已改变。",
	"The action's ground materials could not be saved.": "动作的地面材料未能保存。",
	"The action target has no stable world identity.": "动作目标没有稳定的世界身份。",
	"The player position, direction or required data is invalid.": "玩家位置、朝向或必要数据无效。",
	"The character identity is invalid.": "角色身份无效。",
	"The held equipment slot is invalid.": "手持装备槽无效。",
	"The fishing random state is invalid.": "钓鱼随机状态无效。",
	"The survival random state is invalid.": "生存随机状态无效。",
	"The pending action format is invalid.": "进行中动作格式无效。",
	"The pending action type is invalid.": "进行中动作类型无效。",
	"The pending consumption item or portion is invalid.": "进行中消费的物品或份量无效。",
	"The inventory items could not be rebuilt.": "库存物品无法重建。",
	"The held equipment is no longer in the inventory.": "手持装备已不在库存中。",
	"The inventory equipment or item ownership is invalid.": "库存装备或物品归属无效。",
	"The survival state or remaining action time is invalid.": "生存状态或动作余量无效。",
	"The experience or perk state is invalid.": "经验或天赋状态无效。",
	"Sound settings could not be read. The original file was preserved.": "声音设置无法读取，保留原文件。",
	"Unavailable: requires travel between islands.": "未开放：需要关卡切换。",
	"Unavailable: requires human survivors and tasks.": "未开放：需要人类幸存者与任务。",
	"This character does not exist.": "角色不存在。",
	"Available by default.": "默认可用。",
	"On Regular or Veteran, the bandit kill requirement is awaiting confirmation.": "普通或老兵难度，匪徒击杀条件待确认。",
	"On Regular or Veteran, equip a Pipe Wrench, a Jacket and a Moto Helmet or Moto Helmet Red together.": "普通或老兵难度，同时装备 Pipe Wrench、Jacket，以及 Moto Helmet 或 Moto Helmet Red。",
	"On Veteran, equip Gorka Pants, a Gorka Jacket and a Gorka Helmet together.": "老兵难度，同时装备 Gorka Pants、Gorka Jacket 和 Gorka Helmet。",
	"On Veteran, reach the lowest karma and then the highest karma in one run.": "老兵难度，在一局中先让声望达到最低，再达到最高。",
	"The character profile version is incompatible.": "角色档案版本不兼容。",
	"The character profile contents are invalid.": "角色档案内容无效。",
	"The character profile could not be read. The original file was preserved.": "角色档案无法读取；保留原文件。",
	"Respawn stopped because the current location could not be left.": "无法退出当前地点，复活已停止。",
	"Respawn stopped because the equipment could not be dropped completely.": "装备无法完整掉落，复活已停止。",
	"There is no valid respawn position on this map.": "地图没有合法的复活位置。",
	"Respawn stopped because the player state could not be restored.": "玩家状态无法恢复，复活已停止。",
	"A persistent world object has no stable path.": "世界持久对象缺少稳定路径。",
	"The saved world state does not match the generated objects.": "世界持久状态与生成对象不匹配。",
	"There is no valid player spawn on this map.": "地图没有合法的玩家出生点。",
	"The saved world state could not be restored.": "存档世界状态无法恢复。",
	"The current world or player state cannot be saved.": "当前世界或玩家状态不能保存。",
	"The surface services cannot be saved right now. Please try again.": "地表服务状态不能保存，请稍后重试。",
	"Structures or crops are being updated. Please save again shortly.": "运行期结构或作物正在提交变更，请稍后保存。",
	"The identity or ownership of dropped player items cannot be saved.": "玩家地面物品的身份或归属不能保存。",
	"Structures or crops cannot be saved right now. Please try again.": "运行期结构或作物状态不能保存，请稍后重试。",
	"Dropped player items cannot be saved right now. Please try again.": "玩家地面物品状态不能保存，请稍后重试。",
	"Vehicles cannot be saved right now. Please try again.": "载具状态不能保存，请稍后重试。",
	"Special locations or airdrops cannot be saved right now. Please try again.": "特殊地点或空投状态不能保存，请稍后重试。",
	"The pending action cannot be saved.": "进行中动作不能保存。",
	"Please wait for respawn to finish before saving.": "玩家复活尚未完成，暂时不能保存。",
	"The world state contains data that cannot be saved.": "世界状态包含无法保存的数据。",
	"The saved player or pending action could not be restored.": "存档玩家或进行中动作无法恢复。",
	"There is no suitable road spawn for a vehicle on this map.": "地图没有可用的直路载具出生位置。",
	"Human opponents and a shrinking battlefield are unavailable.": "人类对手与缩圈战场尚未开放。",
	"Human survivors and tracking tasks are unavailable.": "人类幸存者与追踪任务尚未开放。",
	"Airdrop wave defense is unavailable.": "空投波次防守尚未开放。",
}

const FORMATTED_TRANSLATIONS := {
	"Could not write the save (error %s).": "存档写入失败（错误码 %s）。",
	"The save is missing a complete %s record.": "存档缺少完整的 %s 记录。",
	"Could not delete the ended run (error %s).": "死亡存档无法删除（错误码 %s）。",
	"The save file is corrupt (line %s).": "存档文件损坏（第 %s 行）。",
	"On any difficulty, kill %s regular zombies with any shotgun.": "任意难度，用任意霰弹枪击杀 %s 只普通僵尸。",
	"On any difficulty, start bandaging while bleeding and complete %s bandages.": "任意难度，出血时开始并成功完成绷带包扎 %s 次。",
	"On any difficulty, kill %s zombies with your fists.": "任意难度，用拳头击杀 %s 只僵尸。",
	"On Regular or Veteran, kill %s bandits with a Magnum.": "普通或老兵难度，用 Magnum 击杀 %s 名匪徒。",
	"On Veteran, kill %s armed bandits.": "老兵难度，击杀 %s 名持枪匪徒。",
	"On Veteran, survive until 06:00 on day %s.": "老兵难度，存活到第 %s 天 06:00。",
	"On Veteran, drive both a UAZ and a Volga on island %s.": "老兵难度，在关卡 %s 分别驾驶 UAZ 和 Volga。",
	"On Veteran, complete %s friendly survivor tasks.": "老兵难度，完成 %s 次友方幸存者任务。",
	"Could not write the character profile (error %s). Please try again.": "角色档案写入失败（错误码 %s）；请稍后重试。",
	"Collected %s.": "采集了%s。",
	"I've used %s.": "使用了%s。",
	"I've eaten %s.": "吃了%s。",
	"I've drunk %s.": "喝了%s。",
	"Crafted %s.": "制作了%s。",
}

var _checks := 0
var _errors := 0
var _log := Support.EngineLog.new()

func _initialize() -> void:
	OS.add_logger(_log)
	_run.call_deferred()

func _run() -> void:
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--user-dir", "--operation", "--language"])
	var user_dir := ProjectSettings.globalize_path("user://").replace("\\", "/").trim_suffix("/")
	var allowed := ProjectSettings.globalize_path("res://dev_res/verify/out/").replace("\\", "/")
	if args.has("error") or not args.has("--user-dir") \
			or user_dir != str(args.get("--user-dir", "")).replace("\\", "/").trim_suffix("/") \
			or not user_dir.begins_with(allowed):
		_check(false, "run with an isolated APPDATA and matching --user-dir under verify/out")
		_finish()
		return
	print("LOCALIZATION_USER_DIR=" + user_dir)
	if args.has("--operation"):
		var language: String = args.get("--language", "")
		_check(language in ["en", "zh"], "valid language for independent process")
		if args["--operation"] == "write-preference":
			_check(LanguageSettings.set_language(language) == OK, "write language in an independent process")
		elif args["--operation"] == "read-preference":
			_check(LanguageSettings.apply_saved().is_empty() and TranslationServer.get_locale() == language,
				"fresh process restores saved language")
			var menu = load("res://gui/main_menu.tscn").instantiate()
			root.add_child(menu)
			await _settle()
			_check(menu.continue_button.text == ("继续" if language == "zh" else "Continue"),
				"fresh process opens the normal menu in the saved language")
			menu.queue_free()
			await process_frame
		else:
			_check(false, "unknown independent process operation")
		_finish()
		return
	_check(not FileAccess.file_exists(LanguageSettings.PATH) and not FileAccess.file_exists(LanguageSettings.PATH + ".tmp"),
		"isolated language settings start absent")
	if _errors > 0:
		_finish()
		return
	var sound_sentinel := "{\"version\":1,\"sound_enabled\":false}"
	_write(SoundSettings.PATH, sound_sentinel)
	var profile_sentinel := "{\"unchanged_account\":true}"
	_write("user://profile.json", profile_sentinel)
	for locale in ["zh", "zh_CN", "zh-Hant", "ZH_tw"]:
		_check(LanguageSettings.system_language(locale) == "zh", "Chinese system locale " + locale)
	for locale in ["en_US", "fr", "", "ja"]:
		_check(LanguageSettings.system_language(locale) == "en", "English fallback for system locale " + locale)
	_check(LanguageSettings.apply_saved().is_empty() and TranslationServer.get_locale() == LanguageSettings.system_language(OS.get_locale_language()),
		"missing file uses the system language")
	_check(not FileAccess.file_exists(LanguageSettings.PATH), "following the system does not create a preference")
	_check(LanguageSettings.set_language("en") == OK, "save English preference")
	var saved := FileAccess.get_file_as_bytes(LanguageSettings.PATH)
	TranslationServer.set_locale("zh")
	_check(LanguageSettings.apply_saved().is_empty() and TranslationServer.get_locale() == "en", "saved preference overrides current locale")
	_check(LanguageSettings.set_language("fr") == ERR_INVALID_PARAMETER and FileAccess.get_file_as_bytes(LanguageSettings.PATH) == saved,
		"unsupported language leaves settings intact")
	_check(LanguageSettings.set_language("zh") == OK and str(TranslationServer.translate("New game")) == "新游戏", "Chinese catalog loaded")
	_check(str(TranslationServer.translate("Unknown source text")) == "Unknown source text", "missing key retains source text")
	for invalid in ["{", "[]", "{\"version\":2,\"language\":\"zh\"}",
			"{\"version\":1,\"language\":\"fr\"}", "{\"version\":1,\"language\":true}",
			"{\"version\":1,\"language\":\"en\",\"extra\":true}"]:
		_write(LanguageSettings.PATH, invalid)
		var before := FileAccess.get_file_as_bytes(LanguageSettings.PATH)
		_check(not LanguageSettings.apply_saved().is_empty(), "invalid settings produce a visible error")
		var locale := TranslationServer.get_locale()
		_check(LanguageSettings.set_language("zh") == ERR_INVALID_DATA and TranslationServer.get_locale() == locale,
			"invalid settings reject writes and retain active language")
		_check(FileAccess.get_file_as_bytes(LanguageSettings.PATH) == before, "invalid settings retain original bytes")
	_write(LanguageSettings.PATH, "{\"version\":1,\"language\":\"en\"}")
	LanguageSettings.apply_saved()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.position = Vector2i(-20000, -20000)
	root.size = Vector2i(1280, 720)
	root.gui_embed_subwindows = true
	var menu = load("res://gui/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await _settle()
	menu.seed_input.text = "42"
	var config: Dictionary = menu.selected_config()
	var roster = root.get_node("CharacterRoster")
	var veteran: int = roster.Character.VETERAN
	menu.character_browser.select(veteran - CharacterProfile.WHITE_ID)
	for language in ["zh", "en", "zh", "en"]:
		menu.show_options()
		await _settle()
		await _click(menu.language_button)
		print("LANGUAGE_INPUT expected=%s actual=%s hovered=%s button=%s" % [language, TranslationServer.get_locale(),
			root.gui_get_hovered_control(), menu.language_button.get_global_rect()])
		_check(TranslationServer.get_locale() == language, "mouse language switch to " + language)
		_check(menu.continue_button.text == ("继续" if language == "zh" else "Continue"), "existing home button refreshes")
		_check(menu.difficulty_choice.get_item_text(0) == ("新手" if language == "zh" else "Novice"), "existing difficulty choice refreshes")
		_check(menu.character_browser.name_label.text == ("老兵" if language == "zh" else "Veteran"),
			"existing character browser choice refreshes")
		_check(menu.character_browser.selected_id == veteran, "browser translation preserves the selected character")
		var expected_browser_state := tr("Unavailable") if not roster.is_open(veteran) else (tr("Unlocked") if roster.is_unlocked(veteran) else tr("Locked"))
		_check(menu.character_browser.description_label.text.contains(expected_browser_state),
			"browser status text refreshes")
		_check(menu.language_button.text == ("中文" if language == "zh" else "English"), "language endonym remains readable")
		_check(menu.selected_config() == config and menu.options.visible, "language switch preserves configuration and current page")
		_check(LanguageSettings.apply_saved().is_empty() and TranslationServer.get_locale() == language, "menu language preference persists")
		menu.quit_dialog.popup_centered()
		await _settle()
		_check(menu.quit_dialog.get_node("%Title").text == ("退出" if language == "zh" else "Quit"), "existing dialog title refreshes")
		_check(menu.quit_dialog.cancel_button.text == ("取消" if language == "zh" else "Cancel"), "existing dialog cancel refreshes")
		menu.quit_dialog.hide()
	_check(FileAccess.get_file_as_string(SoundSettings.PATH) == sound_sentinel, "language changes preserve old sound settings bytes")
	_check(FileAccess.get_file_as_string("user://profile.json") == profile_sentinel, "language changes preserve old account bytes")
	_check(not FileAccess.file_exists(LanguageSettings.PATH + ".tmp"), "successful writes leave no temporary file")
	var saved_language := FileAccess.get_file_as_bytes(LanguageSettings.PATH)
	var previous_locale := TranslationServer.get_locale()
	var temporary := ProjectSettings.globalize_path(LanguageSettings.PATH + ".tmp")
	_check(DirAccess.make_dir_absolute(temporary) == OK, "create isolated write failure fixture")
	_check(LanguageSettings.set_language("zh") != OK, "temporary path collision rejects preference write")
	_check(FileAccess.get_file_as_bytes(LanguageSettings.PATH) == saved_language and TranslationServer.get_locale() == previous_locale,
		"failed write preserves previous file and active language")
	_check(DirAccess.remove_absolute(temporary) == OK, "remove isolated failure fixture")
	menu.show_character_details()
	await _settle()
	menu.character_browser.select(veteran - CharacterProfile.WHITE_ID)
	await _settle()
	_check(menu.character_browser.is_open and menu.character_browser.name_label.text == "Veteran",
		"open character browser uses the active language")
	menu.character_browser.close()
	_verify_messages()
	menu.queue_free()
	await process_frame
	await _verify_world_panels()
	_finish()

func _verify_world_panels() -> void:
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
	await _verify_inventory(world)
	var notebook = world.minimap
	var panel = world.perk_panel
	var menu = world.run_menu
	notebook.toggle()
	notebook.select_tab(1)
	notebook._turn_page(1)
	panel.select_perk(&"metabolism")
	var progress_before: Dictionary = actor.progression.to_dict().duplicate(true)
	for language in ["zh", "en"]:
		TranslationServer.set_locale(language)
		await _settle()
		_check(notebook.selected_tab == 1 and notebook.page_index == 1 and notebook.is_open,
			"translation retains the open notebook page")
		_check(notebook.page_title.text == ("玩家状态：饥饿与口渴" if language == "zh" else "PLAYER STATS: HUNGER/THIRST"),
			"existing notebook title refreshes")
		_check(notebook.page_text.text.begins_with("吃食物" if language == "zh" else "Eat food"),
			"existing guide paragraphs refresh")
		_check(notebook.tab_buttons[2].text == ("制作" if language == "zh" else "Crafting"), "notebook tabs refresh")
		_check(panel.detail_title.text == ("新陈代谢" if language == "zh" else "Red+"), "selected perk title refreshes")
		_check(panel.description_label.text == ("出血造成的生命损失减半。" if language == "zh" else "Blood loss from bleeding is halved."),
			"selected perk description refreshes")
		_check(world.experience_hud.experience_label.text.begins_with("经验 " if language == "zh" else "XP "),
			"formatted experience HUD refreshes")
	notebook.close()
	_check(menu.open_pause(), "open pause for runtime translation")
	var locks_before: bool = actor.locks.allows(ControlLocks.ALL)
	for language in ["zh", "en"]:
		TranslationServer.set_locale(language)
		await _settle()
		_check(menu.save_button.text == ("保存游戏" if language == "zh" else "Save game"), "existing save button refreshes")
		_check(menu._pause_stats.text.begins_with("存活 " if language == "zh" else "Survived "), "formatted pause stats refresh")
		_check(menu.home_button.text == ("保存并退出" if language == "zh" else "Save and quit"), "existing pause home button refreshes")
		_check(menu.is_open and paused and actor.locks.allows(ControlLocks.ALL) == locks_before,
			"translation preserves pause and control locks")
	_check(actor.progression.to_dict() == progress_before, "translation preserves progression values")
	menu.close()
	actor.status.health = 0.0
	await _settle()
	_check(menu.is_death_screen and menu.is_open, "death settlement opens normally")
	var record: Dictionary = menu.death_record.duplicate(true)
	for language in ["zh", "en"]:
		TranslationServer.set_locale(language)
		await _settle()
		_check(menu.stat_names.text.begins_with("经验\n存活时间" if language == "zh" else "Experience\nSurvived"),
			"existing settlement headings refresh")
		_check(menu.stats_label.text.contains("分钟" if language == "zh" else "min"), "formatted settlement values refresh")
		_check(menu.death_record == record and menu.is_open and paused, "translation preserves captured death record and pause")
	menu.setup(world, null)
	world.queue_free()
	await process_frame

func _verify_messages() -> void:
	var script = load("res://gui/interface_message.gd")
	var previous_locale := TranslationServer.get_locale()
	var roster = root.get_node("CharacterRoster")
	for language in ["en", "zh"]:
		TranslationServer.set_locale(language)
		for source: String in DIAGNOSTIC_TRANSLATIONS:
			var message = script.new(source)
			_check(message.source_text() == source, "diagnostic retains its English source contract")
			_check(message.translated() == (source if language == "en" else DIAGNOSTIC_TRANSLATIONS[source]),
				"service diagnostic translates completely")
		for template: String in FORMATTED_TRANSLATIONS:
			var message = script.new(template, [5])
			_check(message.source == template and message.arguments == [5],
				"formatted diagnostic preserves its template and value")
			var expected: String = (template if language == "en" else FORMATTED_TRANSLATIONS[template]) % 5
			_check(message.translated() == expected, "formatted diagnostic translates and retains its value")
		for character_id in range(roster.Character.WHITE, roster.Character.AIKA + 1):
			var text = roster.requirement_message(character_id)
			_check(text.source_text() == roster.unlock_requirement(character_id),
				"character requirement preserves its public String result")
			_check(text.translated().begins_with("普通生存模式：" if language == "zh" else "Normal survival: ")
				if character_id > roster.Character.BLACK else text.translated() ==
				("默认可用。" if language == "zh" else "Available by default."),
				"character requirement translates its mode and nested requirement")
		var storage = root.get_node("SaveSystem")
		var previous_message = storage.display_message
		_check(storage.save_slot(-1) == ERR_INVALID_PARAMETER and storage.last_message == "Invalid save slot.",
			"invalid save retains its error code and English String diagnostic")
		_check(storage.display_message.translated() == ("存档槽号无效。" if language == "zh" else "Invalid save slot."),
			"real save error has a translatable display message")
		storage.display_message = previous_message
	_write("user://invalid-message.json", "{\n invalid")
	var invalid := JsonStore.read_record("user://invalid-message.json")
	_check(invalid.error == ERR_PARSE_ERROR and invalid.display_message.arguments == [1],
		"real JSON parse failure retains its error and source line")
	for language in ["zh", "en"]:
		TranslationServer.set_locale(language)
		_check(invalid.display_message.translated() == ("存档文件损坏（第 1 行）。" if language == "zh" else "The save file is corrupt (line 1)."),
			"captured storage diagnostic refreshes its language and line number")
	TranslationServer.set_locale(previous_locale)

func _verify_inventory(world: Node) -> void:
	var actor = world.player
	var ui = world.inventory_ui
	var creator = load("res://item/item_creator.gd")
	var ammunition = creator.create_from_resource(load("res://item/res/number_item/5.45x39_ammo.tres"))
	ammunition.number = 12
	_check(actor.inventory.store_item(ammunition), "store named ammunition for language switching")
	ui.open_inventory()
	await _settle()
	var card: Control
	for gear in [ui.player_slot, ui.clothes_card, ui.pants_card, ui.vest_card, ui.backpack_card]:
		for candidate in gear.item_uis:
			if candidate.item == ammunition:
				card = candidate
	_check(card != null, "ammunition has a real bound inventory card")
	if card == null:
		return
	ui.toggle_item_menu(card, card.global_position, ammunition.get_item_name(), ui.item_actions.create_options(ammunition))
	ui.show_spin_box(ammunition)
	ui.split_dialog.get_node("%SpinBox").value = 3
	var before: Dictionary = actor.inventory.data.to_dict().duplicate(true)
	var callbacks: Array[Callable] = []
	for option in ui.item_menu._options:
		callbacks.append(option.action)
	var recipe = actor.inventory.item_actions.crafting_recipes[0]
	var ingredients: Array = []
	var ground_items: Array[Node] = []
	for component in recipe.components:
		var ingredient = creator.create_from_resource(component.item)
		ingredient.number = component.quantity
		var ground = load("res://item/world_item.gd").create(ingredient)
		world.add_child(ground)
		ground.global_position = actor.global_position
		ground_items.append(ground)
		ingredients.append(ingredient)
	var crafting: Array = ui.item_actions.create_crafting_options(ingredients[0], ingredients[1])
	_check(not crafting.is_empty(), "real recipe provides a crafting option")
	before = actor.inventory.data.to_dict().duplicate(true)
	var log = actor.get_node("FloatingLog")
	log.clear()
	var notifications: Array[String] = []
	var source_notifications: Array = []
	actor.message_requested.connect(func(text: String, tone: StringName): source_notifications.append([text, tone]))
	log.message_shown.connect(func(text: String, _tone: StringName): notifications.append(text))
	actor.show_message("Collected %s.", &"success", ["Canned Bean"])
	var wrappers: Array = log._messages.map(func(entry): return entry.wrapper)
	var clock = root.get_node("TimeSystem")
	var clock_mode: int = clock.process_mode
	clock.process_mode = Node.PROCESS_MODE_DISABLED
	world.time_ui._show_day(7)
	world.time_ui._advance(0.6)
	var hint_elapsed: float = world.time_ui._hint_elapsed
	for language in ["zh", "en", "zh", "en"]:
		TranslationServer.set_locale(language)
		await _settle()
		_check(ui.item_menu.get_node("%Label").text == ("5.45×39 弹药" if language == "zh" else "5.45x39 Ammo"),
			"existing action menu title refreshes")
		_check(ui.item_menu.option_buttons[0].get_child(0).text == ("拆分" if language == "zh" else "Split"),
			"existing action row refreshes")
		_check(ui.split_dialog.get_node("%ItemLabel").text == ("5.45×39 弹药" if language == "zh" else "5.45x39 Ammo"),
			"existing split item name refreshes")
		_check(ui.split_dialog.get_node("%SpinBox").value == 3 and ui.split_dialog.item == ammunition,
			"translation preserves edited quantity and original item")
		_check(actor.inventory.data.to_dict() == before and ui.is_open, "translation preserves inventory and open state")
		for index in callbacks.size():
			_check(ui.item_menu._options[index].action == callbacks[index], "translation preserves captured action callbacks")
		if not crafting.is_empty():
			_check(crafting[0].translated_name() == ("制作布袋" if language == "zh" else "Craft Bag"),
				"real crafting option translates template and result separately")
		_check(str(TranslationServer.translate("I've eaten Raw steak.")) == ("吃了生肉。" if language == "zh" else "I've eaten Raw steak."),
			"complete consumption feedback sentence translates")
		_check(log._messages.size() == wrappers.size() and notifications.size() == 1, "translation does not republish feedback")
		_check(source_notifications == [["Collected Canned Bean.", &"success"]], "player signal preserves the original text, tone and notification count")
		_check(actor.message_text.source_text() == "Collected Canned Bean.", "formatted player notification preserves its String text")
		for index in wrappers.size():
			_check(log._messages[index].wrapper == wrappers[index] and log._messages[index].label.text ==
				("采集了豆子罐头。" if language == "zh" else "Collected Canned Bean."), "active formatted feedback refreshes in place")
		_check(world.time_ui._hint_elapsed == hint_elapsed and world.time_ui.day_label.text == ("第 " if language == "zh" else "Day"),
			"active day hint translates without restarting its cadence")
		world.bunker_host.dialog.set_text("Enter bunker?", "Enter")
		_check(world.bunker_host.dialog.get_node("%Title").text == ("进入地堡？" if language == "zh" else "Enter bunker?"),
			"bunker dialog displays the active language")
	ui.split_dialog.cancel()
	ui.item_menu.close()
	TranslationServer.set_locale("zh")
	await _settle()
	_check(not ui.item_menu.visible and not ui.split_dialog.visible, "closed inventory overlays tolerate language changes")
	ui.close_inventory()
	await _verify_nested_feedback(actor)
	for ground in ground_items:
		ground.queue_free()
	log.clear()
	clock.process_mode = clock_mode

func _verify_nested_feedback(actor: Node) -> void:
	var log = actor.get_node("FloatingLog")
	log.clear()
	var display: Callable = log._show_actor_message
	actor.message_requested.disconnect(display)
	var sources: Array = []
	var nested := func(message: String, tone: StringName) -> void:
		sources.append([message, tone])
		if message == "Collected Canned Bean.":
			actor.show_message("Game saved.", &"info")
	actor.message_requested.connect(nested)
	actor.message_requested.connect(display)
	TranslationServer.set_locale("en")
	actor.show_message("Collected %s.", &"success", ["Canned Bean"])
	_check(sources == [["Collected Canned Bean.", &"success"], ["Game saved.", &"info"]],
		"nested feedback preserves both source signals and tones")
	_check(log._messages.size() == 2, "nested feedback displays both messages once")
	_check(actor.message_text.source == "Collected %s." and actor.message_text.arguments == ["Canned Bean"],
		"outer message context survives synchronous nested feedback")
	var expected := {"en": ["Game saved.", "Collected Canned Bean."], "zh": ["游戏已保存。", "采集了豆子罐头。"]}
	for language in ["zh", "en"]:
		TranslationServer.set_locale(language)
		await _settle()
		for index in mini(log._messages.size(), 2):
			_check(log._messages[index].label.text == expected[language][index],
				"nested and outer feedback retain independent translation templates")
	actor.message_requested.disconnect(nested)
	log.clear()

func _write(path: String, value: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null and file.store_string(value), "write isolated fixture")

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
	for event in _log.take_events():
		_check(false, str(event))
	OS.remove_logger(_log)
	print("LOCALIZATION checks=%d errors=%d" % [_checks, _errors])
	quit(0 if _errors == 0 else 1)
