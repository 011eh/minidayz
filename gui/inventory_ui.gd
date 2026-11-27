extends Control
class_name InventoryUI

signal opened_changed(is_open: bool)

const EQUIPMENT_TYPE = PlayerInventory.EquipmentType
const PickPileUI = preload('res://gui/pick_pile_item_ui.tscn')
const ItemMenuScene = preload('res://gui/item_ui_menu.tscn')
const PANEL_HOTSPOT := Vector2(181, 146)

var player: Player
var item_actions: ItemActions.Context
var pick_pile_ui_dict: Dictionary[Area2D, PickPileItemUI] = {}
var is_open: bool:
	get:
		return _is_open
var _is_open := false
var _player_bindings := SignalBindings.new()
var _split_source: ItemSlotRef
var _split_generation := -1
@onready var layout: InterfaceLayout = $Layout
@onready var panel: TextureRect = %Panel
@onready var item_menu: ItemUIMenu = ItemMenuScene.instantiate()
# Cached: a freed InventoryUI releases its unique names before exit-tree callbacks run.
@onready var split_dialog := %SplitItemDialog as SplitItemDialog
@onready var player_slot := %PlayerSlot as GearUI
@onready var clothes_card := %ClothesCard as GearUI
@onready var pants_card := %PantsCard as GearUI
@onready var vest_card := %VestCard as GearUI
@onready var backpack_card := %BackpackCard as GearUI
@onready var helmet_card := %HelmetCard as ItemCardUI
@onready var main_weapon_card := %MainWeaponCard as ItemCardUI
@onready var pistol_card := %PistolCard as ItemCardUI
@onready var melee_weapon_card := %MeleeWeaponCard as ItemCardUI
@onready var pick_pile_item_ui := %PickPileItems
@onready var equip_area := %EquipArea as InventoryDropZone
@onready var knife_equip_area := %MeleeDropArea as InventoryDropZone

func _ready() -> void:
	for card in [clothes_card, pants_card, vest_card, backpack_card, helmet_card,
			main_weapon_card, pistol_card, melee_weapon_card]:
		card.visible = false
	split_dialog.visible = false
	split_dialog.confirmed.connect(_confirm_split)
	split_dialog.canceled.connect(_clear_split_request)
	item_menu.close()
	add_child(item_menu)
	visibility_changed.connect(_sync_open_state)
	for gear_ui in [player_slot, clothes_card, pants_card, vest_card, backpack_card]:
		gear_ui.item_ui_dropped.connect(handle_item_ui_dropped)
		for item_ui in gear_ui.item_uis:
			item_ui.item_clicked.connect(toggle_item_menu)
			item_ui.item_ui_dropped.connect(handle_item_ui_dropped)
	for card in [helmet_card, main_weapon_card, pistol_card, melee_weapon_card]:
		card.item_clicked.connect(toggle_item_menu)
	panel.set_drag_forwarding(Callable(), _can_drop_data, _drop_data)
	layout.layout_changed.connect(_position_panel)
	_position_panel()

func _position_panel() -> void:
	# The inventory art hotspot lies below its geometric center.
	panel.position = (layout.content.size * 0.5 - PANEL_HOTSPOT).floor()

func _enter_tree() -> void:
	call_deferred("_sync_open_state")

func setup(value: Player) -> void:
	if is_instance_valid(value) and not value.is_queued_for_deletion() and player == value:
		return
	_release_open_state()
	if item_actions != null:
		item_actions.release()
	_disconnect_player_signals()
	for ui in pick_pile_ui_dict.values():
		if is_instance_valid(ui):
			pick_pile_item_ui.remove_child(ui)
			ui.queue_free()
	pick_pile_ui_dict.clear()
	item_menu.close()
	split_dialog.visible = false
	split_dialog.item = null
	_clear_split_request()
	player = value if is_instance_valid(value) and not value.is_queued_for_deletion() else null
	item_actions = null
	equip_area.item_actions = null
	knife_equip_area.item_actions = null
	if player == null:
		for card in [player_slot, clothes_card, pants_card, vest_card, backpack_card, helmet_card,
				main_weapon_card, pistol_card, melee_weapon_card]:
			card.item_actions = null
			card.slot_ref = null
			if card is GearUI:
				card.update_gear_ui(null)
				for item_ui in card.item_uis:
					item_ui.item_actions = null
			else:
				card.update_item_ui(null)
		return
	var inventory := player.inventory
	item_actions = inventory.item_actions.create_context(self)
	equip_area.item_actions = item_actions
	knife_equip_area.item_actions = item_actions
	_connect_player_signal(item_actions.split_requested, show_spin_box)
	_connect_player_signal(player.control_permission_changed, _on_control_permission_changed)
	if is_instance_valid(player.floating_log):
		_connect_player_signal(opened_changed, Callable(player.floating_log, "set_inventory_open"))
		player.floating_log.call("set_inventory_open", is_open)
	if is_instance_valid(player.deploy_controller):
		_connect_player_signal(player.deploy_controller.inventory_close_requested, close_inventory)
		_connect_player_signal(player.deploy_controller.inventory_open_requested, open_inventory)
		_connect_player_signal(opened_changed, Callable(player.deploy_controller, "set_inventory_open"))
	if is_instance_valid(player.plant_controller):
		_connect_player_signal(player.plant_controller.inventory_close_requested, close_inventory)
	for card in [player_slot, clothes_card, pants_card, vest_card, backpack_card, helmet_card,
			main_weapon_card, pistol_card, melee_weapon_card]:
		card.item_actions = item_actions
		card.slot_ref = ItemSlotRef.equipment(inventory, card.equipment_type)
		if card is GearUI:
			for item_ui in card.item_uis:
				item_ui.item_actions = item_actions
	_connect_player_signal(inventory.slot_item_changed, update_inventory_ui)
	_connect_player_signal(inventory.data_replaced, _on_data_replaced)
	_connect_player_signal(player.detection_area.area_entered, _on_area_entered)
	_connect_player_signal(player.detection_area.area_exited, _on_area_exited)
	for type in range(inventory.equipment_slots.size()):
		update_inventory_ui(type, inventory.equipment_slots[type])
	for area in player.detection_area.get_overlapping_areas():
		_on_area_entered(area)
	_sync_open_state()

func _exit_tree() -> void:
	_release_open_state()

func close_inventory() -> void:
	_close_item_interactions()
	visible = false
	_sync_open_state()

func open_inventory() -> void:
	if item_actions != null and item_actions.can_act():
		visible = true
		_sync_open_state()

func toggle_inventory() -> void:
	if item_actions != null and item_actions.can_act():
		visible = not visible
		_close_item_interactions()

func _release_open_state() -> void:
	if _is_open:
		_is_open = false
		opened_changed.emit(false)

func _connect_player_signal(source: Signal, callback: Callable) -> void:
	_player_bindings.bind(source, callback)

func _disconnect_player_signals() -> void:
	_player_bindings.clear()

func _on_area_entered(area: Area2D) -> void:
	if not area is ItemPickupInteraction \
			or not area.owner is WorldItem or area.owner.instance == null or area.owner.instance.resource == null or pick_pile_ui_dict.has(area):
		return
	var ui := PickPileUI.instantiate() as PickPileItemUI
	pick_pile_item_ui.add_child(ui)
	ui.item_actions = item_actions
	ui.slot_ref = ItemSlotRef.ground(area.owner)
	ui.update_item_ui(area.owner.instance)
	pick_pile_ui_dict[area] = ui

func _on_area_exited(area: Area2D) -> void:
	if not area is ItemPickupInteraction:
		return
	var ui := pick_pile_ui_dict.get(area) as PickPileItemUI
	if is_instance_valid(ui):
		ui.queue_free()
	pick_pile_ui_dict.erase(area)

func update_inventory_ui(equipment_type: PlayerInventory.EquipmentType, item: Item) -> void:
	match equipment_type:
		EQUIPMENT_TYPE.PLAYER_SLOT:
			player_slot.update_gear_ui(item)
		EQUIPMENT_TYPE.CLOTHES:
			clothes_card.update_gear_ui(item)
		EQUIPMENT_TYPE.PANTS:
			pants_card.update_gear_ui(item)
		EQUIPMENT_TYPE.VEST:
			vest_card.update_gear_ui(item)
		EQUIPMENT_TYPE.BACKPACK:
			backpack_card.update_gear_ui(item)
		EQUIPMENT_TYPE.HELMET:
			helmet_card.update_item_ui(item)
		EQUIPMENT_TYPE.MAIN_WEAPON:
			main_weapon_card.update_item_ui(item)
		EQUIPMENT_TYPE.PISTOL:
			pistol_card.update_item_ui(item)
		EQUIPMENT_TYPE.MELEE_WEAPON:
			melee_weapon_card.update_item_ui(item)

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return is_instance_valid(data) and data is ItemDragData and data.context == item_actions and data.is_current() \
		and item_actions.inventory.can_drop(data.source, data.item)

func _drop_data(at_position: Vector2, data: Variant) -> void:
	if _can_drop_data(at_position, data):
		item_actions.inventory.drop(data.source, data.item)

func handle_item_ui_dropped(target: InventoryCard, data: ItemDragData) -> void:
	if not is_instance_valid(target) or target.item_actions != item_actions or not target.can_receive_drag(data) or not target.has_data:
		return
	var options := item_actions.create_crafting_options(target.item, data.item)
	toggle_item_menu(target, target.global_position, &"Craft", options)

func toggle_item_menu(card: InventoryCard, _at_position: Vector2, title: StringName, options: Array[ItemActions.ItemAction]) -> void:
	if not _can_use_card(card):
		return
	if not item_menu.visible or item_menu.active_card != card:
		item_menu.set_active(card, title, options)
	else:
		item_menu.close()

func show_spin_box(item: NumberItem) -> void:
	if item_actions == null or not item_actions.can_access_item(item):
		return
	_clear_split_request()
	if not player.inventory.contains_instance(item):
		for card in pick_pile_ui_dict.values():
			if is_instance_valid(card) and card.item == item and card.slot_ref.get_item() == item:
				_split_source = card.slot_ref
				break
		if _split_source == null:
			return
	_split_generation = player.inventory.data_generation
	split_dialog.show_dialog(item)

func _confirm_split(amount: int) -> void:
	if item_actions != null and item_actions.can_access_item(split_dialog.item) \
			and player.inventory.data_generation == _split_generation:
		player.inventory.split_stack(split_dialog.item, amount, _split_source)
	split_dialog.item = null
	_clear_split_request()

func _clear_split_request() -> void:
	_split_source = null
	_split_generation = -1

func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_inventory") and item_actions != null and item_actions.can_act():
		toggle_inventory()
		get_viewport().set_input_as_handled()

func _gui_input(event: InputEvent) -> void:
	if item_menu.visible and event.is_pressed():
		item_menu.close()
		accept_event()

func _sync_open_state() -> void:
	var value := is_instance_valid(player) and not player.is_queued_for_deletion() and is_visible_in_tree()
	if _is_open != value:
		_is_open = value
		opened_changed.emit(value)

func _can_use_card(card: Variant) -> bool:
	return is_instance_valid(card) and card is InventoryCard and card.item_actions == item_actions and card.can_drag_item()

func _on_control_permission_changed() -> void:
	if item_actions != null and item_actions.can_act():
		return
	_close_item_interactions()

func _on_data_replaced(_value: InventoryData) -> void:
	_close_item_interactions()

func _close_item_interactions() -> void:
	item_menu.close()
	split_dialog.visible = false
	split_dialog.item = null
	_clear_split_request()
	if is_inside_tree():
		var drag: Variant = get_viewport().gui_get_drag_data()
		if drag is ItemDragData and drag.context == item_actions:
			get_viewport().gui_cancel_drag()
