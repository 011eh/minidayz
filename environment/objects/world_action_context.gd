class_name WorldActionContext
extends RefCounted

static func is_live(node: Node) -> bool:
	return is_retained(node) and node.is_inside_tree()

static func is_retained(node: Node) -> bool:
	if not is_instance_valid(node):
		return false
	while node != null:
		if node.is_queued_for_deletion():
			return false
		node = node.get_parent()
	return true

static func world_owner(actor: Node) -> Node:
	if not is_live(actor):
		return null
	var service := LootProvider.service_for(actor)
	if service != null and not is_live(service):
		return null
	var root := service.world_root if service != null else actor.get_parent()
	return root if is_live(root) and root != actor.get_tree().root else null

static func belongs_to(node: Node, actor: Node) -> bool:
	var root := world_owner(actor)
	return root != null and is_live(node) and (root == node or root.is_ancestor_of(node)) \
		and LootProvider.service_for(node) == LootProvider.service_for(actor)
