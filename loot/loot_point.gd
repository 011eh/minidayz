@tool
class_name LootPoint
extends Marker2D

@export var pool: LootPool:
	set(value):
		pool = value
		update_configuration_warnings()
@export var container: Node2D
@export_range(0.0, 128.0) var spawn_radius: float = 12.0
@export var auto_register := true
@export var spawn_on_ready := true
@export var requires_search := false
@export var periodic_respawn := true

var revealed := false
var _initial_spawn_done := false
var _service: WeakRef
var _spawned: WeakRef
var _search: WeakRef

func _get_configuration_warnings() -> PackedStringArray:
	if pool == null:
		return ["战利品点缺少 LootPool 配置"]
	if pool.weighted_item_ids.is_empty():
		return ["战利品点的 LootPool 为空：" + pool.display_name]
	return []

static func service_for(context: Node) -> LootProvider:
	return LootProvider.service_for(context)

func bind_service(service: LootProvider) -> void:
	_service = weakref(service) if is_instance_valid(service) else null

func get_service() -> LootProvider:
	var service := _service.get_ref() as LootProvider if _service != null else null
	if is_instance_valid(service) and not service.is_queued_for_deletion() \
			and is_instance_valid(service.world_root) and service.world_root.is_ancestor_of(self):
		return service
	service = service_for(self)
	bind_service(service)
	return service

func bind_search(search: Node) -> void:
	_search = weakref(search) if is_instance_valid(search) else null

func get_search() -> Node:
	var search := _search.get_ref() as Node if _search != null else null
	return search if is_instance_valid(search) and not search.is_queued_for_deletion() else null

func _enter_tree() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group(&"loot_point")
	if auto_register:
		call_deferred("_register")

func _register() -> void:
	var service := get_service()
	if is_inside_tree() and is_instance_valid(service):
		service.register_point(self)

func _exit_tree() -> void:
	if Engine.is_editor_hint():
		return
	var service := get_service()
	if is_instance_valid(service):
		service.unregister_point(self)
	_service = null

func get_spawned_item() -> WorldItem:
	var item := _spawned.get_ref() as WorldItem if _spawned != null else null
	return item if is_instance_valid(item) and not item.is_queued_for_deletion() else null

func select_appearance(variant: VehicleVariant) -> void:
	if variant == null:
		return
	position = variant.loot_position
	pool = variant.loot_pool

func reset_reveal() -> void:
	revealed = false

func to_dict() -> Dictionary:
	return {"revealed": revealed, "initial_spawn_done": _initial_spawn_done}

static func valid_record(data: Dictionary) -> bool:
	return data.get("revealed") is bool and data.get("initial_spawn_done") is bool

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	revealed = data.revealed
	_initial_spawn_done = data.initial_spawn_done
	return true

func respawn(rng: RandomNumberGenerator) -> WorldItem:
	var service := get_service()
	if not is_inside_tree() or rng == null or not is_instance_valid(service):
		return null
	if not service.can_spawn_for(self):
		return null
	if not service.passes_spawn_gate(pool, rng):
		revealed = true
		_initial_spawn_done = true
		return null
	var offset := Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf() * spawn_radius
	var item := service.spawn_at(to_global(offset), pool, self, rng)
	if item == null:
		return null
	var old_item := get_spawned_item()
	if old_item != null and service.is_ground_item(old_item):
		service.unregister_ground_item(old_item)
		old_item.queue_free()
	_spawned = weakref(item)
	item.tree_exiting.connect(_item_exiting.bind(weakref(item)))
	revealed = true
	_initial_spawn_done = true
	return item

func _item_exiting(reference: WeakRef) -> void:
	call_deferred("_forget_collected_item", reference)

func _forget_collected_item(reference: WeakRef) -> void:
	var current := get_spawned_item()
	var item := reference.get_ref() as WorldItem
	if current == null or current != item:
		return
	# 整个世界离树时保留关联；真正拾取或独立移出地面后才解除，重入不产生双份掉落。
	if is_inside_tree() and not item.is_inside_tree():
		_spawned = null
