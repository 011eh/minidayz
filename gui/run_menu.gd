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
var sound_button: CheckButton
var _owns_pause := false
var _bindings := SignalBindings.new()
var _storage_bindings := SignalBindings.new()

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
	overlay = Control.new()
	overlay.name = &"Overlay"
	overlay.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	MenuLayout.backdrop(overlay, Color(0.04, 0.06, 0.07, 0.85))
	var content := MenuLayout.window(overlay, Vector2(560, 500))
	title_label = MenuLayout.label(content, "暂停", 32)
	stats_label = MenuLayout.label(content, "", 18)
	resume_button = MenuLayout.button(content, "Resume", "继续游戏", close)
	save_button = MenuLayout.button(content, "Save", "保存游戏", save_game)
	home_button = MenuLayout.button(content, "Home", "保存并回主菜单", return_home)
	sound_button = CheckButton.new()
	sound_button.text = "声音"
	sound_button.toggled.connect(_toggle_sound)
	content.add_child(sound_button)
	message_label = MenuLayout.label(content, "", 16)
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.add_theme_color_override(&"font_color", Color("e0c785"))
	overlay.hide()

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
	title_label.text = "暂停"
	stats_label.text = "存活 %.1f 分钟 · 第 %d 天\n击杀僵尸 %d" % [TimeSystem.survival_seconds / 60.0,
		TimeSystem.day_count, Stats.count("zeds_killed")]
	message_label.text = ""
	resume_button.show()
	save_button.show()
	home_button.text = "保存并回主菜单"
	sound_button.show()
	sound_button.set_pressed_no_signal(SoundSettings.is_enabled())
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
	message_label.text = SaveSystem.last_message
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
	call_deferred("_show_death")

func _show_death() -> void:
	if not _active_world() or player.status.health > 0.0 or death_record.is_empty():
		return
	_close_other_panels()
	is_death_screen = true
	_acquire_pause()
	title_label.text = "你已死亡"
	stats_label.text = "经验 %d\n存活 %d 分钟 · %d 天\n击杀僵尸 %d · 匪徒 %d\nKarma %d\n难度：%s · 模式：%s" % [
		death_record.experience, death_record.minutes, death_record.days, death_record.zombies,
		death_record.bandits, death_record.karma, MainMenu.DIFFICULTY_NAMES[death_record.difficulty],
		GameConfig.MODE_PROFILES[death_record.mode].display_name]
	resume_button.hide()
	save_button.hide()
	sound_button.hide()
	home_button.text = "回主菜单"
	message_label.text = "本局已结束。" if not SaveSystem.has_slot(SaveSystem.active_slot) else SaveSystem.last_message
	overlay.show()
	home_button.grab_focus()

func _show_error(message: String) -> void:
	if _owns_pause:
		message_label.text = message

func _toggle_sound(enabled: bool) -> void:
	var result := SoundSettings.set_enabled(enabled)
	if result != OK:
		sound_button.set_pressed_no_signal(SoundSettings.is_enabled())
		message_label.text = "声音设置保存失败（错误码 %d）。" % result

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return
	if _owns_pause:
		close()
		get_viewport().set_input_as_handled()
	elif open_pause():
		get_viewport().set_input_as_handled()
