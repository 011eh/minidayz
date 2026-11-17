class_name CampfireProvider
extends ItemActions.ActionProvider

const MATCHES := preload("res://item/res/number_item/matches.tres")
const LIGHT_SECONDS := 3.0
const LIGHT_SOUND := preload("res://asset/media/action/match_burn.ogg")

func _init() -> void:
	id = &"campfire_lighting"
	order = 21

func collect(item: Item, context: Object) -> Array[ItemActions.Choice]:
	var choices: Array[ItemActions.Choice] = []
	if context.can_query_item(item) and _matches(item):
		var target := Campfire.find_for(context.inventory.owner, false)
		if target != null:
			choices.append(ItemActions.Choice.new(&"Light", [target]))
	return choices

func can_execute(item: Item, context: Object, arguments: Array) -> bool:
	return arguments.size() == 1 and arguments[0] is Campfire \
		and context.can_query_item(item) and _matches(item) \
		and Campfire.find_for(context.inventory.owner, false) == arguments[0]

func execute(item: Item, context: Object, arguments: Array) -> void:
	if not can_execute(item, context, arguments) or not context.can_access_item(item):
		return
	var actor := context.inventory.owner as Node
	var target := arguments[0] as Campfire
	var service: RefCounted = context.service
	var record := {"actor": weakref(actor), "target": weakref(target),
		"parent": actor.get_parent(), "target_parent": target.get_parent(),
		"world": WorldActionContext.world_owner(actor), "revision": target.state_revision,
		"generation": context.inventory.data_generation, "source": service.capture_item_source(item),
		"resource": item.resource, "number": item.number}
	service._track_action_sources({"item": item})
	var save := {"kind": "campfire_lighting", "duration": LIGHT_SECONDS, "cancellable": true,
		"target": String(target.get_path()), "sources": {"item": service.describe_item_source(item)}}
	actor.tree_exiting.connect(_cancel_for_actor.bind(record.actor))
	if not context.status.begin_action(LIGHT_SECONDS, _finish.bind(service, item, record),
			_release.bind(record), false, save):
		_release(record)
	elif context.status.action_runner.active:
		var sound := AudioStreamPlayer2D.new()
		sound.name = "LightingSound"
		sound.stream = AudioStreams.one_shot(LIGHT_SOUND)
		actor.add_child(sound)
		record.sound = weakref(sound)
		sound.play()

func restore_action(actor: Node, item: Item, target: Campfire, service: RefCounted) -> Dictionary:
	if not WorldActionContext.is_live(actor) or not _matches(item) or not WorldActionContext.belongs_to(target, actor) \
			or Campfire.find_for(actor, false) != target:
		return {}
	var inventory := actor.get("inventory") as PlayerInventory
	var status := actor.get("status") as PlayerStatus
	if inventory == null or status == null or status.action_runner.active or inventory.item_actions != service or not service.providers.has(self):
		return {}
	var record := {"actor": weakref(actor), "target": weakref(target),
		"parent": actor.get_parent(), "target_parent": target.get_parent(),
		"world": WorldActionContext.world_owner(actor), "revision": target.state_revision,
		"generation": inventory.data_generation, "source": service.capture_item_source(item), "resource": item.resource, "number": item.number}
	service._track_action_sources({"item": item})
	actor.tree_exiting.connect(_cancel_for_actor.bind(record.actor))
	return {"complete": _finish.bind(service, item, record), "cancel": _release.bind(record)}

func _finish(service: RefCounted, item: Item, record: Dictionary) -> void:
	_release(record)
	var actor := record.actor.get_ref() as Node
	var target := record.target.get_ref() as Campfire
	if not WorldActionContext.is_live(actor) or not WorldActionContext.is_live(record.world) \
			or not actor.can_process() or actor.get("input_enabled") != true \
			or not actor.get("status") is PlayerStatus or actor.status.health <= 0.0 or actor.get_parent() != record.parent \
			or WorldActionContext.world_owner(actor) != record.world or not _matches(item) \
			or item.resource != record.resource or item.number != record.number:
		return
	var inventory := actor.get("inventory") as PlayerInventory
	if inventory == null or inventory.item_actions != service or not service.providers.has(self) \
			or inventory.data_generation != record.generation or not service.can_access_item(item) \
			or not service.is_item_source_current(item, record.source) \
			or not WorldActionContext.is_live(target) or target.get_parent() != record.target_parent \
			or target.state_revision != record.revision or Campfire.find_for(actor, false) != target:
		return
	inventory.commit_action([{"item": item, "amount": 1}], null, Callable(), false, target.ignite)

func _matches(item: Item) -> bool:
	return Item.is_live(item) and item is NumberItem and item.resource == MATCHES and item.number > 0

func _cancel_for_actor(actor_ref: WeakRef) -> void:
	var actor := actor_ref.get_ref() as Node
	if is_instance_valid(actor):
		var status := actor.get("status") as PlayerStatus
		if status != null:
			status.cancel_action()

func _release(record: Dictionary) -> void:
	if record.has("sound"):
		var sound := record.sound.get_ref() as AudioStreamPlayer2D
		if is_instance_valid(sound):
			sound.stop()
			sound.queue_free()
		record.erase("sound")
	var actor := record.actor.get_ref() as Node
	var callback := _cancel_for_actor.bind(record.actor)
	if is_instance_valid(actor) and actor.tree_exiting.is_connected(callback):
		actor.tree_exiting.disconnect(callback)
