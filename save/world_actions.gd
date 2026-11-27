class_name WorldActions
extends RefCounted

const SUPPORTED := ["item", "craft", "raw_food", "water_fill", "pump_drink", "fishing", "harvest", "campfire_lighting", "planting", "deployment"]

var error := ""

func capture(world: GameWorld, player_record: Dictionary) -> bool:
	error = ""
	var action: Dictionary = player_record.status.action
	if action.is_empty():
		return true
	if not action.get("kind") in SUPPORTED:
		error = "This action cannot be saved yet. Finish or cancel it before saving."
		return false
	if action.kind in ["planting", "deployment"] and Vector2(player_record.position[0], player_record.position[1]) != world.player.global_position:
		error = "Work inside a bunker cannot resume at the entrance. Finish or cancel it before saving."
		return false
	var service := world.player.inventory.item_actions
	if action.has("sources"):
		var sources := service.pending_action_sources()
		if not action.sources is Dictionary or sources.size() != action.sources.size():
			error = "The action's item source has changed."
			return false
		for role in sources:
			var source: Dictionary = sources[role]
			if service.resolve_item_source(source) == null:
				error = "The action's item or portion has changed."
				return false
			if source.get("kind") == "ground" and world.dropped_items.node_for(source.persistent_id) == null:
				error = "The action's ground materials could not be saved."
				return false
		action.sources = sources
	if action.has("target"):
		if not action.target is String:
			return false
		if not action.target.is_empty():
			var target := target_for(action.target, world)
			if target == null:
				target = world.get_node_or_null(NodePath(action.target))
			var key := key_for(target, world)
			if key.is_empty():
				error = "The action target has no stable world identity."
				return false
			action.target = key
	return true

func key_for(node: Node, world: GameWorld) -> String:
	if not WorldActionContext.belongs_to(node, world):
		return ""
	var template := WorldObjects.key_for(node, world)
	if not template.is_empty() and world.persistent_nodes.node_for(template) == node:
		return "template/" + template
	if node is FishNest and node.get_parent() is FishNestSlot:
		var parent_key := WorldObjects.key_for(node.get_parent(), world)
		if world.persistent_nodes.node_for(parent_key) == node.get_parent():
			return "pond/" + parent_key
	if node is FishNest:
		var coastal := WorldServices._children(world.loot_service).coastal as CoastalFishing
		if coastal != null and coastal.nests.has(node):
			return "coast/%d" % coastal.nests.find(node)
	var id: Variant = node.get_meta(RuntimeObjects.ID_META, "")
	if RuntimeObjects.valid_id(id) and world.runtime_objects.node_for(id) == node:
		return "runtime/" + id
	return ""

func target_for(key: String, world: GameWorld) -> Node:
	var prefix := key.get_slice("/", 0)
	var id := key.substr(prefix.length() + 1)
	match prefix:
		"template": return world.persistent_nodes.node_for(id) if WorldObjects.valid_key(id) else null
		"runtime": return world.runtime_objects.node_for(id) if RuntimeObjects.valid_id(id) else null
		"pond":
			var slot := world.persistent_nodes.node_for(id) as FishNestSlot if WorldObjects.valid_key(id) else null
			return slot.nest if slot != null and WorldActionContext.belongs_to(slot.nest, world) else null
		"coast":
			var coastal := WorldServices._children(world.loot_service).coastal as CoastalFishing
			if coastal != null and id.is_valid_int() and str(id.to_int()) == id and id.to_int() >= 0 and id.to_int() < coastal.nests.size():
				var nest := coastal.nests[id.to_int()]
				return nest if WorldActionContext.belongs_to(nest, world) else null
	return null

func resolve(action: Dictionary, world: GameWorld, restored_thirst: float = NAN) -> Dictionary:
	if action.get("kind") == "planting":
		return world.player.plant_controller.restore_action(action)
	if action.get("kind") == "deployment":
		return world.player.deploy_controller.restore_action(action)
	if action.get("kind") == "harvest":
		if action.get("duration") != HarvestablePlant.HARVEST_SECONDS or not SaveRecord.number(action.get("remaining"), 0.0, HarvestablePlant.HARVEST_SECONDS) \
				or action.get("cancellable") != true or action.get("interrupt_on_hit") != false or not action.get("target") is String:
			return {}
		var plant := target_for(action.target, world) as HarvestablePlant
		return plant.restore_action(world.player) if plant != null else {}
	if action.get("kind") == "campfire_lighting":
		var service := world.player.inventory.item_actions
		if action.get("duration") != CampfireProvider.LIGHT_SECONDS or not SaveRecord.number(action.get("remaining"), 0.0, CampfireProvider.LIGHT_SECONDS) \
				or action.get("cancellable") != true or action.get("interrupt_on_hit") != false \
				or not action.get("target") is String or not action.get("sources") is Dictionary or not action.sources.get("item") is Dictionary:
			return {}
		var item := service.resolve_item_source(action.sources.item)
		var fire := target_for(action.target, world) as Campfire
		for provider in service.providers:
			if provider is CampfireProvider:
				return provider.restore_action(world.player, item, fire, service)
		return {}
	return world.player.inventory.item_actions.resolve_action(action, target_for.bind(world), restored_thirst)
