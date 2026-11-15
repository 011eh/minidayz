class_name WaterPump
extends StaticBody2D

const USE_SECONDS := 2.0
const DRINK_AMOUNT := 25.0
const CONTAINER_CAPACITY := 100.0
const MAX_WATER := 200.0
const INITIAL_WATER := [100.0, 200.0]
const REFILL_AMOUNTS := [0.0, 25.0, 0.0, 25.0, 50.0, 75.0, 100.0, 150.0, 200.0]
const PROJECT_WATER_BOTTLE := 82
const PROJECT_CANTEEN := 83
const BOTTLE_FILL_RATIO := 2.0

@export var water := 100.0:
	get:
		if is_instance_valid(_refresh):
			_refresh.sync()
		return water
	set(value):
		if is_finite(value):
			water = clampf(value, 0.0, MAX_WATER)

var _refresh: EnvironmentRefresh
var _user: WeakRef
var _revision := 0

func _enter_tree() -> void:
	add_to_group(EnvironmentRefresh.REFILL_GROUP)
	set_physics_process(true)

func _ready() -> void:
	_bind_refresh.call_deferred()

func _physics_process(_delta: float) -> void:
	_bind_refresh()

func _bind_refresh() -> void:
	if not is_inside_tree():
		return
	var refresh := EnvironmentRefresh.for_context(self)
	if refresh != _refresh:
		_unbind_refresh()
		_refresh = refresh
	if _refresh != null:
		if not _refresh.tree_exiting.is_connected(_on_refresh_exiting):
			_refresh.tree_exiting.connect(_on_refresh_exiting)
		set_physics_process(false)

func _on_refresh_exiting() -> void:
	_unbind_refresh()
	set_physics_process(true)

func _unbind_refresh() -> void:
	if is_instance_valid(_refresh) and _refresh.tree_exiting.is_connected(_on_refresh_exiting):
		_refresh.tree_exiting.disconnect(_on_refresh_exiting)
	_refresh = null

func apply_spawn_rng(random: RandomNumberGenerator) -> void:
	if random != null:
		# The environment state must not advance the template's layout stream.
		var local := RandomNumberGenerator.new()
		local.seed = hash([random.seed, random.state, position, "water_pump"])
		water = INITIAL_WATER[local.randi_range(0, INITIAL_WATER.size() - 1)]

func refill(random: RandomNumberGenerator) -> void:
	if random != null and _user == null and WorldActionContext.is_retained(self):
		water = REFILL_AMOUNTS[random.randi_range(0, REFILL_AMOUNTS.size() - 1)]

func available() -> bool:
	return _live(self) and can_process() and _user == null

static func find_for(actor: Node) -> WaterPump:
	if not _live(actor):
		return null
	var reach := actor.get_node_or_null(^"DetectionArea/ReachArea") as Area2D
	if reach == null:
		return null
	for area in reach.get_overlapping_areas():
		if area is PumpInteraction and area.is_live() and area.enabled:
			var pump := area.get_parent() as WaterPump
			if pump != null and pump.available() and WorldActionContext.belongs_to(pump, actor):
				return pump
	return null

static func fill_ratio(item: Item) -> float:
	if not Item.is_live(item) or not item is NumberItem or not item.is_water_container():
		return 0.0
	match item.get_item_id():
		PROJECT_WATER_BOTTLE: return BOTTLE_FILL_RATIO
		PROJECT_CANTEEN: return 1.0
	return 0.0

func drink(actor: Node) -> bool:
	return _begin_use(actor, null)

func fill(actor: Node, item: NumberItem) -> bool:
	if fill_ratio(item) <= 0.0:
		return false
	return _begin_use(actor, item)

func _begin_use(actor: Node, item: NumberItem) -> bool:
	if not _can_use(actor) or not _reachable(actor):
		return false
	var status := actor.get("status") as PlayerStatus
	var inventory := actor.get("inventory") as PlayerInventory
	if item != null and not inventory.item_actions.can_access_item(item):
		return false
	if not _has_water_for(actor, item):
		return false
	var save := {"kind": "water_fill" if item != null else "pump_drink", "target": String(get_path()),
		"duration": USE_SECONDS, "cancellable": true}
	if item != null:
		save["project_item_id"] = item.get_item_id()
		save["sources"] = {"item": inventory.item_actions.describe_item_source(item)}
	var callbacks := _prepare_use(actor, item)
	var started := status.begin_action(USE_SECONDS, callbacks.complete, callbacks.cancel, false, save)
	if not started:
		callbacks.cancel.call()
	return started

func restore_action(actor: Node, item: NumberItem = null, restored_thirst: float = NAN) -> Dictionary:
	# Action callbacks are prepared before PlayerStatus commits the saved survival values.
	if not available() or not _live(actor) or not _reachable(actor):
		return {}
	var inventory := actor.get("inventory") as PlayerInventory
	var status := actor.get("status") as PlayerStatus
	if inventory == null or status == null or status.action_runner.active \
			or (item != null and (fill_ratio(item) <= 0.0 or not inventory.can_accept_item(item))) \
			or (not is_nan(restored_thirst) and not Item.valid_number(restored_thirst, 0.0, PlayerStatus.MAX_STATUS_VALUE)) \
			or not _has_water_for(actor, item, restored_thirst):
		return {}
	return _prepare_use(actor, item)

func _prepare_use(actor: Node, item: NumberItem) -> Dictionary:
	var inventory := actor.get("inventory") as PlayerInventory
	inventory.item_actions._track_action_sources({"item": item} if item != null else {})
	_revision += 1
	var revision := _revision
	_user = weakref(actor)
	actor.tree_exiting.connect(_release_use.bind(revision))
	var source := inventory.item_actions.capture_item_source(item) if item != null else {}
	var resource := item.resource if item != null else null
	return {"complete": _finish_use.bind(_user, inventory.data_generation, get_parent(), item, resource, source, revision, WorldActionContext.world_owner(actor)),
		"cancel": _release_use.bind(revision)}

func _finish_use(actor_ref: WeakRef, generation: int, parent: Node, item: NumberItem,
		resource: ItemResource, source: Dictionary, revision: int, original_world: Node) -> void:
	if revision != _revision:
		return
	var actor := actor_ref.get_ref() as Node
	_release_use(revision)
	if not _can_use(actor) or not WorldActionContext.is_live(parent) or get_parent() != parent or not _reachable(actor) \
			or WorldActionContext.world_owner(actor) != original_world:
		return
	var inventory := actor.get("inventory") as PlayerInventory
	if inventory.data_generation != generation:
		return
	if not source.is_empty() and (not Item.is_live(item) or item.resource != resource
			or fill_ratio(item) <= 0.0 or not inventory.item_actions.is_item_source_current(item, source)):
		return
	if not _has_water_for(actor, item):
		return
	var costs: Array[Dictionary] = []
	if item != null: costs.append({"item": item})
	var committed := inventory.commit_action(costs, null, _apply_water.bind(actor, item))
	if committed.is_empty():
		return
	_feedback(actor, tr("I've filled it with a waterpump.") if item != null else tr("I've drunk from the water pump."),
		&"info" if item != null else &"neutral")

func _apply_water(actor: Node, item: NumberItem) -> void:
	if item != null:
		var needed := (CONTAINER_CAPACITY - item.water_remaining) / fill_ratio(item)
		if water > needed:
			water -= needed
			item.water_remaining = CONTAINER_CAPACITY
		else:
			var filled := roundf(item.water_remaining + water * fill_ratio(item))
			water = 0.0
			item.water_remaining = filled
	else:
		var status := actor.get("status") as PlayerStatus
		var gained := minf(DRINK_AMOUNT, water)
		# A nearly full player only pays the rounded headroom from a plentiful pump.
		water -= roundf(minf(DRINK_AMOUNT, PlayerStatus.MAX_STATUS_VALUE - status.thirst)) if water > DRINK_AMOUNT else water
		status.thirst += gained

func _has_water_for(actor: Node, item: NumberItem, restored_thirst: float = NAN) -> bool:
	if item != null and item.water_remaining >= CONTAINER_CAPACITY:
		_feedback(actor, tr("It's already full."), &"failure")
		return false
	if water <= 0.0:
		_feedback(actor, tr("There's no water in this pump."), &"failure")
		return false
	var actor_thirst := (actor.get("status") as PlayerStatus).thirst if is_nan(restored_thirst) else restored_thirst
	if item == null and actor_thirst >= PlayerStatus.MAX_STATUS_VALUE:
		_feedback(actor, tr("I don't want to drink."), &"neutral")
		return false
	return true

func _can_use(actor: Node) -> bool:
	if not available() or not _live(actor):
		return false
	var status := actor.get("status") as PlayerStatus
	var inventory := actor.get("inventory") as PlayerInventory
	var controls := actor.get("locks") as ControlLocks
	return status != null and status.can_use_item() and inventory != null and inventory.can_manage_items() \
		and controls != null and controls.allows(ControlLocks.INTERACT | ControlLocks.ITEMS)

func _reachable(actor: Node) -> bool:
	var reach := actor.get_node_or_null(^"DetectionArea/ReachArea") as Area2D
	var area := get_node_or_null(^"InteractionArea") as PumpInteraction
	return WorldActionContext.is_live(reach) and area != null and area.is_live() and area.enabled \
		and reach.overlaps_area(area) and WorldActionContext.belongs_to(self, actor)

static func _live(node: Node) -> bool:
	return WorldActionContext.is_live(node)

func _feedback(actor: Node, message: String, tone: StringName) -> void:
	if _live(actor) and actor.has_method("show_message"):
		actor.call("show_message", message, tone)

func _release_use(revision: int) -> void:
	if revision != _revision:
		return
	var actor := _user.get_ref() as Node if _user != null else null
	var exiting := _release_use.bind(revision)
	if is_instance_valid(actor) and actor.tree_exiting.is_connected(exiting):
		actor.tree_exiting.disconnect(exiting)
	_user = null

func _exit_tree() -> void:
	_unbind_refresh()
	var actor := _user.get_ref() as Node if _user != null else null
	if is_instance_valid(actor):
		var status := actor.get("status") as PlayerStatus
		if status != null:
			status.cancel_action()

func to_dict() -> Dictionary:
	return {"water": water}

func valid_record(data: Dictionary) -> bool:
	return _user == null and SaveRecord.number(data.get("water"), 0.0, MAX_WATER)

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	water = float(data.water)
	return true
