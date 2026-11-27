class_name MainMenu
extends Control

const DIFFICULTY_NAMES := ["Novice", "Regular", "Veteran"]
const MODE_ORDER := [GameConfig.GameMode.NORMAL, GameConfig.GameMode.CASUAL, GameConfig.GameMode.STALKER,
	GameConfig.GameMode.PUBG, GameConfig.GameMode.VIP, GameConfig.GameMode.GUNNER_ZEDS,
	GameConfig.GameMode.MORE_ZEDS, GameConfig.GameMode.WILDLIFE, GameConfig.GameMode.TARGET_DROP]
const MODE_DETAILS := {
	GameConfig.GameMode.NORMAL: "Normal survival. Character unlocks are available.",
	GameConfig.GameMode.CASUAL: "Novice difficulty. Drop your equipment on death, then respawn with your experience and perks.",
	GameConfig.GameMode.STALKER: "Dangerous locations are radioactive. Watch the radiation meter and use medicine to reduce exposure.",
	GameConfig.GameMode.GUNNER_ZEDS: "Civilian and military spawns become gun-wielding infected after a short delay.",
	GameConfig.GameMode.MORE_ZEDS: "More infected. Survival time does not increase blizzard intensity.",
	GameConfig.GameMode.WILDLIFE: "Civilian and military spawns become wolves, deer and rabbits. More wildlife.",
	GameConfig.GameMode.TARGET_DROP: "Defend the center through repeating infected waves and collect directed airdrops.",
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
var overwrite_dialog: Dialog
var character_browser: CharacterBrowser
var character_details_dialog: CharacterBrowser
var character_details_label: Label
var _pending_config: Dictionary = {}
var _busy := false
var _sound: Button
var _bindings := SignalBindings.new()
var slot := SaveSystem.DEFAULT_SLOT
var layout: InterfaceLayout
var options: VBoxContainer
var quit_dialog: Dialog
var _logo: TextureRect
var _sky: TextureRect
var _city: TextureRect
var _ground: TextureRect
var _new_panel: PanelContainer
var language_button: Button
var _translated_controls: Dictionary = {}
var _message := InterfaceMessage.new("")

const MENU_DIALOG = preload("res://gui/dialog/menu_dialog.tscn")
const CHARACTER_BROWSER = preload("res://gui/character_browser.tscn")
var _character_browser_return_to_new_game := false

func _enter_tree() -> void:
	_bindings.bind(CharacterRoster.changed, _refresh_characters)
	_bindings.bind(CharacterRoster.storage_failed, _show_account_error)

func _ready() -> void:
	var language_message := LanguageSettings.apply_saved()
	theme = preload("res://gui/theme/interface.tres")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var background := ColorRect.new()
	background.color = Color("080202")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout = preload("res://gui/interface_layout.tscn").instantiate()
	add_child(layout)
	_sky = _art(layout.content, "res://asset/images/gui/main_menu/tiledbgmenu_sky_sprite-sheet0.png")
	_city = _art(layout.content, "res://asset/images/gui/main_menu/tiledbgmenu_city_up.png")
	_ground = _art(layout.content, "res://asset/images/gui/main_menu/tiledbgmenu_city_down.png")
	for image in [_sky, _city, _ground]:
		image.stretch_mode = TextureRect.STRETCH_TILE
	_logo = _art(layout.content, "res://asset/images/gui/main_menu/main_menu_logo-sheet0.png")
	home = VBoxContainer.new()
	home.name = &"Home"
	home.theme_type_variation = &"MenuButtons"
	layout.content.add_child(home)
	continue_button = _button(home, "Continue", "Continue", continue_run)
	_button(home, "NewGame", "New game", show_new_game)
	_button(home, "Unlocks", "Unlocks", show_character_details)
	_button(home, "Options", "Options", show_options)
	_button(home, "Quit", "Quit", _request_quit)
	for button in home.get_children():
		button.theme_type_variation = &"MenuWoodButton"
		button.custom_minimum_size.y = 36
	_build_options()
	var settings_message := SoundSettings.apply_saved()
	if not language_message.is_empty():
		settings_message = language_message + ("\n" + settings_message if not settings_message.is_empty() else "")
	_sound.set_pressed_no_signal(SoundSettings.is_enabled())
	_update_sound_text()
	_build_new_game(layout.content)
	_build_character_details()
	message_label = _label(layout.content, "", &"HintText")
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overwrite_dialog = MENU_DIALOG.instantiate()
	add_child(overwrite_dialog)
	overwrite_dialog.configure("New game", "New game", true)
	_label(overwrite_dialog.body, "Starting a new game will replace the current save. Continue?", &"MenuText").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	overwrite_dialog.confirmed.connect(func(_value: Variant): _confirm_start())
	overwrite_dialog.canceled.connect(_cancel_start)
	quit_dialog = MENU_DIALOG.instantiate()
	add_child(quit_dialog)
	quit_dialog.configure("Quit", "Quit", true)
	_label(quit_dialog.body, "Quit the game?", &"MenuText")
	quit_dialog.confirmed.connect(func(_value: Variant): SaveSystem.quit_game())
	for choice in [difficulty_choice, mode_choice, character_choice]:
		var popup: PopupMenu = choice.get_popup()
		popup.about_to_popup.connect(_constrain_choice_popup.bind(popup), CONNECT_DEFERRED)
	layout.layout_changed.connect(_layout_menu)
	_new_panel.resized.connect(_layout_menu)
	_new_panel.minimum_size_changed.connect(_layout_menu)
	refresh_continue()
	show_home()
	show_message(SaveSystem.display_message if not SaveSystem.last_message.is_empty() else settings_message)
	if not CharacterRoster.last_message.is_empty():
		show_message(CharacterRoster.display_message)

func _art(parent: Node, path: String) -> TextureRect:
	var control := TextureRect.new()
	control.texture = load(path)
	control.size = control.texture.get_size()
	control.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(control)
	return control

func _label(parent: Node, value: String, variation := &"MenuText") -> Label:
	var control := Label.new()
	control.text = tr(value)
	if not value.is_empty():
		_translated_controls[control] = value
	control.theme_type_variation = variation
	parent.add_child(control)
	return control

func _button(parent: Node, node_name: String, value: String, callback: Callable) -> Button:
	var control := Button.new()
	control.name = node_name
	control.text = tr(value)
	_translated_controls[control] = value
	control.theme_type_variation = &"WoodButton"
	control.custom_minimum_size = Vector2(160, 39)
	control.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	control.pressed.connect(callback)
	parent.add_child(control)
	return control

func _build_options() -> void:
	options = VBoxContainer.new()
	options.name = &"Options"
	options.theme_type_variation = &"MenuFields"
	layout.content.add_child(options)
	_label(options, "Options", &"MenuTitle").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sound = _button(options, "Sound", "Sound", _update_sound_text)
	_sound.toggle_mode = true
	_sound.toggled.connect(_toggle_sound)
	_label(options, "Language").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	language_button = _button(options, "Language", "English", _toggle_language)
	_update_language_text()
	_button(options, "Back", "Back", show_home)

func _toggle_language() -> void:
	var language := "en" if TranslationServer.get_locale() == "zh" else "zh"
	var result := LanguageSettings.set_language(language)
	if result != OK:
		show_message("Language settings could not be saved (error %d).", [result])
	_update_language_text()

func _update_language_text() -> void:
	language_button.text = tr("Chinese") if TranslationServer.get_locale() == "zh" else tr("English")

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_translations.call_deferred()

func _refresh_translations() -> void:
	for control in _translated_controls:
		control.text = tr(_translated_controls[control])
	_update_sound_text()
	_update_language_text()
	message_label.text = _message.translated()
	for index in DIFFICULTY_NAMES.size():
		difficulty_choice.set_item_text(index, tr(DIFFICULTY_NAMES[index]))
	for index in MODE_ORDER.size():
		var mode: int = MODE_ORDER[index]
		var profile: GameModeProfile = GameConfig.MODE_PROFILES[mode]
		mode_choice.set_item_text(index, tr(profile.display_name) + (tr(" (unavailable)") if not GameConfig.is_mode_open(mode) else ""))
		mode_choice.get_popup().set_item_tooltip(index, InterfaceMessage.new(profile.unavailable_reason).translated())
	seed_input.placeholder_text = tr("Empty for a random map")
	_refresh_characters()
	_mode_selected(mode_choice.selected)
	_layout_menu()

func show_options() -> void:
	if _busy:
		return
	home.hide()
	new_game.hide()
	_new_panel.hide()
	_logo.hide()
	options.show()
	_layout_menu()

func _request_quit() -> void:
	if not _busy:
		quit_dialog.popup_centered()

func _update_sound_text() -> void:
	_sound.text = tr("Sound") + "  " + tr("ON" if SoundSettings.is_enabled() else "OFF")

func _layout_menu() -> void:
	_new_panel.reset_size()
	var available := layout.content.size
	_sky.position = Vector2(-layout.design_margin, floorf(available.y * 0.36))
	_sky.size = Vector2(available.x + layout.design_margin * 2, 106)
	_city.position = Vector2(_sky.position.x, _sky.position.y + 92)
	_city.size = Vector2(_sky.size.x, 300)
	_ground.position = Vector2(_city.position.x, _city.position.y + 300)
	_ground.size = Vector2(_city.size.x, maxf(74, available.y - _ground.position.y + layout.design_margin))
	_logo.position = Vector2(floorf((available.x - 400) / 2), floorf((available.y - 313) / 2))
	home.size = Vector2(160, 180)
	home.position = Vector2(floorf((available.x - 160) / 2), _logo.position.y + 130)
	options.size = Vector2(160, options.get_combined_minimum_size().y)
	options.position = ((available - options.size) / 2).floor()
	_new_panel.position = ((available - _new_panel.size) / 2).floor()
	message_label.position = Vector2(0, 0)
	message_label.size = Vector2(available.x, 30)
	for choice in [difficulty_choice, mode_choice, character_choice]:
		var popup: PopupMenu = choice.get_popup()
		var canvas_scale := get_viewport().get_screen_transform().get_scale().x if popup.is_embedded() else 1.0
		popup.content_scale_factor = layout.art_scale / canvas_scale
		popup.max_size = Vector2i(_choice_popup_bounds(popup).size.floor())
	for dialog in [overwrite_dialog, quit_dialog]:
		dialog.layout.safe_area_override = layout.safe_area_override

func _choice_popup_bounds(popup: PopupMenu) -> Rect2:
	var bounds := layout.content.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, layout.content.size)
	return bounds if popup.is_embedded() else get_viewport().get_screen_transform() * bounds

func _constrain_choice_popup(popup: PopupMenu) -> void:
	var bounds := _choice_popup_bounds(popup)
	popup.position = Vector2i(Vector2(popup.position).clamp(bounds.position.ceil(), (bounds.end - Vector2(popup.size)).floor()))

func _exit_tree() -> void:
	_bindings.clear()

func _build_new_game(parent: Node) -> void:
	new_game = VBoxContainer.new()
	new_game.theme_type_variation = &"MenuFields"
	_new_panel = PanelContainer.new()
	_new_panel.name = &"NewGamePanel"
	_new_panel.theme_type_variation = &"RustPanel"
	_new_panel.custom_minimum_size.x = 486
	parent.add_child(_new_panel)
	_new_panel.add_child(new_game)
	var body := HBoxContainer.new()
	body.theme_type_variation = &"MenuColumns"
	new_game.add_child(body)
	var fields := VBoxContainer.new()
	fields.custom_minimum_size.x = 192
	fields.theme_type_variation = &"MenuFields"
	body.add_child(fields)
	_label(fields, "New game", &"MenuTitle")
	difficulty_choice = _choice(fields, "Difficulty", "Difficulty")
	for index in DIFFICULTY_NAMES.size():
		difficulty_choice.add_item(tr(DIFFICULTY_NAMES[index]), index)
	difficulty_choice.select(GameConfig.Difficulty.REGULAR)
	mode_choice = _choice(fields, "Game mode", "Mode")
	for mode in MODE_ORDER:
		var profile: GameModeProfile = GameConfig.MODE_PROFILES[mode]
		mode_choice.add_item(tr(profile.display_name) + (tr(" (unavailable)") if not GameConfig.is_mode_open(mode) else ""), mode)
		mode_choice.set_item_disabled(mode_choice.item_count - 1, not GameConfig.is_mode_open(mode))
		mode_choice.get_popup().set_item_tooltip(mode_choice.item_count - 1, InterfaceMessage.new(profile.unavailable_reason).translated())
	mode_choice.item_selected.connect(_mode_selected)
	character_choice = _choice(fields, "Character", "Character")
	_refresh_characters()
	character_choice.item_selected.connect(_character_selected)
	_label(fields, "Map seed")
	seed_input = LineEdit.new()
	seed_input.name = &"Seed"
	seed_input.placeholder_text = tr("Empty for a random map")
	seed_input.theme_type_variation = &"MenuInput"
	seed_input.custom_minimum_size.y = 24
	seed_input.max_length = 20
	fields.add_child(seed_input)
	var details := VBoxContainer.new()
	details.custom_minimum_size.x = 238
	details.theme_type_variation = &"MenuFields"
	body.add_child(details)
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(33, 33)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	details.add_child(portrait)
	_button(details, "CharacterDetails", "Unlocks", show_character_details)
	character_label = _label(details, "", &"ItemText")
	character_label.size.x = 238
	character_label.custom_minimum_size.y = 58
	character_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_label = _label(details, "", &"ItemText")
	mode_label.size.x = 238
	mode_label.custom_minimum_size.y = 60
	mode_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	actions.theme_type_variation = &"MenuColumns"
	new_game.add_child(actions)
	start_button = _button(actions, "Start", "Play", request_start)
	_button(actions, "Back", "Back", show_home)
	_mode_selected(0)
	_character_selected(0)

func _choice(parent: Node, title: String, node_name: String) -> OptionButton:
	_label(parent, title)
	var control := OptionButton.new()
	control.name = node_name
	control.custom_minimum_size.y = 24
	control.fit_to_longest_item = false
	control.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	control.theme_type_variation = &"MenuChoice"
	parent.add_child(control)
	return control

func refresh_continue() -> void:
	continue_button.disabled = _busy or not SaveSystem.has_slot(slot)

func _show_account_error(value: String) -> void:
	show_message(CharacterRoster.display_message if value == CharacterRoster.last_message else value)

func show_message(value: Variant, values: Array = []) -> void:
	_message = value if value is InterfaceMessage else InterfaceMessage.new(value, values)
	if is_instance_valid(message_label):
		message_label.text = _message.translated()

func show_home() -> void:
	if _busy:
		return
	home.show()
	_logo.show()
	options.hide()
	new_game.hide()
	_new_panel.hide()
	character_browser.hide()
	_layout_menu()
	_pending_config.clear()
	refresh_continue()

func show_new_game() -> void:
	if _busy:
		return
	home.hide()
	_logo.hide()
	options.hide()
	new_game.show()
	_new_panel.show()
	character_browser.hide()
	_layout_menu()
	show_message("")
	_refresh_characters()

func _mode_selected(_index: int) -> void:
	var mode := mode_choice.get_selected_id()
	var profile: GameModeProfile = GameConfig.MODE_PROFILES[mode]
	var difficulty := profile.starting_difficulty()
	difficulty_choice.disabled = difficulty >= 0
	if difficulty >= 0:
		difficulty_choice.select(difficulty)
	mode_label.text = InterfaceMessage.new(profile.unavailable_reason).translated() if not profile.unavailable_reason.is_empty() else tr(MODE_DETAILS.get(mode, ""))
	if mode != GameConfig.GameMode.NORMAL:
		mode_label.text += "\n" + tr("Seeded modes do not unlock characters.")

func _refresh_characters() -> void:
	if not is_instance_valid(character_choice):
		return
	var selected := character_choice.get_selected_id()
	if not CharacterRoster.can_select(selected):
		selected = CharacterRoster.preferred_character()
	character_choice.clear()
	for id in range(CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID + 1):
		var reason := CharacterRoster.unavailable_reason(id)
		var suffix := tr(" (unavailable)") if not reason.is_empty() else (tr(" (locked)") if not CharacterRoster.is_unlocked(id) else "")
		character_choice.add_item(tr(CharacterRoster.character_name(id)) + suffix, id)
		character_choice.set_item_disabled(id - CharacterProfile.WHITE_ID, not CharacterRoster.can_select(id))
		character_choice.get_popup().set_item_tooltip(id - CharacterProfile.WHITE_ID,
			_character_unlock_text(id) if not CharacterRoster.can_select(id) else "")
	character_choice.select(selected - CharacterProfile.WHITE_ID if CharacterRoster.can_select(selected) else 0)
	if is_instance_valid(character_label):
		_character_selected(character_choice.selected)
	if is_instance_valid(character_browser):
		character_browser.refresh_translations()

func _character_unlock_text(id: int) -> String:
	var text := CharacterRoster.requirement_message(id).translated()
	var reason := InterfaceMessage.new(CharacterRoster.unavailable_reason(id)).translated()
	return text + ("\n" + reason if not reason.is_empty() else "")

func _build_character_details() -> void:
	character_browser = CHARACTER_BROWSER.instantiate()
	character_details_dialog = character_browser
	layout.content.add_child(character_browser)
	layout.layout_changed.connect(character_browser._layout_panel)
	character_details_label = character_browser.description_label
	character_browser.opened_changed.connect(_character_browser_opened_changed)

func show_character_details() -> void:
	if _busy:
		return
	_character_browser_return_to_new_game = new_game.visible
	home.hide()
	options.hide()
	new_game.hide()
	_new_panel.hide()
	_logo.hide()
	character_browser.open(character_choice.get_selected_id())

func _character_browser_opened_changed(opened: bool) -> void:
	if opened or _busy:
		return
	if _character_browser_return_to_new_game:
		show_new_game()
	else:
		show_home()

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
		items.append(tr(String(entry.item_type.item_name)) + (" ×%d" % entry.quantity if entry.quantity > 1 else ""))
	character_label.text = tr("%s\nStarting items: %s") % [tr(profile.display_name), ", ".join(items)]
	if not profile.perks.is_empty():
		var perks: PackedStringArray = []
		var catalog: PerkCatalog = load("res://progression/perk_catalog.tres")
		for perk_id in profile.perks:
			perks.append(tr(catalog.perk(perk_id).display_name))
		character_label.text += "\n" + tr("Starting perks: %s") % ", ".join(perks)

func selected_config() -> Dictionary:
	var seed_text := seed_input.text.strip_edges()
	if not seed_text.is_empty() and not SaveRecord.integer_text(seed_text):
		show_message("Map seed must be a valid 64-bit integer.")
		return {}
	var mode := mode_choice.get_selected_id()
	var id := character_choice.get_selected_id()
	if not GameConfig.is_mode_open(mode) or not CharacterRoster.can_select(id):
		show_message("The selected mode or character is unavailable.")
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
		show_message("The selected mode or character is no longer available.")
		_pending_config.clear()
		return
	var preference_result := CharacterRoster.remember_character(int(_pending_config.character_id))
	if preference_result != OK:
		show_message("Character preference could not be saved (error %d). Please try again.", [preference_result])
		return
	_busy = true
	start_button.disabled = true
	show_message("Generating world…")
	SaveSystem.start_new_run(_pending_config, slot)

func continue_run() -> void:
	if _busy or not SaveSystem.has_slot(slot):
		return
	_busy = true
	refresh_continue()
	show_message("Loading…")
	SaveSystem.load_slot(slot)

func _toggle_sound(enabled: bool) -> void:
	var result := SoundSettings.set_enabled(enabled)
	if result != OK:
		_sound.set_pressed_no_signal(SoundSettings.is_enabled())
		show_message("Sound settings could not be saved (error %d).", [result])
	_update_sound_text()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and (new_game.visible or options.visible) and not _busy:
		show_home()
		get_viewport().set_input_as_handled()
