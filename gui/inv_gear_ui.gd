extends InventoryCard
class_name GearUI

const SLOT_TEXTURE = preload('res://asset/images/gui/inventory/gui_inv_slot_shadow.png')
const ItemUIScene = preload('res://gui/item_ui.tscn')

var item_uis: Array[ItemUI] = []
@export_range(1, 7) var max_slot_number: int
@onready var slots := $Slots

func _ready() -> void:
	for index in range(max_slot_number):
		var slot := TextureRect.new()
		slot.texture = SLOT_TEXTURE
		slot.visible = false
		slots.add_child(slot)
		var item_ui := ItemUIScene.instantiate() as ItemUI
		$Items.add_child(item_ui)
		item_ui.change_ui_visible(false)
		item_ui.equipment_type = PlayerInventory.EquipmentType.SIMPLE_ITEM
		item_uis.append(item_ui)
	ItemDropHighlight.attach(self, $Icon)

func update_gear_ui(gear: Gear) -> void:
	item = gear
	_refresh()

func _refresh() -> void:
	var gear := item as Gear
	if not Item.is_live(gear):
		has_data = false
		item = null
		for item_ui in item_uis:
			item_ui.slot_ref = null
			item_ui.update_item_ui(null)
		visible = false
		return
	has_data = true
	var resource := gear.resource as GearResource
	$Icon.texture = resource.icon
	var name_label := %Name as Label
	var durability := %Durability as Label
	name_label.text = tr(resource.item_name)
	durability.text = '%.0f%%' % gear.durability
	for index in range(max_slot_number):
		var slot := slots.get_child(index)
		var item_ui := item_uis[index]
		var active := index < resource.slot_number and gear.durability > 0.0
		slot.visible = active
		item_ui.visible = active
		item_ui.slot_ref = ItemSlotRef.in_gear(gear, index) if active else null
		item_ui.update_item_ui(gear.slots[index] if active else null)
	visible = true

func _get_drag_data(at_position: Vector2) -> Variant:
	var icon := $Icon as TextureRect
	if can_drag_item() \
			and equipment_type != PlayerInventory.EquipmentType.PLAYER_SLOT \
			and Rect2(icon.position, icon.size).has_point(at_position):
		return super._get_drag_data(at_position)
	return null

func _drag_texture() -> Texture2D:
	return $Icon.texture

func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if not can_receive_drag(data):
		return false
	if has_data and $Icon.get_rect().has_point(at_position) and not item_actions.get_recipes(item, data.item).is_empty():
		return true
	return data.item.is_equipment() and item_actions.inventory.can_equip(data.source, data.item)

func _drop_data(at_position: Vector2, data: Variant) -> void:
	if not _can_drop_data(at_position, data):
		return
	if has_data and $Icon.get_rect().has_point(at_position) and not item_actions.get_recipes(item, data.item).is_empty():
		item_ui_dropped.emit(self, data)
	else:
		item_actions.inventory.equip(data.source, data.item)
