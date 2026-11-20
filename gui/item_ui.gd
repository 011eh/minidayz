extends InventoryCard
class_name ItemUI

signal item_clicked(card: InventoryCard, position: Vector2, title: StringName, options: Array[ItemActions.ItemAction])

const EQUIPMENT_TYPE = PlayerInventory.EquipmentType
const NUMBER_FORMAT = '%d'

@onready var icon := $Icon as TextureRect
@onready var number_or_durability := %NumberOrDurability as Label

func _ready() -> void:
	ItemDropHighlight.attach(self)

func update_item_ui(value: Item) -> void:
	item = value
	_refresh()

func _refresh() -> void:
	if not Item.is_live(item):
		change_ui_visible(false)
		return
	icon.rotation_degrees = 0
	$Info/BulletNumber.text = ''
	update_general_ui(item)
	change_ui_visible(true)

func update_general_ui(value: Item) -> void:
	icon.texture = value.resource.slot_icon
	if value is NumberItem:
		if value.is_water_container():
			number_or_durability.text = '%.0f%%' % value.water_remaining
		elif value.is_portioned_food():
			number_or_durability.text = '%.0f%%' % value.food_remaining
		else:
			number_or_durability.text = NUMBER_FORMAT % value.number
	else:
		number_or_durability.text = (NUMBER_FORMAT + '%%') % value.durability
	if value is RangedWeapon and not value.is_equipment():
		$Info/BulletNumber.text = NUMBER_FORMAT % value.get_round_count()

func change_ui_visible(show_data: bool) -> void:
	has_data = show_data
	if not show_data:
		item = null
	icon.visible = show_data
	$Info.visible = show_data

func _drag_texture() -> Texture2D:
	return icon.texture

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return can_receive_drag(data) and item_actions.inventory.can_move(data.source, slot_ref, data.item)

func _drop_data(at_position: Vector2, data: Variant) -> void:
	if not _can_drop_data(at_position, data):
		return
	if has_data:
		item_ui_dropped.emit(self, data)
	else:
		item_actions.inventory.move(data.source, slot_ref, data.item)

func _gui_input(event: InputEvent) -> void:
	if can_drag_item() \
			and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT \
			and event.is_pressed() and item_actions != null:
		_show_item_menu()
		accept_event()

func _show_item_menu() -> void:
	item_clicked.emit(self, global_position, item.get_item_name(), item_actions.create_options(item))
