class_name RawFoodProvider
extends ItemActions.ActionProvider

const RAW_EAT_SECONDS := 3.0
const COOK_SECONDS := 5.0
const PROJECT_RABBIT_MEAT := 68
const PROJECT_COOKED_RABBIT_MEAT := 69
const PROJECT_RAW_STEAK := 70
const PROJECT_COOKED_STEAK := 71
const PROJECT_HERRING := 72
const PROJECT_PERCH := 73
const PROJECT_RUFFE := 74
const PROJECT_SALMON := 75
const PROJECT_SMALL_FISH_FILLET := 76
const PROJECT_BIG_FISH_FILLET := 77
const COOKED_ITEMS := {
	PROJECT_RABBIT_MEAT: PROJECT_COOKED_RABBIT_MEAT,
	PROJECT_RAW_STEAK: PROJECT_COOKED_STEAK,
	PROJECT_HERRING: PROJECT_SMALL_FISH_FILLET,
	PROJECT_PERCH: PROJECT_BIG_FISH_FILLET,
	PROJECT_RUFFE: PROJECT_SMALL_FISH_FILLET,
	PROJECT_SALMON: PROJECT_BIG_FISH_FILLET,
}

var fireplace_query: Callable

func _init() -> void:
	id = &"raw_food"
	order = 2

func handles_consumption(item: Item) -> bool:
	return Item.is_live(item) and item is NumberItem and COOKED_ITEMS.has(item.get_item_id())

func collect(item: Item, context: Object) -> Array[ItemActions.Choice]:
	var choices: Array[ItemActions.Choice] = []
	for intent in [&"cook", &"eat_raw"]:
		if can_execute(item, context, [intent]):
			choices.append(ItemActions.Choice.new(&"Cook" if intent == &"cook" else &"Eat raw", [intent]))
	return choices

func can_execute(item: Item, context: Object, arguments: Array) -> bool:
	return arguments.size() == 1 and arguments[0] in [&"cook", &"eat_raw"] \
		and context.can_query_item(item) and handles_consumption(item) \
		and context.status.can_consume_item(item.resource)

func execute(item: Item, context: Object, arguments: Array) -> void:
	if not can_execute(item, context, arguments) or not context.can_access_item(item):
		return
	var actor := context.inventory.owner as Node
	if not _live(actor):
		return
	var cooking: bool = arguments[0] == &"cook"
	var fireplace := _find_fireplace(actor) if cooking else null
	if cooking and fireplace == null:
		_feedback(actor, tr("I need an active fireplace for that."), &"failure")
		return
	var seconds := COOK_SECONDS if cooking else RAW_EAT_SECONDS
	var service: RefCounted = context.service
	var save := {"kind": "raw_food", "intent": String(arguments[0]), "duration": seconds,
		"cancellable": true, "project_item_id": item.get_item_id(),
		"sources": {"item": service.describe_item_source(item)},
		"target": String(fireplace.get_path()) if fireplace != null else ""}
	var callbacks := _prepare_action(actor, service, item, cooking, fireplace)
	var started: bool = context.status.begin_action(seconds, callbacks.complete, callbacks.cancel, false, save)
	if not started:
		callbacks.cancel.call()
	elif not cooking and context.status.action_runner.active:
		context.status.item_use_started.emit(item.resource, PlayerStatus.ItemUseKind.CONSUME)

func restore_action(actor: Node, item: NumberItem, data: Dictionary, fireplace: Variant = null) -> Dictionary:
	if not _live(actor) or not handles_consumption(item) or data.get("intent") not in ["cook", "eat_raw"] \
			or not Item.valid_number(data.get("remaining"), 0.0, COOK_SECONDS) or not data.get("target") is String:
		return {}
	var cooking: bool = data.intent == "cook"
	var seconds := COOK_SECONDS if cooking else RAW_EAT_SECONDS
	if data.get("duration") != seconds or data.remaining > seconds:
		return {}
	if cooking and (not is_instance_valid(fireplace) or not fireplace is Node2D or _find_fireplace(actor) != fireplace):
		return {}
	if not cooking and data.target != "":
		return {}
	var inventory := actor.get("inventory") as PlayerInventory
	var status := actor.get("status") as PlayerStatus
	if inventory == null or status == null or status.action_runner.active \
			or not inventory.can_accept_item(item) or not inventory.item_actions.providers.has(self):
		return {}
	return _prepare_action(actor, inventory.item_actions, item, cooking, fireplace)

func _prepare_action(actor: Node, service: RefCounted, item: NumberItem, cooking: bool, fireplace: Node2D) -> Dictionary:
	var actor_ref: WeakRef = weakref(actor)
	var inventory := actor.get("inventory") as PlayerInventory
	service._track_action_sources({"item": item})
	var record := {"generation": inventory.data_generation, "resource": item.resource,
		"number": item.number, "source": service.capture_item_source(item), "parent": actor.get_parent(),
		"world": WorldActionContext.world_owner(actor), "fireplace_query": fireplace_query,
		"fireplace": weakref(fireplace) if fireplace != null else null,
		"fireplace_parent": fireplace.get_parent() if fireplace != null else null}
	actor.tree_exiting.connect(_cancel_for_actor.bind(actor_ref))
	return {"complete": _finish.bind(actor_ref, service, item, record, cooking), "cancel": _release.bind(actor_ref)}

func _finish(actor_ref: WeakRef, service: RefCounted, item: NumberItem, record: Dictionary, cooking: bool) -> void:
	_release(actor_ref)
	var actor := actor_ref.get_ref() as Node
	if not _live(actor) or actor.get_parent() != record.parent or not actor.can_process() \
			or WorldActionContext.world_owner(actor) != record.world or not service.can_access_item(item) \
			or not handles_consumption(item) or item.resource != record.resource or item.number != record.number:
		return
	var inventory := actor.get("inventory") as PlayerInventory
	var status := actor.get("status") as PlayerStatus
	if inventory == null or status == null or inventory.item_actions != service \
			or not service.providers.has(self) \
			or inventory.data_generation != record.generation or not service.is_item_source_current(item, record.source) \
			or not status.can_consume_item(item.resource):
		return
	var result: Item
	if cooking:
		var fireplace := record.fireplace.get_ref() as Node2D
		if fireplace_query != record.fireplace_query or not _live(fireplace) \
				or fireplace.get_parent() != record.fireplace_parent or _find_fireplace(actor) != fireplace:
			_feedback(actor, tr("I need an active fireplace for that."), &"failure")
			return
		result = ItemCreator.create_item_from_id(COOKED_ITEMS[item.get_item_id()])
		if result == null:
			return
	var apply := status.apply_item_effect.bind(record.resource) if not cooking else Callable()
	var committed := inventory.commit_action([{"item": item, "amount": 1}], result, apply)
	if committed.is_empty():
		return
	if cooking:
		if committed.dropped:
			_feedback(actor, tr("My inventory is full. Dropped at my feet."), &"failure")
		_feedback(actor, tr("I've cooked a steak."), &"success")
	else:
		var effect := committed.value as ItemUseResult
		if status.health > 0.0:
			status.consumption_finished.emit(record.resource.id, effect)

func _find_fireplace(actor: Node) -> Node2D:
	if not fireplace_query.is_valid():
		return null
	var candidate: Variant = fireplace_query.call(actor)
	if not is_instance_valid(candidate) or not candidate is Node2D or not _live(candidate) or not candidate.can_process() \
			or not WorldActionContext.belongs_to(candidate, actor):
		return null
	return candidate

func _cancel_for_actor(actor_ref: WeakRef) -> void:
	var actor := actor_ref.get_ref() as Node
	if is_instance_valid(actor):
		var status := actor.get("status") as PlayerStatus
		if status != null:
			status.cancel_action()

func _release(actor_ref: WeakRef) -> void:
	var actor := actor_ref.get_ref() as Node
	var exiting := _cancel_for_actor.bind(actor_ref)
	if is_instance_valid(actor) and actor.tree_exiting.is_connected(exiting):
		actor.tree_exiting.disconnect(exiting)

static func _live(node: Node) -> bool:
	return WorldActionContext.is_live(node)

func _feedback(actor: Node, message: String, tone: StringName) -> void:
	if _live(actor) and actor.has_method("show_message"):
		actor.call("show_message", message, tone)
