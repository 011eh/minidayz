class_name ItemCreator
extends RefCounted

static func get_resource(item_id: int) -> ItemResource:
	return ItemDatabase.get_default().type_of(item_id)

static func create_item_from_id(item_id: int) -> Item:
	return create_from_resource(get_resource(item_id))

static func create_from_resource(type: ItemResource) -> Item:
	return type.create_instance() if type != null else null

static func from_dict(data: Dictionary) -> Item:
	return ItemDatabase.get_default().from_dict(data)
