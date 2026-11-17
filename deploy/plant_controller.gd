class_name PlantController
extends Node

signal planted(crop: Crop)
signal inventory_close_requested

const PLANT_SECONDS := 5.0
const SEED_WEAR := 20.0
const CROP_OFFSET := Vector2(0, 10)
const PLANT_SOUND := preload("res://asset/media/action/planting_seeds.ogg")
const TOOLS := [preload("res://item/res/melee_weapon/shovel.tres"),
	preload("res://item/res/melee_weapon/pickaxe.tres"), preload("res://item/res/melee_weapon/pitchfork.tres")]
const SEED_PACKS := [preload("res://item/res/craft/tomato_seeds_pack.tres"),
	preload("res://item/res/craft/pepper_seeds_pack.tres"), preload("res://item/res/craft/zucchini_seeds_pack.tres")]
const CROPS := {
	preload("res://item/res/craft/tomato_seeds_pack.tres"): "res://environment/objects/crop_tomato.tscn",
	preload("res://item/res/craft/pepper_seeds_pack.tres"): "res://environment/objects/crop_pepper.tscn",
	preload("res://item/res/craft/zucchini_seeds_pack.tres"): "res://environment/objects/crop_squash.tscn",
	preload("res://item/res/status_item/tomato.tres"): "res://environment/objects/crop_tomato.tscn",
	preload("res://item/res/status_item/bell_pepper.tres"): "res://environment/objects/crop_pepper.tscn",
	preload("res://item/res/status_item/zucchini.tres"): "res://environment/objects/crop_squash.tscn",
}

var entities_root: Node2D
var soil_query: Callable
var vehicle_query: Callable
var restricted_query: Callable
var effect_rng: RandomNumberGenerator
var active := false
var _busy := false
var _record := {}
var _sound: AudioStreamPlayer2D

func _ready() -> void:
	_sound = AudioStreamPlayer2D.new()
	_sound.stream = AudioStreams.one_shot(PLANT_SOUND)
	add_child(_sound)
	get_parent().tree_exiting.connect(cancel)
	(get_parent().get_node(^"WeaponHands") as WeaponHands).held_weapon_changed.connect(_on_held_weapon_changed)

func _exit_tree() -> void:
	cancel()

static func usable_source(item: Item) -> bool:
	return Item.is_live(item) and CROPS.has(item.resource) \
		and ((item is DurabilityItem and SEED_PACKS.has(item.resource) and item.durability > 0.0) \
		or (item is NumberItem and not SEED_PACKS.has(item.resource) and item.number > 0))

func placement_reason() -> StringName:
	var actor := get_parent() as Player
	if not _actor_live(actor):
		return &"invalid_context"
	return _location_reason(actor)

func _location_reason(actor: Player) -> StringName:
	if not WorldActionContext.belongs_to(entities_root, actor) or not soil_query.is_valid():
		return &"invalid_context"
	if vehicle_query.is_valid() and vehicle_query.call(actor):
		return &"in_vehicle"
	if not _tool_live(actor):
		return &"requires_gardening_tool"
	var reason: StringName = soil_query.call(actor.global_position)
	if reason != &"":
		return reason
	if restricted_query.is_valid() and restricted_query.call(actor, actor.global_position):
		return &"restricted_location"
	var probe := actor.get_node_or_null(^"HeatProbe/Shape") as CollisionShape2D
	if not WorldActionContext.is_live(probe) or probe.disabled or probe.shape == null:
		return &"invalid_context"
	for node in actor.get_tree().get_nodes_in_group(&"heat_source"):
		var source := node as HeatSource
		if source == null or not WorldActionContext.belongs_to(source, actor) or not source.is_available() or not source.is_warm_zone:
			continue
		for owner_id in source.get_shape_owners():
			if source.is_shape_owner_disabled(owner_id):
				continue
			var transform := source.global_transform * source.shape_owner_get_transform(owner_id)
			for index in source.shape_owner_get_shape_count(owner_id):
				if probe.shape.collide(probe.global_transform, source.shape_owner_get_shape(owner_id, index), transform):
					return &"warm_zone"
	return &""

func start(item: Item) -> bool:
	var actor := get_parent() as Player
	if _busy or active or not usable_source(item) or not _actor_live(actor) \
			or not actor.inventory.item_actions.can_access_item(item):
		return false
	var reason := placement_reason()
	if reason != &"":
		_feedback(reason)
		return false
	_busy = true
	inventory_close_requested.emit()
	if not _actor_live(actor) or not actor.inventory.item_actions.can_access_item(item) or placement_reason() != &"":
		_busy = false
		return false
	var service := actor.inventory.item_actions
	var providers := service.providers.filter(func(provider): return provider is PlantProvider)
	if providers.is_empty():
		_busy = false
		return false
	var tool := actor.weapon_hands.held_item()
	_record = _make_record(actor, item, tool, providers[0])
	service._track_action_sources({"item": item, "tool": tool})
	var save := {"kind": "planting", "duration": PLANT_SECONDS, "cancellable": true,
		"crop_scene": CROPS[item.resource], "project_item_id": item.get_item_id(),
		"position": [actor.global_position.x, actor.global_position.y],
		"sources": {"item": _record.description.duplicate(true), "tool": _record.tool_description.duplicate(true)}}
	active = true
	var started := actor.status.begin_action(PLANT_SECONDS, _finish, _release, false, save)
	if started and active:
		_sound.play()
	else:
		_release()
	_busy = false
	return started

func _make_record(actor: Player, item: Item, tool: Item, provider: PlantProvider) -> Dictionary:
	var service := actor.inventory.item_actions
	return {"item": item, "resource": item.resource, "state": item.to_dict(),
		"source": service.capture_item_source(item), "description": service.describe_item_source(item),
		"tool": tool, "tool_resource": tool.resource, "tool_state": tool.to_dict(),
		"tool_description": service.describe_item_source(tool), "generation": actor.inventory.data_generation,
		"service": service, "provider": provider, "parent": actor.get_parent(), "world": WorldActionContext.world_owner(actor),
		"entities": entities_root, "entities_parent": entities_root.get_parent(), "soil": soil_query,
		"vehicle": vehicle_query, "restricted": restricted_query, "rng": effect_rng}

func can_restore_action() -> bool:
	return not _busy and not active

func restore_action(data: Dictionary) -> Dictionary:
	var actor := get_parent() as Player
	if not can_restore_action() or not WorldActionContext.is_live(actor) or not actor.can_bind_saved_action() \
			or not SaveRecord.json_value(data) or data.get("kind") != "planting" \
			or data.get("duration") != PLANT_SECONDS or not SaveRecord.number(data.get("remaining"), 0.0, PLANT_SECONDS) \
			or data.get("cancellable") != true or data.get("interrupt_on_hit") != false \
			or not SaveRecord.vector(data.get("position")) or not data.get("sources") is Dictionary \
			or data.sources.size() != 2 or not data.sources.get("item") is Dictionary or not data.sources.get("tool") is Dictionary:
		return {}
	var service := actor.inventory.item_actions
	var item := service.resolve_item_source(data.sources.item)
	var tool := service.resolve_item_source(data.sources.tool)
	var provider := service._find_provider(&"planting") as PlantProvider
	if not usable_source(item) or not _tool_live(actor) or actor.weapon_hands.held_item() != tool or provider == null \
			or data.get("project_item_id") != item.get_item_id() or data.get("crop_scene") != CROPS[item.resource] \
			or actor.global_position != Vector2(data.position[0], data.position[1]):
		return {}
	_busy = true
	_record = _make_record(actor, item, tool, provider)
	var valid := _sources_current(true) and _location_reason(actor) == &"" and _sources_current(true)
	if not valid:
		_record.clear()
		_busy = false
		return {}
	service._track_action_sources({"item": item, "tool": tool})
	active = true
	_busy = false
	return {"complete": _finish, "cancel": _release}

func cancel() -> bool:
	if _busy or not active:
		return false
	var actor := get_parent() as Player
	if is_instance_valid(actor) and actor.status.action_runner.active:
		actor.status.cancel_action()
	else:
		_release()
	return true

func _physics_process(_delta: float) -> void:
	if active and not _busy and not _sources_current():
		cancel()

func _on_held_weapon_changed(_slot: PlayerInventory.EquipmentType) -> void:
	if active and not _busy and not _sources_current():
		cancel()

func _finish() -> void:
	_busy = true
	var actor := get_parent() as Player
	if not _sources_current() or not actor.inventory.item_actions.is_item_source_current(_record.item, _record.source) \
			or not actor.inventory.item_actions.can_access_item(_record.tool):
		_release()
		_busy = false
		return
	var reason := placement_reason()
	if reason != &"":
		_release()
		_busy = false
		_feedback(reason)
		return
	var item := _record.item as Item
	var crop := load(CROPS[item.resource]).instantiate() as Crop
	if crop == null:
		_release()
		_busy = false
		return
	crop.position = entities_root.to_local(actor.global_position + CROP_OFFSET)
	crop.bind_planter(actor)
	if effect_rng != null:
		crop.apply_spawn_rng(effect_rng)
	var cost := {"item": item, "wear": SEED_WEAR, "destroy_at_zero": true} if SEED_PACKS.has(item.resource) \
		else {"item": item, "amount": 1}
	var committed := actor.inventory.commit_action([cost], null, Callable(), false, entities_root.add_child.bind(crop, true))
	_release()
	_busy = false
	if committed.is_empty():
		crop.free()
		return
	actor.show_message(tr("Planted."), &"success")
	planted.emit(crop)

func _sources_current(saved_binding := false) -> bool:
	var actor := get_parent() as Player
	var actor_live: bool = _actor_live(actor) or (saved_binding and WorldActionContext.is_live(self) \
		and WorldActionContext.is_live(actor) and actor.can_bind_saved_action() and actor.can_process() and actor.status.health > 0.0)
	if not actor_live or _record.is_empty() or actor.get_parent() != _record.parent \
			or WorldActionContext.world_owner(actor) != _record.world or entities_root != _record.entities \
			or not WorldActionContext.belongs_to(entities_root, actor) or entities_root.get_parent() != _record.entities_parent \
			or soil_query != _record.soil or vehicle_query != _record.vehicle \
			or restricted_query != _record.restricted or effect_rng != _record.rng:
		return false
	var inventory := actor.inventory
	var item := _record.item as Item
	var tool := _record.tool as Item
	return inventory.item_actions == _record.service and inventory.data_generation == _record.generation \
		and inventory.item_actions.providers.has(_record.provider) \
		and usable_source(item) and item.resource == _record.resource and item.to_dict() == _record.state \
		and inventory.can_accept_item(item) and inventory.item_actions.describe_item_source(item) == _record.description \
		and _tool_live(actor) and actor.weapon_hands.held_item() == tool and tool.resource == _record.tool_resource \
		and tool.to_dict() == _record.tool_state and inventory.item_actions.describe_item_source(tool) == _record.tool_description

func _tool_live(actor: Player) -> bool:
	var hands := actor.weapon_hands
	var tool := hands.held_item() as DurabilityItem if WorldActionContext.is_live(hands) and hands.is_melee() else null
	return Item.is_live(tool) and TOOLS.has(tool.resource) and tool.durability > 0.0 \
		and PlayerInventory.get_inventory_owner(tool) == actor.inventory

func _actor_live(actor: Player) -> bool:
	return WorldActionContext.is_live(self) and WorldActionContext.is_live(actor) and actor.can_process() \
		and actor.input_enabled and actor.status.health > 0.0

func _release() -> void:
	active = false
	_record.clear()
	if is_instance_valid(_sound):
		_sound.stop()

func _feedback(reason: StringName) -> void:
	var actor := get_parent() as Player
	if _actor_live(actor):
		var message := "I can't plant here."
		if reason == &"in_vehicle":
			message = "I can't do that inside a vehicle."
		elif reason == &"requires_gardening_tool":
			message = "It requires a pickaxe, pitchfork or shovel."
		actor.show_message(tr(message), &"failure")
