class_name CharacterBrowser
extends Control

signal opened_changed(is_open: bool)
signal selected_changed(character_id: int)

const CHARACTER_FRAME_SIZE := Vector2(37, 41)
const SKIN_FRAME_SIZE := Vector2(32, 32)
const SKIN_IDLE_REGION := Rect2(32, 224, 32, 32)
const CHARACTER_FRAME := preload("res://asset/images/gui/main_menu/char_select-sheet0.png")
const CHARACTER_FRAME_LOCKED := preload("res://asset/images/gui/main_menu/char_select-sheet1.png")
const WOOD_BUTTON := preload("res://asset/images/gui/control/menu_btn_wood-sheet0.png")

@onready var panel: NinePatchRect = $Panel
@onready var preview_frame: TextureRect = $Panel/PreviewFrame
@onready var preview: TextureRect = $Panel/Preview
@onready var left_button: TextureButton = $Panel/Left
@onready var right_button: TextureButton = $Panel/Right
@onready var left_label: Label = $Panel/Left/Label
@onready var right_label: Label = $Panel/Right/Label
@onready var title_label: Label = $Panel/Title
@onready var name_label: Label = $Panel/Name
@onready var description_label: Label = $Panel/Description
@onready var back_button: Button = $Panel/Back

var _selected_id := CharacterProfile.WHITE_ID
var _character_ids: Array[int] = []
var _source_texts: Dictionary = {}

var is_open: bool:
	get:
		return visible

var selected: int:
	get:
		return _selected_id - CharacterProfile.WHITE_ID

var selected_id: int:
	get:
		return _selected_id

var item_count: int:
	get:
		return _character_ids.size()

func _ready() -> void:
	theme = preload("res://gui/theme/interface.tres")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	left_button.pressed.connect(_select_previous)
	right_button.pressed.connect(_select_next)
	back_button.pressed.connect(close)
	get_viewport().size_changed.connect(_layout_panel)
	preview_frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_source_texts[title_label] = "Unlocks"
	_source_texts[left_label] = "‹"
	_source_texts[right_label] = "›"
	_source_texts[back_button] = "Back"
	refresh_entries()
	_layout_panel()
	hide()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh_translations()

func _layout_panel() -> void:
	if not is_node_ready():
		return
	panel.position = ((size - panel.size) / 2.0).floor()

func refresh_entries() -> void:
	_character_ids.clear()
	for character_id in range(CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID + 1):
		_character_ids.append(character_id)
	_selected_id = clampi(_selected_id, CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID)
	_refresh_view()

func refresh_translations() -> void:
	for control in _source_texts:
		control.text = tr(_source_texts[control])
	_refresh_view()

func open(character_id: int = CharacterProfile.WHITE_ID) -> void:
	if _character_ids.is_empty():
		refresh_entries()
	_select_id(character_id, false)
	show()
	_layout_panel()
	back_button.grab_focus()
	opened_changed.emit(true)

func popup_centered(_minimum_size := Vector2i.ZERO) -> void:
	open(_selected_id)

func close() -> void:
	if not visible:
		return
	hide()
	opened_changed.emit(false)

func get_panel_rect() -> Rect2:
	return panel.get_global_rect()

func select(index: int) -> void:
	_select_id(CharacterProfile.WHITE_ID + index, true)

func get_selected() -> int:
	return selected

func get_selected_id() -> int:
	return _selected_id

func get_item_id(index: int) -> int:
	return _character_ids[index] if index >= 0 and index < _character_ids.size() else CharacterProfile.WHITE_ID

func get_item_text(index: int) -> String:
	var character_id := get_item_id(index)
	return tr(CharacterRoster.character_name(character_id))

func set_item_text(_index: int, _text: String) -> void:
	_refresh_view()

func _select_previous() -> void:
	_select_id(_selected_id - 1, true)

func _select_next() -> void:
	_select_id(_selected_id + 1, true)

func _select_id(character_id: int, emit_signal: bool) -> void:
	var next_id := clampi(character_id, CharacterProfile.WHITE_ID, CharacterProfile.LAST_ID)
	if next_id == _selected_id and emit_signal:
		_refresh_view()
		return
	_selected_id = next_id
	_refresh_view()
	if emit_signal:
		selected_changed.emit(_selected_id)

func _refresh_view() -> void:
	if not is_node_ready() or _character_ids.is_empty():
		return
	var profile := CharacterProfile.for_id(_selected_id)
	if profile == null:
		return
	var unlocked := CharacterRoster.is_unlocked(_selected_id)
	preview_frame.texture = CHARACTER_FRAME if unlocked else CHARACTER_FRAME_LOCKED
	var skin := AtlasTexture.new()
	skin.atlas = profile.skin
	skin.region = SKIN_IDLE_REGION
	skin.filter_clip = true
	preview.texture = skin
	name_label.text = tr(profile.display_name)
	var state := tr("Unavailable") if not CharacterRoster.is_open(_selected_id) else (tr("Unlocked") if unlocked else tr("Locked"))
	var requirement := CharacterRoster.requirement_message(_selected_id).translated()
	var unavailable := InterfaceMessage.new(CharacterRoster.unavailable_reason(_selected_id)).translated()
	if not unavailable.is_empty():
		requirement += "\n" + unavailable
	description_label.text = tr("%s\n%s") % [state, requirement]
	left_button.disabled = _selected_id <= CharacterProfile.WHITE_ID
	right_button.disabled = _selected_id >= CharacterProfile.LAST_ID

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_left"):
		_select_previous()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_right"):
		_select_next()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
