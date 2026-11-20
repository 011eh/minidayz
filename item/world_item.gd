class_name WorldItem
extends Sprite2D

const PERSISTENT_ID_BYTES := 16
@export_storage var persistent_id := ""
enum Source { SERVICE, PLAYER }
@export_storage var source: Source = Source.SERVICE

func to_dict() -> Dictionary:
	return {"position": [global_position.x, global_position.y], "item": instance.to_dict(),
		"persistent_id": ensure_persistent_id(), "source": int(source)}

func from_dict(record: Dictionary) -> bool:
	if not SaveRecord.json_value(record) or not SaveRecord.vector(record.get("position")) \
			or not record.get("item") is Dictionary or not record.get("persistent_id") is String \
			or record.persistent_id.is_empty() or not SaveRecord.integer(record.get("source"), Source.SERVICE, Source.PLAYER):
		return false
	var restored := ItemCreator.from_dict(record.item)
	if not Item.is_live(restored):
		return false
	instance = restored
	persistent_id = record.persistent_id
	source = int(record.source) as Source
	global_position = Vector2(record.position[0], record.position[1])
	return true

func ensure_persistent_id() -> String:
	if persistent_id.is_empty():
		persistent_id = Crypto.new().generate_random_bytes(PERSISTENT_ID_BYTES).hex_encode()
	return persistent_id

signal instance_taken(item: Item)

const GROUND_GROUP := &"ground_item"

func _enter_tree() -> void:
	add_to_group(GROUND_GROUP)

@export var instance: Item:
	set(value):
		if instance != null:
			if instance.changed.is_connected(_refresh):
				instance.changed.disconnect(_refresh)
			if instance.taken.is_connected(_on_taken):
				instance.taken.disconnect(_on_taken)
		instance = value
		if instance != null:
			instance.changed.connect(_refresh)
			instance.taken.connect(_on_taken)
		_refresh()

func _ready() -> void:
	_refresh()

func _on_taken() -> void:
	var item := instance
	_remove_from_world()
	instance_taken.emit(item)

func _remove_from_world() -> void:
	if get_parent() != null:
		get_parent().remove_child(self)
	queue_free()

func _refresh() -> void:
	if instance == null or instance.resource == null:
		texture = null
		return
	if not Item.is_live(instance):
		_remove_from_world()
		return
	texture = instance.resource.texture
	hframes = instance.resource.world_hframes
	vframes = instance.resource.world_vframes
	frame = instance.resource.world_frame

func collect(inventory: Node) -> bool:
	var success: bool = inventory.put_to_inventory(instance)
	return success

func get_item_id() -> int:
	return instance.get_item_id()

func get_item_name() -> StringName:
	return instance.get_item_name()

static func create(value: Item) -> WorldItem:
	# Loaded on call: the scene's pickup interaction depends on Player, which depends back on WorldItem.
	var node := load("res://item/world_item.tscn").instantiate() as WorldItem
	node.instance = value
	return node

static func data_of(node: WorldItem) -> Item:
	return node.instance if node != null else null
