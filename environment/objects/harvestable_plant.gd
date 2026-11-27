class_name HarvestablePlant
extends Node2D

signal harvested(actor: Node, project_item_id: int, quantity: int)

const HARVEST_SECONDS := 3.0

var _harvester: WeakRef
var _harvest_revision := 0

func can_harvest() -> bool:
	return WorldActionContext.is_live(self) and can_process() and _harvester == null and _has_harvest()

func harvest(actor: Node) -> bool:
	if not can_harvest() or not WorldActionContext.belongs_to(self, actor) or not _reachable(actor):
		return false
	var status := actor.get("status") as PlayerStatus
	var inventory := actor.get("inventory") as PlayerInventory
	var controls := actor.get("locks") as ControlLocks
	if status == null or inventory == null or controls == null or not status.can_use_item() \
			or not controls.allows(ControlLocks.INTERACT | ControlLocks.ITEMS) or _harvest_resource() == null:
		return false
	_harvest_revision += 1
	var revision := _harvest_revision
	_harvester = weakref(actor)
	actor.tree_exiting.connect(_release_harvest.bind(revision))
	var started := status.begin_action(HARVEST_SECONDS,
		_complete_harvest.bind(_harvester, inventory.data_generation, get_parent(), _harvest_resource(), revision, WorldActionContext.world_owner(actor), weakref(get_node(^"InteractionArea"))),
		_release_harvest.bind(revision), false,
		{"kind": "harvest", "target": String(get_path()), "duration": HARVEST_SECONDS, "cancellable": true})
	if not started:
		_release_harvest(revision)
	return started

func restore_action(actor: Node) -> Dictionary:
	if not can_harvest() or not WorldActionContext.belongs_to(self, actor) or not _reachable(actor) or _harvest_resource() == null:
		return {}
	var inventory := actor.get("inventory") as PlayerInventory
	var status := actor.get("status") as PlayerStatus
	if inventory == null or status == null or status.action_runner.active:
		return {}
	_harvest_revision += 1
	var revision := _harvest_revision
	_harvester = weakref(actor)
	actor.tree_exiting.connect(_release_harvest.bind(revision))
	return {"complete": _complete_harvest.bind(_harvester, inventory.data_generation, get_parent(), _harvest_resource(), revision,
		WorldActionContext.world_owner(actor), weakref(get_node(^"InteractionArea"))), "cancel": _release_harvest.bind(revision)}

func _complete_harvest(actor_ref: WeakRef, generation: int, original_parent: Node, expected_resource: NumberItemResource, revision: int, original_world: Node, original_area: WeakRef) -> void:
	if revision != _harvest_revision:
		return
	var actor := actor_ref.get_ref() as Node
	_release_harvest(revision)
	if not can_harvest() or not WorldActionContext.belongs_to(self, actor) \
			or not _reachable(actor) or get_node_or_null(^"InteractionArea") != original_area.get_ref() \
			or not WorldActionContext.is_live(original_parent) or get_parent() != original_parent \
			or WorldActionContext.world_owner(actor) != original_world or _harvest_resource() != expected_resource:
		return
	var status := actor.get("status") as PlayerStatus
	var inventory := actor.get("inventory") as PlayerInventory
	var controls := actor.get("locks") as ControlLocks
	if status == null or status.health <= 0.0 or inventory == null or inventory.data_generation != generation \
			or not inventory.can_manage_items() or controls == null or not controls.allows(ControlLocks.INTERACT | ControlLocks.ITEMS):
		return
	var resource := _harvest_resource()
	var quantity := _harvest_quantity(actor)
	var item := ItemCreator.create_from_resource(resource) as NumberItem
	if item == null or quantity <= 0:
		return
	item.number = quantity
	var committed := inventory.commit_action([], item, _consume_harvest)
	if committed.is_empty():
		return
	if committed.dropped:
		if actor.has_method("show_message"):
			actor.call("show_message", "My inventory is full. Dropped at my feet.", &"failure")
	if actor.has_method("show_message"):
		if actor is Player:
			actor.show_message("Collected %s.", &"success", [resource.item_name])
		else:
			actor.call("show_message", "Collected %s." % resource.item_name, &"success")
	harvested.emit(actor, resource.id, quantity)

func _reachable(actor: Node) -> bool:
	var reach := actor.get_node_or_null(^"DetectionArea/ReachArea") as Area2D
	var area := get_node_or_null(^"InteractionArea") as HarvestInteraction
	return WorldActionContext.is_live(reach) and area != null and area.is_live() and area.enabled \
		and reach.overlaps_area(area)

func _release_harvest(revision: int) -> void:
	if revision == _harvest_revision:
		var actor := _harvester.get_ref() as Node if _harvester != null else null
		var exiting := _release_harvest.bind(revision)
		if is_instance_valid(actor) and actor.tree_exiting.is_connected(exiting):
			actor.tree_exiting.disconnect(exiting)
		_harvester = null

func _exit_tree() -> void:
	var actor := _harvester.get_ref() as Node if _harvester != null else null
	if is_instance_valid(actor):
		var status := actor.get("status") as PlayerStatus
		if status != null:
			status.cancel_action()

func _has_harvest() -> bool:
	return false

func _harvest_resource() -> NumberItemResource:
	return null

func _harvest_quantity(_actor: Node) -> int:
	return 1

func _consume_harvest() -> void:
	pass
