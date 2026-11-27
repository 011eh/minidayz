class_name PerkPanel
extends Control

signal opened_changed(is_open: bool)

const ICON_SHEET := preload("res://asset/images/gui/portrait/gui_perk_icon-sheet0.png")
const ICON_COLUMNS := 5
const ICON_STRIDE := 92
const ICON_SIZE := 90
const DEFAULT_SELECTION := &"metabolism"
const PANEL_SIZE := Vector2(788, 350)
const DISPLAY_ORDER: Array[StringName] = [&"metabolism", &"spotter", &"runner", &"header", &"meleedef", &"meleeatk", &"trunkster", &"agronom", &"sweethome", &"snowborn", &"hamster", &"regen", &"farmer", &"camel", &"hunter", &"eye"]
const STATE_COLORS := {&"learned": Color(0.65, 0.65, 0.65), &"affordable": Color.WHITE, &"locked": Color(1, 1, 1, 0.5)}

var player: Player
var selected := DEFAULT_SELECTION
var buttons: Dictionary[StringName, Button] = {}
var is_open: bool:
	get: return _is_open
var _is_open := false
var _bindings := SignalBindings.new()

@onready var layout: InterfaceLayout = $Layout
@onready var window: PanelContainer = %Window
@onready var grid_scroll: ScrollContainer = %GridScroll
@onready var grid: GridContainer = %Grid
@onready var experience_label: Label = %Experience
@onready var detail_title: Label = %Title
@onready var description_label: Label = %Description
@onready var cost_label: Label = %Cost
@onready var buy_button: Button = %Buy
@onready var close_button: TextureButton = %Close
@onready var learn_audio: AudioStreamPlayer = $LearnAudio

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh()

func _ready() -> void:
	visibility_changed.connect(_sync_open_state)
	close_button.pressed.connect(close)
	layout.layout_changed.connect(_arrange_window)
	grid_scroll.get_h_scroll_bar().theme_type_variation = &"NotebookHScrollBar"
	buy_button.pressed.connect(buy_selected)
	learn_audio.stream = AudioStreams.one_shot(learn_audio.stream)
	setup(player)
	_arrange_window()

func _arrange_window() -> void:
	window.size = Vector2(minf(PANEL_SIZE.x, layout.content.size.x), PANEL_SIZE.y)
	window.position = ((layout.content.size - window.size) / 2).floor()

func _enter_tree() -> void:
	if is_node_ready():
		_connect_player()
		call_deferred("_sync_open_state")

func _exit_tree() -> void:
	_release_open_state()
	_bindings.clear()

func setup(value: Player) -> void:
	# Release the previous player's lock before publishing a new binding.
	_release_open_state()
	_bindings.clear()
	player = value if is_instance_valid(value) and not value.is_queued_for_deletion() else null
	if player == null:
		hide()
	if not is_node_ready():
		return
	_connect_player()
	_build_buttons()
	refresh()
	_sync_open_state()

func _connect_player() -> void:
	if not is_instance_valid(player):
		return
	_bindings.bind(player.progression.experience_changed, _on_experience_changed)
	_bindings.bind(player.progression.perk_learned, _on_perk_learned)
	_bindings.bind(player.progression.perks_reset, refresh)
	_bindings.bind(player.control_permission_changed, refresh)
	_bindings.bind(player.died, close)
	_bindings.bind(player.tree_exiting, _on_player_exiting)

func _build_buttons() -> void:
	for button in buttons.values():
		grid.remove_child(button)
		button.queue_free()
	buttons.clear()
	if not is_instance_valid(player) or player.progression.catalog == null:
		return
	for id in DISPLAY_ORDER:
		var perk := player.progression.catalog.perk(id)
		if perk == null:
			continue
		var button := Button.new()
		button.name = String(id)
		button.custom_minimum_size = Vector2(95, 95)
		button.theme_type_variation = &"PerkIconButton"
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var icon := AtlasTexture.new()
		icon.atlas = ICON_SHEET
		icon.region = Rect2(Vector2(perk.icon_frame % ICON_COLUMNS, perk.icon_frame / ICON_COLUMNS) * ICON_STRIDE + Vector2.ONE, Vector2.ONE * ICON_SIZE)
		button.icon = icon
		button.pressed.connect(select_perk.bind(id))
		button.focus_entered.connect(_reveal_perk.bind(id))
		grid.add_child(button)
		buttons[id] = button

func state_for(id: StringName) -> StringName:
	if not is_instance_valid(player):
		return &"locked"
	if player.progression.has_perk(id):
		return &"learned"
	return &"affordable" if player.progression.can_buy(id) else &"locked"

func refresh() -> void:
	if not is_node_ready():
		return
	var progression: PlayerProgression = player.progression if is_instance_valid(player) else null
	experience_label.text = tr("Experience: %d") % (progression.display_experience() if progression != null else 0)
	for id in buttons:
		var perk := progression.catalog.perk(id)
		var state := state_for(id)
		var button := buttons[id]
		button.tooltip_text = tr(perk.display_name)
		button.theme_type_variation = &"SelectedPerkIconButton" if id == selected else &"PerkIconButton"
		for color_name in [&"icon_normal_color", &"icon_hover_color", &"icon_pressed_color", &"icon_focus_color"]:
			button.add_theme_color_override(color_name, STATE_COLORS[state])
	var chosen := progression.catalog.perk(selected) if progression != null else null
	detail_title.text = tr(chosen.display_name) if chosen != null else tr("Perks")
	description_label.text = tr(chosen.description) if chosen != null else ""
	cost_label.text = tr("Score to unlock: %d") % (progression.next_perk_cost() - ProgressionData.EXPERIENCE_BASELINE) if progression != null else ""
	buy_button.text = tr("Learned") if state_for(selected) == &"learned" else tr("Learn perk")
	buy_button.disabled = not _can_act() or progression == null or not progression.can_buy(selected)

func select_perk(id: StringName) -> void:
	if buttons.has(id):
		selected = id
		refresh()
		if is_visible_in_tree():
			buttons[id].grab_focus()
		_reveal_perk(id)

func _reveal_perk(id: StringName) -> void:
	var button := buttons[id]
	# Round outward because the scroll offset is integral even on fractional canvases.
	grid_scroll.scroll_horizontal = clampi(grid_scroll.scroll_horizontal,
		ceili(button.position.x + button.size.x - grid_scroll.size.x), floori(button.position.x))

func buy_selected() -> void:
	if is_open and _can_act() and player.progression.buy_perk(selected):
		learn_audio.play()
		refresh()

func toggle() -> void:
	if visible:
		close()
	elif _can_act():
		show()
		select_perk(DEFAULT_SELECTION)
		grid_scroll.scroll_horizontal = 0

func close() -> void:
	hide()

func _can_act() -> bool:
	return is_instance_valid(player) and not player.is_queued_for_deletion() and player.is_inside_tree() \
		and player.input_enabled and player.status.health > 0.0 and player.locks.allows(ControlLocks.ITEMS)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_perks") and (is_open or _can_act()):
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _sync_open_state() -> void:
	var value := is_visible_in_tree() and is_instance_valid(player) and player.is_inside_tree() \
		and not player.is_queued_for_deletion() and player.status.health > 0.0
	if _is_open != value:
		_is_open = value
		opened_changed.emit(value)

func _release_open_state() -> void:
	if _is_open:
		_is_open = false
		opened_changed.emit(false)

func _on_player_exiting() -> void:
	close()
	setup(null)

func _on_experience_changed(_value: int) -> void:
	refresh()

func _on_perk_learned(_id: StringName) -> void:
	refresh()
