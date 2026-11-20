extends HSplitContainer

@export var category: StringName
@export var properties: PackedStringArray

var item_info_dict := {}
@onready var item_list := $ItemList as ItemList
@onready var label := $RichTextLabel as RichTextLabel

func _ready() -> void:
	var table: Dictionary = ItemTestCatalog.table(category)
	var keys := table.keys()
	keys.sort()
	for item_id in keys:
		var resource: ItemResource = table[item_id]
		var texture := resource.slot_icon if category == &"knife" else resource.icon
		var index := item_list.add_item(String(resource.item_name), texture)
		item_list.set_item_tooltip(index, "本项目物品 id %d（%s）" % [item_id, resource.item_name])
		var info := "本项目物品 id %d（%s）\n" % [item_id, resource.item_name]
		for property in properties:
			var value = resource.get(property)
			if value != null:
				if value is Resource:
					value = value.resource_path
				info += "%s: %s\n" % [property.to_pascal_case(), value]
		item_info_dict[index] = info
	item_list.item_selected.connect(show_item_info)
	if not keys.is_empty():
		item_list.select(0)
		show_item_info(0)

func show_item_info(index: int) -> void:
	label.text = item_info_dict[index]
