class_name MainMenu
extends Control

const DIFFICULTY_NAMES := ["新手", "普通", "老兵"]
const MODE_ORDER := [GameConfig.GameMode.NORMAL, GameConfig.GameMode.CASUAL, GameConfig.GameMode.STALKER,
	GameConfig.GameMode.PUBG, GameConfig.GameMode.VIP, GameConfig.GameMode.GUNNER_ZEDS,
	GameConfig.GameMode.MORE_ZEDS, GameConfig.GameMode.WILDLIFE, GameConfig.GameMode.TARGET_DROP]
const MODE_DETAILS := {
	GameConfig.GameMode.NORMAL: "普通生存。可达成角色解锁条件。",
	GameConfig.GameMode.CASUAL: "新手难度。死亡丢下装备，随后复活，保留经验与天赋。",
	GameConfig.GameMode.STALKER: "危险地点有辐射。留意辐射读数，使用药品降低辐射。",
	GameConfig.GameMode.GUNNER_ZEDS: "平民和军队出生点在开局等待后改为持枪僵尸。",
	GameConfig.GameMode.MORE_ZEDS: "僵尸密度提高，存活时间不触发暴风雪升级。",
	GameConfig.GameMode.WILDLIFE: "平民和军队出生点改为狼、鹿与兔，动物密度提高。",
}

var continue_button: Button
var start_button: Button
var difficulty_choice: OptionButton
var mode_choice: OptionButton
var character_choice: OptionButton
var seed_input: LineEdit
var message_label: Label
var mode_label: Label
var character_label: Label
var portrait: TextureRect
var home: VBoxContainer
var new_game: VBoxContainer
var overwrite_dialog: ConfirmationDialog
var character_browser: OptionButton
var character_details_dialog: AcceptDialog
var character_details_label: Label
var _pending_config: Dictionary = {}
var _busy := false
var _sound: CheckButton
var _bindings := SignalBindings.new()
var slot := SaveSystem.DEFAULT_SLOT

func _enter_tree() -> void:
	_bindings.bind(CharacterRoster.changed, _refresh_characters)
	_bindings.bind(CharacterRoster.storage_failed, show_message)

func _ready() -> void:
	MenuLayout.backdrop(self, Color("101719"))
	var content := MenuLayout.window(self, Vector2(840, 540))
	MenuLayout.label(content, "MINIDAYZ", 40)
	MenuLayout.label(content, "生存 · 探索 · 留存", 16)
	home = VBoxContainer.new()
	home.add_theme_constant_override(&"separation", 12)
	content.add_child(home)
	continue_button = MenuLayout.button(home, "Continue", "继续游戏", continue_run)
	MenuLayout.button(home, "NewGame", "新游戏", show_new_game)
	_sound = CheckButton.new()
	_sound.text = "声音"
	home.add_child(_sound)
	var settings_message := SoundSettings.apply_saved()
	_sound.set_pressed_no_signal(SoundSettings.is_enabled())
	_sound.toggled.connect(_toggle_sound)
	MenuLayout.button(home, "Quit", "退出", SaveSystem.quit_game)
	_build_new_game(content)
	_build_character_details()
	message_label = MenuLayout.label(content, "", 16)
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.custom_minimum_size.y = 44
	message_label.add_theme_color_override(&"font_color", Color("e0c785"))
	overwrite_dialog = ConfirmationDialog.new()
	overwrite_dialog.title = "开始新游戏"
	overwrite_dialog.dialog_text = "新游戏将替换当前存档。是否继续？"
	overwrite_dialog.ok_button_text = "开始新游戏"
	overwrite_dialog.cancel_button_text = "取消"
	add_child(overwrite_dialog)
	overwrite_dialog.confirmed.connect(_confirm_start)
	overwrite_dialog.canceled.connect(_cancel_start)
	refresh_continue()
	show_home()
	show_message(SaveSystem.last_message if not SaveSystem.last_message.is_empty() else settings_message)
	if not CharacterRoster.last_message.is_empty():
		show_message(CharacterRoster.last_message)

func _exit_tree() -> void:
	_bindings.clear()

func _build_new_game(parent: Node) -> void:
	new_game = VBoxContainer.new()
	new_game.add_theme_constant_override(&"separation", 8)
	parent.add_child(new_game)
	var body := HBoxContainer.new()
	body.add_theme_constant_override(&"separation", 28)
	new_game.add_child(body)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(fields)
	MenuLayout.label(fields, "新游戏", 24)
	difficulty_choice = _choice(fields, "难度", "Difficulty")
	for index in DIFFICULTY_NAMES.size():
		difficulty_choice.add_item(DIFFICULTY_NAMES[index], index)
	difficulty_choice.select(GameConfig.Difficulty.REGULAR)
	mode_choice = _choice(fields, "模式", "Mode")
	for mode in MODE_ORDER:
		var profile: GameModeProfile = GameConfig.MODE_PROFILES[mode]
		mode_choice.add_item(profile.display_name + ("（未开放）" if not GameConfig.is_mode_open(mode) else ""), mode)
		mode_choice.set_item_disabled(mode_choice.item_count - 1, not GameConfig.is_mode_open(mode))
		mode_choice.get_popup().set_item_tooltip(mode_choice.item_count - 1, profile.unavailable_reason)
	mode_choice.item_selected.connect(_mode_selected)
	character_choice = _choice(fields, "角色", "Character")
	_refresh_characters()
	character_choice.item_selected.connect(_character_selected)
	MenuLayout.label(fields, "地图种子", 16)
	seed_input = LineEdit.new()
	seed_input.name = &"Seed"
	seed_input.placeholder_text = "留空随机；输入整数复用地图"
	seed_input.max_length = 20
	fields.add_child(seed_input)
	var details := VBoxContainer.new()
	details.custom_minimum_size.x = 360
	body.add_child(details)
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(96, 96)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	details.add_child(portrait)
	MenuLayout.button(details, "CharacterDetails", "查看角色解锁条件", show_character_details)
	character_label = MenuLayout.label(details, "", 16)
	character_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_label = MenuLayout.label(details, "", 16)
	mode_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	new_game.add_child(actions)
	start_button = MenuLayout.button(actions, "Start", "开始游戏", request_start)
	MenuLayout.button(actions, "Back", "返回", show_home)
	_mode_selected(0)
	_character_selected(0)

func _choice(parent: Node, title: String, node_name: String) -> OptionButton:
	MenuLayout.label(parent, title, 16)
	var control := OptionButton.new()
	control.name = node_name
	control.custom_minimum_size.y = 34
	parent.add_child(control)
	return control

func refresh_continue() -> void:
	continue_button.disabled = _busy or not SaveSystem.has_slot(slot)

func show_message(value: String) -> void:
	if is_instance_valid(message_label):
		message_label.text = value

func show_home() -> void:
	if _busy:
		return
	home.show()
	new_game.hide()
	_pending_config.clear()
	refresh_continue()

func show_new_game() -> void:
	if _busy:
		return
	home.hide()
	new_game.show()
	show_message("")
	_refresh_characters()

func _mode_selected(_index: int) -> void:
	var mode := mode_choice.get_selected_id()
	var profile: GameModeProfile = GameConfig.MODE_PROFILES[mode]
	var difficulty := profile.starting_difficulty()
	difficulty_choice.disabled = difficulty >= 0
	if difficulty >= 0:
		difficulty_choice.select(difficulty)
	mode_label.text = profile.unavailable_reason if not profile.unavailable_reason.is_empty() else MODE_DETAILS.get(mode, "")
	if mode != GameConfig.GameMode.NORMAL:
		mode_label.text += "\n种子模式不解锁角色。"

func _refresh_characters() -> void:
	if not is_instance_valid(character_choice):
		return
	var selected := character_choice.get_selected_id()
	if not CharacterRoster.can_select(selected):
		selected = CharacterRoster.preferred_character()
	character_choice.clear()
	for id in range(CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID + 1):
		var reason := CharacterRoster.unavailable_reason(id)
		var suffix := "（未开放）" if not reason.is_empty() else ("（未解锁）" if not CharacterRoster.is_unlocked(id) else "")
		character_choice.add_item(CharacterRoster.character_name(id) + suffix, id)
		character_choice.set_item_disabled(id - CharacterProfile.WHITE_ID, not CharacterRoster.can_select(id))
		character_choice.get_popup().set_item_tooltip(id - CharacterProfile.WHITE_ID,
			_character_unlock_text(id) if not CharacterRoster.can_select(id) else "")
	character_choice.select(selected - CharacterProfile.WHITE_ID if CharacterRoster.can_select(selected) else 0)
	if is_instance_valid(character_label):
		_character_selected(character_choice.selected)
	if is_instance_valid(character_browser):
		_refresh_character_details(character_browser.selected)

func _character_unlock_text(id: int) -> String:
	var text := CharacterRoster.unlock_requirement(id)
	var reason := CharacterRoster.unavailable_reason(id)
	return text + ("\n" + reason if not reason.is_empty() else "")

func _build_character_details() -> void:
	character_details_dialog = AcceptDialog.new()
	character_details_dialog.title = "角色解锁条件"
	character_details_dialog.ok_button_text = "关闭"
	add_child(character_details_dialog)
	character_details_dialog.get_label().hide()
	var content := VBoxContainer.new()
	content.add_theme_constant_override(&"separation", 16)
	content.custom_minimum_size = Vector2(520, 160)
	character_details_dialog.add_child(content)
	character_browser = _choice(content, "查看角色", "CharacterBrowser")
	for id in range(CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID + 1):
		character_browser.add_item(CharacterRoster.character_name(id), id)
	character_browser.item_selected.connect(_refresh_character_details)
	character_details_label = MenuLayout.label(content, "", 18)
	character_details_label.custom_minimum_size.x = 520
	character_details_label.custom_maximum_size.x = 520
	character_details_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func show_character_details() -> void:
	if _busy:
		return
	character_browser.select(character_choice.get_selected_id() - CharacterProfile.WHITE_ID)
	_refresh_character_details(character_browser.selected)
	character_details_dialog.popup_centered(Vector2i(560, 240))

func _refresh_character_details(_index: int) -> void:
	var id := character_browser.get_selected_id()
	var state := "未开放" if not CharacterRoster.is_open(id) else ("已解锁" if CharacterRoster.is_unlocked(id) else "未解锁")
	character_details_label.text = "%s（%s）\n%s" % [CharacterRoster.character_name(id), state, _character_unlock_text(id)]

func _character_selected(_index: int) -> void:
	var profile := CharacterProfile.for_id(character_choice.get_selected_id())
	if profile == null:
		return
	var texture := AtlasTexture.new()
	texture.atlas = profile.skin
	texture.region = Rect2(0, 0, 32, 32)
	portrait.texture = texture
	var items: PackedStringArray = []
	for entry in profile.starting_items:
		items.append(String(entry.item_type.item_name) + (" ×%d" % entry.quantity if entry.quantity > 1 else ""))
	character_label.text = "%s\n初始物品：%s" % [profile.display_name, "、".join(items)]
	if not profile.perks.is_empty():
		character_label.text += "\n初始天赋：" + ", ".join(profile.perks)

func selected_config() -> Dictionary:
	var seed_text := seed_input.text.strip_edges()
	if not seed_text.is_empty() and not SaveRecord.integer_text(seed_text):
		show_message("地图种子必须是有效的64位整数。")
		return {}
	var mode := mode_choice.get_selected_id()
	var id := character_choice.get_selected_id()
	if not GameConfig.is_mode_open(mode) or not CharacterRoster.can_select(id):
		show_message("所选模式或角色尚未开放。")
		return {}
	var difficulty: int = GameConfig.MODE_PROFILES[mode].starting_difficulty()
	return {"difficulty": difficulty if difficulty >= 0 else difficulty_choice.get_selected_id(), "game_mode": mode,
		"map_seed": "0" if seed_text.is_empty() else seed_text, "level": 0,
		"density": GameConfig.SurvivalDensity.START, "character_id": id}

func request_start() -> void:
	if _busy:
		return
	_pending_config = selected_config()
	if _pending_config.is_empty():
		return
	if SaveSystem.has_slot(slot):
		overwrite_dialog.popup_centered()
	else:
		_confirm_start()

func _cancel_start() -> void:
	_pending_config.clear()

func _confirm_start() -> void:
	if _busy or _pending_config.is_empty():
		return
	if not GameConfig.is_mode_open(int(_pending_config.game_mode)) or not CharacterRoster.can_select(int(_pending_config.character_id)):
		show_message("所选模式或角色已不可用。")
		_pending_config.clear()
		return
	var preference_result := CharacterRoster.remember_character(int(_pending_config.character_id))
	if preference_result != OK:
		show_message("角色选择保存失败（错误码 %d）；请重试。" % preference_result)
		return
	_busy = true
	start_button.disabled = true
	show_message("正在生成世界…")
	SaveSystem.start_new_run(_pending_config, slot)

func continue_run() -> void:
	if _busy or not SaveSystem.has_slot(slot):
		return
	_busy = true
	refresh_continue()
	show_message("正在载入…")
	SaveSystem.load_slot(slot)

func _toggle_sound(enabled: bool) -> void:
	var result := SoundSettings.set_enabled(enabled)
	if result != OK:
		_sound.set_pressed_no_signal(SoundSettings.is_enabled())
		show_message("声音设置保存失败（错误码 %d）。" % result)

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and new_game.visible and not _busy:
		show_home()
		get_viewport().set_input_as_handled()
