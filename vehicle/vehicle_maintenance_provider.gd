class_name VehicleMaintenanceProvider
extends ItemActions.ActionProvider

const GASOLINE := preload("res://item/res/number_item/gasoline.tres")
const TOOLBOX := preload("res://item/res/number_item/car_toolbox.tres")
const REFUEL_AMOUNT := 50.0
const REFUEL_SECONDS := 6.0
const REPAIR_FRACTION := 0.25
const REPAIR_SECONDS := 5.0
const REFUEL_SOUND := preload("res://asset/media/action/action_refuel_0.ogg")
const REPAIR_SOUND := preload("res://asset/media/action/action_repair_0.ogg")

func _init() -> void:
	id = &"vehicle_maintenance"
	order = 23

func collect(item: Item, context: Object) -> Array[ItemActions.Choice]:
	var choices: Array[ItemActions.Choice] = []
	if can_execute(item, context, []):
		choices.append(ItemActions.Choice.new(&"Refuel" if item.resource == GASOLINE else &"Repair"))
	return choices

func can_execute(item: Item, context: Object, arguments: Array) -> bool:
	return arguments.is_empty() and _usable_item(item) and context.can_query_item(item) \
		and VehicleActionPolicy.allows(context.inventory.owner)

func execute(item: Item, context: Object, arguments: Array) -> void:
	var actor := context.inventory.owner as Player
	if not VehicleActionPolicy.allows(actor, true) or not can_execute(item, context, arguments) \
			or not context.can_access_item(item):
		return
	var target := find_for(actor)
	if target == null:
		actor.show_message(tr("I need a drivable vehicle for this."), &"failure")
		return
	var refuelling := item.resource == GASOLINE
	if not _has_capacity(target, refuelling):
		actor.show_message(tr("This vehicle already is fully fueled.") if refuelling \
			else tr("This vehicle is already fully repaired."), &"failure")
		return
	var duration := REFUEL_SECONDS if refuelling else REPAIR_SECONDS
	var service: RefCounted = context.service
	var save := {"kind": "vehicle_refuel" if refuelling else "vehicle_repair", "duration": duration,
		"cancellable": true, "project_item_id": item.get_item_id(), "type": String(target.resource.key),
		"spawn_id": String(target.spawn_id), "target": String(target.get_path()),
		"sources": {"item": service.describe_item_source(item)}}
	var prepared := _prepare(actor, target, item, refuelling)
	if not context.status.begin_action(duration, prepared.complete, prepared.cancel, false, save):
		prepared.cancel.call()
	elif context.status.action_runner.active:
		var sound := AudioStreamPlayer2D.new()
		sound.name = "VehicleMaintenanceSound"
		sound.stream = AudioStreams.one_shot(REFUEL_SOUND if refuelling else REPAIR_SOUND)
		actor.add_child(sound)
		prepared.record.sound = weakref(sound)
		sound.play()

func restore_action(actor: Node, data: Dictionary, resolve_target: Callable = Callable()) -> Dictionary:
	if not actor is Player or not VehicleActionPolicy.allows(actor) or not actor.can_process() \
			or not actor.input_enabled or actor.status.health <= 0.0 or actor.status.action_runner.active \
			or actor.inventory.item_actions._find_provider(id) != self \
			or not data.get("target") is String or not data.get("sources") is Dictionary \
			or not data.sources.get("item") is Dictionary or data.get("interrupt_on_hit") != false \
			or data.get("cancellable") != true or data.get("kind") not in ["vehicle_refuel", "vehicle_repair"]:
		return {}
	var refuelling: bool = data.kind == "vehicle_refuel"
	var duration := REFUEL_SECONDS if refuelling else REPAIR_SECONDS
	if data.get("duration") != duration or not Item.valid_number(data.get("remaining"), 0.0, duration):
		return {}
	var target: Variant = resolve_target.call(data.target) if resolve_target.is_valid() \
		else actor.get_node_or_null(NodePath(data.target))
	if not is_instance_valid(target) or not target is DrivableVehicle or not _reachable(actor, target) \
			or data.get("type") != String(target.resource.key) or data.get("spawn_id") != String(target.spawn_id) \
			or not _has_capacity(target, refuelling):
		return {}
	var item := actor.inventory.item_actions.resolve_item_source(data.sources.item) as NumberItem
	if not _usable_item(item) or data.get("project_item_id") != item.get_item_id() \
			or (item.resource == GASOLINE) != refuelling:
		return {}
	return _prepare(actor, target, item, refuelling)

static func find_for(actor: Player) -> DrivableVehicle:
	if not VehicleActionPolicy.allows(actor):
		return null
	var nearest: DrivableVehicle
	var distance := INF
	for candidate in actor.get_tree().get_nodes_in_group(&"drivable_vehicle"):
		if candidate is DrivableVehicle and _reachable(actor, candidate):
			var next := actor.global_position.distance_squared_to(candidate.global_position)
			if next < distance:
				distance = next
				nearest = candidate
	return nearest

static func _reachable(actor: Player, target: DrivableVehicle) -> bool:
	if not WorldActionContext.belongs_to(target, actor) or target.is_destroyed() or target.driver != null \
			or not target.can_process():
		return false
	var shape := target.get_node(^"Interaction/Shape") as CollisionShape2D
	return actor.global_position.distance_to(target.global_position) < (shape.shape as CircleShape2D).radius

static func _usable_item(item: Item) -> bool:
	return Item.is_live(item) and item is NumberItem and item.number > 0 and item.resource in [GASOLINE, TOOLBOX]

static func _has_capacity(target: DrivableVehicle, refuelling: bool) -> bool:
	return target.fuel < target.resource.max_fuel if refuelling else target.health < target.resource.max_health

func _prepare(actor: Player, target: DrivableVehicle, item: NumberItem, refuelling: bool) -> Dictionary:
	var service := actor.inventory.item_actions
	service._track_action_sources({"item": item})
	var record := {"actor": weakref(actor), "target": weakref(target), "parent": actor.get_parent(),
		"target_parent": target.get_parent(), "world": WorldActionContext.world_owner(actor),
		"generation": actor.inventory.data_generation, "item_resource": item.resource, "number": item.number,
		"type": target.resource, "source": service.capture_item_source(item)}
	var cancel := _cancel_actor.bind(record.actor)
	actor.tree_exiting.connect(cancel)
	target.tree_exiting.connect(cancel)
	return {"complete": _finish.bind(service, item, record, refuelling), "cancel": _release.bind(record), "record": record}

func _finish(service: RefCounted, item: NumberItem, record: Dictionary, refuelling: bool) -> void:
	_release(record)
	var actor := record.actor.get_ref() as Player
	var target := record.target.get_ref() as DrivableVehicle
	if not VehicleActionPolicy.allows(actor) or not actor.can_process() or not actor.input_enabled \
			or actor.status.health <= 0.0 or actor.get_parent() != record.parent \
			or not WorldActionContext.is_live(record.world) or WorldActionContext.world_owner(actor) != record.world \
			or not _usable_item(item) or item.resource != record.item_resource or item.number != record.number \
			or actor.inventory.item_actions != service or not service.providers.has(self) \
			or actor.inventory.data_generation != record.generation or not service.is_item_source_current(item, record.source) \
			or not is_instance_valid(target) or not _reachable(actor, target) or target.get_parent() != record.target_parent \
			or target.resource != record.type or not _has_capacity(target, refuelling):
		return
	var apply := target.refuel.bind(REFUEL_AMOUNT) if refuelling \
		else target.repair.bind(target.resource.max_health * REPAIR_FRACTION)
	if not actor.inventory.commit_action([{"item": item, "amount": 1}], null, apply).is_empty():
		actor.show_message(tr("I've refueled the vehicle.") if refuelling else tr("I've repaired the vehicle."), &"success")

func _cancel_actor(actor_ref: WeakRef) -> void:
	var actor := actor_ref.get_ref() as Player
	if is_instance_valid(actor):
		actor.status.cancel_action()

func _release(record: Dictionary) -> void:
	var cancel := _cancel_actor.bind(record.actor)
	for key in ["actor", "target"]:
		var node := record[key].get_ref() as Node
		if is_instance_valid(node) and node.tree_exiting.is_connected(cancel):
			node.tree_exiting.disconnect(cancel)
	if record.has("sound"):
		var sound := record.sound.get_ref() as AudioStreamPlayer2D
		if is_instance_valid(sound):
			sound.stop()
			sound.queue_free()
		record.erase("sound")
