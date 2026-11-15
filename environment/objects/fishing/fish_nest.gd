class_name FishNest
extends Area2D

signal fished(actor: Node, project_item_id: int)

enum Kind { POND, COAST }
const GROUP := &"fish_nest"
const FISH_SECONDS := 4.0
const PROJECT_BASIC_FISHING_ROD := 93
const PROJECT_SPINNING_FISHING_ROD := 94
const RIPPLE_INTERVAL := 3.0
const RIPPLE_DISTANCE := 400.0
const RIPPLE_FRAME_SECONDS := 1.0 / 7.0
const RIPPLE_COLUMNS := 3

@export var kind := Kind.POND
@export var catch_table: FishCatchTable
@export var present := true:
	set(value):
		present = value
		if not present:
			_ripple_age = -1.0
		_update_ripple()

var _user: WeakRef
var _revision := 0
var _ripple_remaining := RIPPLE_INTERVAL
var _ripple_age := -1.0

func _init() -> void:
	collision_layer = 0
	collision_mask = PhysicsLayers.PLAYER_SENSOR
	monitorable = false

func _enter_tree() -> void:
	add_to_group(GROUP)

func _ready() -> void:
	$Marker.hide()
	_update_ripple()

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or not present or not WorldActionContext.is_retained(self):
		return
	_ripple_remaining -= delta
	if _ripple_age >= 0.0:
		_ripple_age += delta
	if _ripple_remaining <= 0.0:
		_ripple_remaining = fposmod(_ripple_remaining, RIPPLE_INTERVAL) + RIPPLE_INTERVAL
		if _nearby_player():
			_ripple_age = 0.0
	if _ripple_age >= RIPPLE_COLUMNS * RIPPLE_FRAME_SECONDS:
		_ripple_age = -1.0
	_update_ripple()

func _update_ripple() -> void:
	var sprite := get_node_or_null(^"Ripple") as Sprite2D
	if sprite != null:
		sprite.visible = present and _ripple_age >= 0.0
		if sprite.visible:
			sprite.frame = mini(int(_ripple_age / RIPPLE_FRAME_SECONDS), RIPPLE_COLUMNS - 1)

func _nearby_player() -> bool:
	if not is_inside_tree():
		return false
	for actor in get_tree().get_nodes_in_group(&"player"):
		if _live(actor) and actor is Node2D and actor.can_process() \
				and WorldActionContext.belongs_to(self, actor) \
				and global_position.distance_to(actor.global_position) < RIPPLE_DISTANCE:
			return true
	return false

func available() -> bool:
	return present and _user == null and _live(self) and can_process() \
		and catch_table != null and catch_table.is_valid()

func in_use() -> bool:
	return _user != null

static func usable_rod(item: Item) -> bool:
	return Item.is_live(item) and item is DurabilityItem and item.durability > 0.0 \
		and item.resource is DurabilityItemResource \
		and item.get_item_id() in [PROJECT_BASIC_FISHING_ROD, PROJECT_SPINNING_FISHING_ROD] \
		and is_finite(item.resource.wear_per_use) and item.resource.wear_per_use > 0.0

static func overlapping(actor: Node) -> Array[FishNest]:
	var result: Array[FishNest] = []
	if not _live(actor):
		return result
	for nest in actor.get_tree().get_nodes_in_group(GROUP):
		if nest is FishNest and nest.available() and nest._reachable(actor):
			result.append(nest)
	return result

func fish(actor: Node, rod: DurabilityItem, random: RandomNumberGenerator) -> bool:
	if random == null or not usable_rod(rod) or not _can_use(actor) or not _reachable(actor):
		return false
	var status := actor.get("status") as PlayerStatus
	var inventory := actor.get("inventory") as PlayerInventory
	if not inventory.item_actions.can_access_item(rod):
		return false
	var save := {"kind": "fishing", "target": String(get_path()), "duration": FISH_SECONDS,
		"cancellable": true, "project_item_id": rod.get_item_id(),
		"sources": {"item": inventory.item_actions.describe_item_source(rod)}}
	var callbacks := _prepare_fishing(actor, rod, random)
	var started := status.begin_action(FISH_SECONDS, callbacks.complete, callbacks.cancel, false, save)
	if not started:
		callbacks.cancel.call()
	return started

func restore_action(actor: Node, rod: DurabilityItem, random: RandomNumberGenerator) -> Dictionary:
	if random == null or not available() or not _live(actor) or not _reachable(actor) or not usable_rod(rod):
		return {}
	var inventory := actor.get("inventory") as PlayerInventory
	var status := actor.get("status") as PlayerStatus
	if inventory == null or status == null or status.action_runner.active or not inventory.can_accept_item(rod):
		return {}
	return _prepare_fishing(actor, rod, random)

func _prepare_fishing(actor: Node, rod: DurabilityItem, random: RandomNumberGenerator) -> Dictionary:
	var inventory := actor.get("inventory") as PlayerInventory
	inventory.item_actions._track_action_sources({"item": rod})
	var source := inventory.item_actions.capture_item_source(rod)
	_revision += 1
	var revision := _revision
	_user = weakref(actor)
	actor.tree_exiting.connect(_release_use.bind(revision))
	return {"complete": _finish_fishing.bind(_user, inventory.data_generation, get_parent(), rod, rod.resource,
		source, catch_table, random, revision, WorldActionContext.world_owner(actor)), "cancel": _release_use.bind(revision)}

func _finish_fishing(actor_ref: WeakRef, generation: int, parent: Node, rod: DurabilityItem,
		resource: ItemResource, source: Dictionary, table: FishCatchTable,
		random: RandomNumberGenerator, revision: int, original_world: Node) -> void:
	if revision != _revision:
		return
	var actor := actor_ref.get_ref() as Node
	_release_use(revision)
	if not _can_use(actor) or not WorldActionContext.is_live(parent) or get_parent() != parent \
			or WorldActionContext.world_owner(actor) != original_world \
			or not _reachable(actor) or table != catch_table or not usable_rod(rod) or rod.resource != resource:
		return
	var inventory := actor.get("inventory") as PlayerInventory
	if inventory.data_generation != generation or not inventory.item_actions.is_item_source_current(rod, source):
		return
	var previous_random_state := random.state
	var project_item_id := table.roll(random)
	var item := ItemCreator.create_item_from_id(project_item_id) if project_item_id != FishCatchTable.NO_CATCH else null
	if project_item_id != FishCatchTable.NO_CATCH and item == null:
		random.state = previous_random_state
		return
	var committed := inventory.commit_action([{"item": rod, "wear": rod.resource.wear_per_use, "destroy_at_zero": true}], item, _consume_nest)
	if committed.is_empty():
		random.state = previous_random_state
		return
	if item != null:
		if committed.dropped:
			_feedback(actor, tr("My inventory is full. Dropped at my feet."), &"failure")
		_feedback(actor, tr("Gotcha!"), &"success")
	else:
		_feedback(actor, tr("Damn, slipped away."), &"failure")
	fished.emit(actor, project_item_id)

func _consume_nest() -> void:
	present = false

func _can_use(actor: Node) -> bool:
	if not available() or not _live(actor):
		return false
	var status := actor.get("status") as PlayerStatus
	var inventory := actor.get("inventory") as PlayerInventory
	var controls := actor.get("locks") as ControlLocks
	return status != null and status.can_use_item() and inventory != null and inventory.can_manage_items() \
		and controls != null and controls.allows(ControlLocks.INTERACT | ControlLocks.ITEMS)

func _reachable(actor: Node) -> bool:
	var probe := actor.get_node_or_null(^"HeatProbe") as Area2D
	return WorldActionContext.is_live(probe) and overlaps_area(probe) \
		and WorldActionContext.belongs_to(self, actor)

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
	var actor := _user.get_ref() as Node if _user != null else null
	if is_instance_valid(actor):
		var status := actor.get("status") as PlayerStatus
		if status != null:
			status.cancel_action()

func to_dict() -> Dictionary:
	return {"present": present, "kind": kind}

func valid_record(data: Dictionary) -> bool:
	return _user == null and data.get("present") is bool \
		and SaveRecord.integer(data.get("kind"), Kind.POND, Kind.COAST) and data.kind == kind

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	present = data.present
	return true
