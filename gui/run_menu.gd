class_name RunMenu
extends Control

var world: GameWorld
var player: Player
var is_open: bool:
	get: return _owns_pause
var is_death_screen := false
var death_record: Dictionary = {}
var overlay: Control
var title_label: Label
var stats_label: Label
var message_label: Label
var resume_button: Button
var save_button: Button
var home_button: Button
var sound_button: Button
var layout: InterfaceLayout
var pause_panel: Control
var death_panel: Control
var pause_background: TextureRect
var death_banner: TextureRect
var stat_names: Label
var _pause_stats: Label
var _owns_pause := false
var _bindings := SignalBindings.new()
var _storage_bindings := SignalBindings.new()
var _message := InterfaceMessage.new("")

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_text()

func _enter_tree() -> void:
	_restore_bindings()

func _restore_bindings() -> void:
	if not is_inside_tree():
		return
	_storage_bindings.bind(SaveSystem.menu_transition_failed, _show_error)
	if WorldActionContext.is_live(player):
		_bindings.bind(player.died, _on_died)
		_bindings.bind(player.tree_exiting, _on_player_exiting)

func _ready() -> void:
	theme = preload("res://gui/theme/interface.tres")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	overlay = Control.new()
	overlay.name = &"Overlay"
	overlay.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.7)
	overlay.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout = preload("res://gui/interface_layout.tscn").instantiate()
	overlay.add_child(layout)
	pause_panel = Control.new()
	pause_panel.name = &"Pause"
	pause_panel.size = Vector2(160, 211)
	layout.content.add_child(pause_panel)
	pause_background = _art(pause_panel, preload("res://asset/images/gui/portrait/options_menu-sheet0.png"))
	pause_background.position.x = 16
	death_panel = Control.new()
	death_panel.name = &"Settlement"
	death_panel.size = Vector2(318, 245)
	layout.content.add_child(death_panel)
	death_banner = _art(death_panel, preload("res://asset/images/gui/others/dead_screen-sheet0.png"))
	death_banner.position.x = 43
	title_label = _label(death_panel, &"MenuTitle", Rect2(0, 0, 318, 53))
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.hide()
	stat_names = _label(death_panel, &"SettlementText", Rect2(19, 59, 169, 105))
	stats_label = _label(death_panel, &"SettlementText", Rect2(194, 59, 105, 105))
	stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pause_stats = _label(pause_panel, &"PauseStats", Rect2(0, 141, 160, 17))
	_pause_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	home_button = _button(pause_panel, &"Home", Vector2(0, 20), return_home)
	sound_button = _button(pause_panel, &"Sound", Vector2(0, 60), _update_sound_text)
	sound_button.toggle_mode = true
	sound_button.toggled.connect(_toggle_sound)
	save_button = _button(pause_panel, &"Save", Vector2(0, 100), save_game)
	save_button.text = tr("Save game")
	resume_button = _button(pause_panel, &"Resume", Vector2(0, 160), close)
	resume_button.text = tr("Resume")
	message_label = _label(layout.content, &"HintText", Rect2(0, 0, 318, 35))
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.layout_changed.connect(_layout_panels)
	overlay.hide()
	_refresh_text()

func _refresh_text() -> void:
	message_label.text = _message.translated()
	save_button.text = tr("Save game")
	resume_button.text = tr("Resume")
	_update_sound_text()
	title_label.text = tr("You are dead") if is_death_screen else tr("Pause")
	home_button.text = tr("Main menu") if is_death_screen else tr("Save and quit")
	_pause_stats.text = tr("Survived %.1f minutes · Day %d\nZombies killed %d") % [TimeSystem.survival_seconds / 60.0,
		TimeSystem.day_count, Stats.count("zeds_killed")]
	if is_death_screen and not death_record.is_empty():
		var mode_name := tr(GameConfig.MODE_PROFILES[death_record.mode].display_name)
		if death_record.has("breach_wave"):
			mode_name = tr("Breach (Wave %d)") % death_record.breach_wave
		stat_names.text = "\n".join([tr("Experience"), tr("Survived"), tr("Zombies killed"), tr("Bandits killed"),
			tr("Karma"), tr("Difficulty"), tr("Game mode")])
		stats_label.text = "\n".join([str(death_record.experience), tr("%d min · %d days") % [death_record.minutes, death_record.days],
			str(death_record.zombies), str(death_record.bandits), str(death_record.karma),
			tr(MainMenu.DIFFICULTY_NAMES[death_record.difficulty]), mode_name])

func _art(parent: Control, image: Texture2D) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = image
	picture.size = image.get_size()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)
	return picture

func _label(parent: Control, variation: StringName, rectangle: Rect2) -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	label.position = rectangle.position
	label.size = rectangle.size
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _button(parent: Control, button_name: StringName, point: Vector2, action: Callable) -> Button:
	var button := Button.new()
	button.name = button_name
	button.theme_type_variation = &"WoodButton"
	button.position = point
	button.size = Vector2(160, 39)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _layout_panels() -> void:
	pause_panel.position = ((layout.content.size - pause_panel.size) / 2).floor()
	death_panel.position = Vector2(floorf((layout.content.size.x - death_panel.size.x) / 2),
		clampf(floorf(layout.content.size.y / 2 - 77), 0, maxf(layout.content.size.y - death_panel.size.y, 0)))
	if is_death_screen:
		message_label.size.y = 24
		message_label.position = death_panel.position + Vector2(0, 230)
	else:
		message_label.size.y = 35
		message_label.position = pause_panel.position + Vector2(-79, 215)
	message_label.position.y = minf(message_label.position.y, layout.content.size.y - message_label.size.y)

func _update_sound_text() -> void:
	sound_button.text = tr("Sounds on") if sound_button.button_pressed else tr("Sounds off")

func setup(owner_world: GameWorld, actor: Player) -> void:
	if world == owner_world and player == actor and WorldActionContext.is_live(actor):
		_restore_bindings()
		return
	_release_pause()
	_bindings.clear()
	world = owner_world if WorldActionContext.is_live(owner_world) else null
	player = actor if WorldActionContext.is_live(actor) else null
	is_death_screen = false
	death_record.clear()
	if is_instance_valid(overlay):
		overlay.hide()
	_restore_bindings()

func _exit_tree() -> void:
	_release_pause()
	_bindings.clear()
	_storage_bindings.clear()

func _on_player_exiting() -> void:
	setup(world, null)

func _active_world() -> bool:
	return WorldActionContext.is_live(world) and world.is_world_ready \
		and get_tree().current_scene == world and WorldActionContext.is_live(player) and world.player == player

func open_pause() -> bool:
	if not _active_world() or player.status.health <= 0.0 or not player.input_enabled \
			or _owns_pause or get_tree().paused:
		return false
	is_death_screen = false
	_close_other_panels()
	_acquire_pause()
	_refresh_text()
	pause_panel.show()
	death_panel.hide()
	if home_button.get_parent() != pause_panel:
		home_button.reparent(pause_panel, false)
	home_button.position = Vector2(0, 20)
	_set_message("")
	resume_button.show()
	save_button.show()
	sound_button.show()
	sound_button.set_pressed_no_signal(SoundSettings.is_enabled())
	_update_sound_text()
	_layout_panels()
	overlay.show()
	resume_button.grab_focus()
	return true

func close() -> void:
	if is_death_screen:
		return
	overlay.hide()
	_release_pause()

func _acquire_pause() -> void:
	_owns_pause = true
	player.locks.set_locked(self, ControlLocks.ALL, true)
	get_tree().paused = true

func _release_pause() -> void:
	if is_instance_valid(player) and is_instance_valid(player.locks):
		player.locks.remove_lock(self)
	if _owns_pause and is_inside_tree():
		get_tree().paused = false
	_owns_pause = false

func _close_other_panels() -> void:
	world.inventory_ui.close_inventory()
	world.perk_panel.close()
	if WorldActionContext.is_live(world.minimap):
		world.minimap.close()

func save_game() -> Error:
	if not _owns_pause or is_death_screen or not _active_world():
		return ERR_UNAVAILABLE
	var result := SaveSystem.save_slot(SaveSystem.active_slot)
	_set_message(SaveSystem.display_message)
	return result

func return_home() -> void:
	if not _owns_pause or not _active_world():
		return
	SaveSystem.return_to_menu(not is_death_screen)

func _on_died() -> void:
	if not _active_world() or GameConfig.mode_profile.casual_respawn:
		return
	death_record = {"experience": player.progression.display_experience(),
		"minutes": roundi(TimeSystem.survival_seconds / 60.0), "days": TimeSystem.day_count - GameClock.START_DAY,
		"zombies": Stats.count("zeds_killed"), "bandits": Stats.count("bandits_killed"),
		"karma": int(Stats.to_dict().karma) - RunStats.INITIAL_KARMA,
		"difficulty": GameConfig.difficulty, "mode": GameConfig.game_mode}
	if WorldActionContext.is_live(world.breach_controller):
		death_record.breach_wave = world.breach_controller.wave_number
	call_deferred("_show_death")

func _show_death() -> void:
	if not _active_world() or player.status.health > 0.0 or death_record.is_empty():
		return
	_close_other_panels()
	is_death_screen = true
	_acquire_pause()
	_refresh_text()
	pause_panel.hide()
	death_panel.show()
	home_button.reparent(death_panel, false)
	home_button.position = Vector2(79, 180)
	resume_button.hide()
	save_button.hide()
	sound_button.hide()
	_set_message("This run has ended." if not SaveSystem.has_slot(SaveSystem.active_slot) else SaveSystem.display_message)
	_layout_panels()
	overlay.show()
	home_button.grab_focus()

func _show_error(message: String) -> void:
	if _owns_pause:
		_set_message(SaveSystem.display_message if message == SaveSystem.last_message else message)

func _set_message(message: Variant, values: Array = []) -> void:
	_message = message if message is InterfaceMessage else InterfaceMessage.new(message, values)
	message_label.text = _message.translated()

func _toggle_sound(enabled: bool) -> void:
	var result := SoundSettings.set_enabled(enabled)
	if result != OK:
		sound_button.set_pressed_no_signal(SoundSettings.is_enabled())
		_set_message("Could not save sound settings (error %d).", [result])
	_update_sound_text()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return
	if _owns_pause:
		close()
		get_viewport().set_input_as_handled()
	elif open_pause():
		get_viewport().set_input_as_handled()
