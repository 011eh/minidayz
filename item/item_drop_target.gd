class_name ItemDropTarget
extends Node

var container: Node:
	set(value):
		container = value
		_container_bound = true
var _container_bound := false
var player: Player
var register_ground_item: Callable

func drop_item(instance: Item, position: Vector2) -> bool:
	return drop_items([instance], position)

func can_drop_items() -> bool:
	return _container() != null

func drop_items(instances: Array[Item], position: Vector2) -> bool:
	var target := _container()
	if target != null:
		if not _container_bound:
			push_warning("未找到注入的 entities_root 物品容器，回退到玩家父节点。")
		var nodes: Array[WorldItem] = []
		for instance in instances:
			var node := WorldItem.create(instance)
			node.source = WorldItem.Source.PLAYER
			node.ensure_persistent_id()
			target.add_child(node)
			node.global_position = position
			nodes.append(node)
		if register_ground_item.is_valid():
			for node in nodes:
				register_ground_item.call(node)
		return true
	return false

func _container() -> Node:
	if not WorldActionContext.is_live(self):
		return null
	if _container_bound:
		return container if WorldActionContext.belongs_to(container, player) else null
	var target := player.get_parent() if WorldActionContext.is_live(player) else null
	return target if WorldActionContext.belongs_to(target, player) else null
