@abstract
class_name LootProvider
extends Node

@export var world_root: Node

static func service_for(context: Node) -> LootProvider:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return null
	var services := context.get_tree().get_nodes_in_group(&"loot_service")
	var current := context
	while current != null:
		var found: LootProvider
		for service in services:
			if service is LootProvider and not service.is_queued_for_deletion() and service.world_root == current:
				if found != null:
					return null
				found = service
		if found != null:
			return found
		current = current.get_parent()
	return null

# 锚点依赖抽象接口，避免独立工具加载场景时提前编译具体服务与玩家依赖。
@abstract func register_point(point: LootPoint) -> void
@abstract func unregister_point(point: LootPoint) -> void
@abstract func can_spawn_for(context: Node) -> bool
@abstract func passes_spawn_gate(pool: LootPool, random: RandomNumberGenerator) -> bool
@abstract func rng_for(context: Node) -> RandomNumberGenerator
@abstract func spawn_at(pos: Vector2, pool: LootPool, context: Node = null, random: RandomNumberGenerator = null) -> WorldItem
@abstract func spawn_item_at(pos: Vector2, project_item_id: int, context: Node = null, random: RandomNumberGenerator = null, apply_loot_values: bool = true) -> WorldItem
@abstract func is_ground_item(item: WorldItem) -> bool
@abstract func unregister_ground_item(item: WorldItem) -> void
@abstract func find_drop_position(pos: Vector2, context: Node2D) -> Vector2
