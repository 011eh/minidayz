extends Control
class_name InventoryCard

signal item_ui_dropped(target: InventoryCard, data: ItemDragData)

@export var equipment_type: PlayerInventory.EquipmentType
var slot_ref: ItemSlotRef
var item: Item:
	set(value):
		if item == value:
			return
		if item != null and item.changed.is_connected(_on_item_changed):
			item.changed.disconnect(_on_item_changed)
		item = value
		if item != null:
			item.changed.connect(_on_item_changed)

func _on_item_changed() -> void:
	_refresh()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()

func _refresh() -> void:
	pass

var has_data := false
var item_actions: ItemActions.Context

func can_drag_item() -> bool:
	if not has_data or slot_ref == null or item_actions == null:
		return false
	var data := ItemDragData.new()
	data.item = item
	data.source = slot_ref
	data.context = item_actions
	return data.is_current() and (slot_ref.kind != ItemSlotRef.Kind.EQUIPMENT \
		or slot_ref.equipment_type != PlayerInventory.EquipmentType.PLAYER_SLOT)

func can_receive_drag(source: Variant) -> bool:
	return is_instance_valid(source) and source is ItemDragData and source.context == item_actions and source.is_current() \
		and slot_ref != null and slot_ref.is_valid() and not slot_ref.same_slot(source.source) \
		and slot_ref.get_item() == item

func make_drag_data() -> ItemDragData:
	if not can_drag_item():
		return null
	var data := ItemDragData.new()
	data.item = item
	data.source = slot_ref
	data.context = item_actions
	return data

func _get_drag_data(_at_position: Vector2) -> Variant:
	var data := make_drag_data()
	if data != null:
		var preview := TextureRect.new()
		preview.texture = _drag_texture()
		set_drag_preview(preview)
	return data

func _drag_texture() -> Texture2D:
	return null
