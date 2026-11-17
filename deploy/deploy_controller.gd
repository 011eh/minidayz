class_name DeployController
extends Node

signal state_changed(state: State)
signal deployed(node: Node2D)
signal inventory_close_requested
signal inventory_open_requested

enum State { IDLE, PREVIEW, BUILDING }

const PREVIEW_INTERVAL := 0.1
const INITIAL_OFFSET := Vector2(50, 0)
const VALID_COLOR := Color(0, 1, 0, 1)
const INVALID_COLOR := Color(1, 0, 0, 0.5)
const GHOST_SHADER := preload("res://deploy/placement_ghost.gdshader")

@export var catalog: DeployableCatalog
var follow_mouse := true
var surface_query: Callable
var restricted_query: Callable
var entities_root: Node2D
var effect_rng: RandomNumberGenerator
var state := State.IDLE
var reason: StringName = &""
var preview_position := Vector2.ZERO
var variant_index := 0
var placement_angle := 0.0
var ghost: Sprite2D
var _entry: DeployableResource
var _items: Array[Item] = []
var _sources: Array[Dictionary] = []
var _descriptions: Array[Dictionary] = []
var _generation := -1
var _world: Node
var _parent: Node
var _refresh_remaining := 0.0
var _serial := 0
var _busy := false
var _action_owned := false
var _configuration := {}
var _entities: Node2D
var _entities_parent: Node
var _sound: AudioStreamPlayer2D
var _surface_query: Callable
var _restricted_query: Callable
var _effect_rng: RandomNumberGenerator

func _ready() -> void:
	_sound = AudioStreamPlayer2D.new()
	_sound.name = "BuildSound"
	add_child(_sound)
	if catalog == null:
		catalog = load("res://deploy/deployables.tres") as DeployableCatalog
	var actor := get_parent() as Node2D
	if actor != null:
		actor.tree_exiting.connect(cancel)

func _exit_tree() -> void:
	cancel()

func can_start(entry: DeployableResource, items: Array[Item]) -> bool:
	var actor := get_parent() as Node2D
	if _busy or state != State.IDLE or not _actor_live(actor) or entry == null \
			or catalog == null or not catalog.entries.has(entry) or not entry.matches(items):
		return false
	var inventory := actor.get("inventory") as PlayerInventory
	if inventory == null or not inventory.item_actions.can_act():
		return false
	for item in items:
		if not inventory.item_actions.can_access_item(item) \
				or inventory.item_actions.capture_item_source(item).is_empty() \
				or (entry.requires_equipped and not inventory.equipment_slots.has(item)):
			return false
	return true

func start(entry: DeployableResource, items: Array[Item]) -> bool:
	if not can_start(entry, items):
		return false
	_busy = true
	var actor := get_parent() as Node2D
	var inventory := actor.get("inventory") as PlayerInventory
	inventory_close_requested.emit()
	if not _actor_live(actor) or not inventory.item_actions.can_act():
		_busy = false
		return false
	_entry = entry
	_items = items.duplicate()
	_sources.clear()
	_descriptions.clear()
	for item in _items:
		_sources.append(inventory.item_actions.capture_item_source(item))
		_descriptions.append(inventory.item_actions.describe_item_source(item))
	_generation = inventory.data_generation
	_world = WorldActionContext.world_owner(actor)
	_parent = actor.get_parent()
	if entities_root == null:
		entities_root = actor.get_parent() as Node2D
	_entities = entities_root
	_entities_parent = entities_root.get_parent()
	_surface_query = surface_query
	_restricted_query = restricted_query
	_effect_rng = effect_rng
	_configuration = entry.configuration()
	_serial += 1
	variant_index = 0
	placement_angle = 0.0
	preview_position = actor.global_position + INITIAL_OFFSET if entry.placement == DeployableResource.Placement.PREVIEW else actor.global_position + entry.placement_offset
	state = State.PREVIEW
	(actor.get("locks") as ControlLocks).set_locked(self, ControlLocks.COMBAT | ControlLocks.ITEMS | ControlLocks.INTERACT, true)
	_create_ghost()
	refresh()
	_busy = false
	state_changed.emit(state)
	if entry.placement == DeployableResource.Placement.AT_FEET:
		var started := confirm()
		if not started:
			cancel()
		return started
	return state != State.IDLE

func set_preview_position(value: Vector2, clamp_to_player := false) -> void:
	if state != State.PREVIEW or _entry.placement != DeployableResource.Placement.PREVIEW or not value.is_finite():
		return
	var actor := get_parent() as Node2D
	preview_position = actor.global_position + (value - actor.global_position).limit_length(PlacementRules.MAX_DISTANCE) if clamp_to_player else value
	if is_instance_valid(ghost):
		ghost.global_position = preview_position

func rotate() -> bool:
	if _busy or state != State.PREVIEW or _entry.placement != DeployableResource.Placement.PREVIEW:
		return false
	if _entry.variants.size() == 1 and is_zero_approx(_entry.rotation_step):
		return false
	variant_index = (variant_index + 1) % _entry.variants.size()
	placement_angle = wrapf(placement_angle + _entry.rotation_step, -PI, PI)
	_update_ghost()
	refresh()
	return true

func refresh() -> StringName:
	if state == State.IDLE:
		return &"invalid_context"
	reason = _placement_reason()
	if is_instance_valid(ghost):
		ghost.modulate = VALID_COLOR if reason == &"" else INVALID_COLOR
	return reason

func confirm() -> bool:
	if _busy or state != State.PREVIEW:
		return false
	if not _sources_current():
		cancel()
		return false
	if refresh() != &"":
		_feedback()
		return false
	_busy = true
	var actor := get_parent() as Node2D
	var inventory := actor.get("inventory") as PlayerInventory
	var status := actor.get("status") as PlayerStatus
	state = State.BUILDING
	(actor.get("locks") as ControlLocks).remove_lock(self)
	if not _sources_current() or not inventory.item_actions.can_act() \
			or not _items.all(func(item): return inventory.item_actions.can_access_item(item)):
		_reset()
		_busy = false
		return false
	var roles := {}
	var saved_sources := {}
	for index in _items.size():
		roles[str(index)] = _items[index]
		saved_sources[str(index)] = _descriptions[index].duplicate(true)
	inventory.item_actions._track_action_sources(roles, _entry.requires_equipped)
	var save := {"kind": "deployment", "duration": _entry.build_seconds, "cancellable": true,
		"catalog": catalog.resource_path, "entry": String(_entry.key), "variant": variant_index,
		"angle": placement_angle, "position": [preview_position.x, preview_position.y], "sources": saved_sources}
	_action_owned = true
	var started := status.begin_action(_entry.build_seconds, _finish.bind(_serial), _abort.bind(_serial), false, save)
	if not started:
		_reset()
	elif state == State.BUILDING and _entry.build_sound != null:
		_sound.stream = AudioStreams.one_shot(_entry.build_sound)
		_sound.play()
	_busy = false
	state_changed.emit(state)
	return started

func can_restore_action() -> bool:
	return not _busy and state == State.IDLE

func restore_action(data: Dictionary) -> Dictionary:
	var actor := get_parent() as Player
	if not can_restore_action() or not WorldActionContext.is_live(actor) or not actor.can_bind_saved_action() \
			or not SaveRecord.json_value(data) or data.get("kind") != "deployment" or catalog == null \
			or data.get("catalog") != catalog.resource_path or not data.get("entry") is String \
			or data.get("cancellable") != true or data.get("interrupt_on_hit") != false \
			or not SaveRecord.vector(data.get("position")) or not data.get("sources") is Dictionary \
			or not WorldActionContext.belongs_to(entities_root, actor):
		return {}
	var entry := catalog.for_key(StringName(data.entry))
	if entry == null or data.get("duration") != entry.build_seconds \
			or not SaveRecord.number(data.get("remaining"), 0.0, entry.build_seconds) \
			or not SaveRecord.integer(data.get("variant"), 0, entry.variants.size() - 1) \
			or not SaveRecord.number(data.get("angle"), -PI, PI) or data.angle >= PI \
			or data.sources.size() != entry.components.size():
		return {}
	if (is_zero_approx(entry.rotation_step) and data.angle != 0.0) \
			or (not is_zero_approx(entry.rotation_step) and not is_equal_approx(data.angle / entry.rotation_step, round(data.angle / entry.rotation_step))):
		return {}
	var position := Vector2(data.position[0], data.position[1])
	if entry.placement == DeployableResource.Placement.AT_FEET and position != actor.global_position + entry.placement_offset:
		return {}
	var inventory := actor.inventory
	var items: Array[Item] = []
	for index in data.sources.size():
		if not data.sources.get(str(index)) is Dictionary:
			return {}
		var item := inventory.item_actions.resolve_item_source(data.sources[str(index)])
		if item == null or (entry.requires_equipped and not inventory.equipment_slots.has(item)):
			return {}
		items.append(item)
	if not entry.matches(items):
		return {}
	_busy = true
	_entry = entry
	_items = items
	_sources.clear()
	_descriptions.clear()
	for item in _items:
		_sources.append(inventory.item_actions.capture_item_source(item))
		_descriptions.append(inventory.item_actions.describe_item_source(item))
	_generation = inventory.data_generation
	_world = WorldActionContext.world_owner(actor)
	_parent = actor.get_parent()
	_entities = entities_root
	_entities_parent = entities_root.get_parent()
	_surface_query = surface_query
	_restricted_query = restricted_query
	_effect_rng = effect_rng
	_configuration = entry.configuration()
	variant_index = int(data.variant)
	placement_angle = float(data.angle)
	preview_position = position
	var valid := _sources_current(true) and _placement_reason() == &"" and _sources_current(true)
	if not valid:
		_clear_sources()
		_busy = false
		return {}
	_serial += 1
	state = State.BUILDING
	_action_owned = true
	var roles := {}
	for index in _items.size():
		roles[str(index)] = _items[index]
	inventory.item_actions._track_action_sources(roles, entry.requires_equipped)
	_create_ghost()
	reason = &""
	ghost.modulate = VALID_COLOR
	_busy = false
	return {"complete": _finish.bind(_serial), "cancel": _abort.bind(_serial)}

func cancel() -> bool:
	if _busy or state == State.IDLE:
		return false
	var actor := get_parent() as Node2D
	var status := actor.get("status") as PlayerStatus if is_instance_valid(actor) else null
	if _action_owned and is_instance_valid(status) and status.action_runner.active:
		status.cancel_action()
	else:
		_reset()
	return true

func set_inventory_open(opened: bool) -> void:
	if opened:
		cancel()

func _physics_process(delta: float) -> void:
	if state == State.IDLE or _busy:
		return
	var actor := get_parent() as Node2D
	if not _sources_current() or (state == State.PREVIEW and (actor.get("status") as PlayerStatus).action_runner.active):
		cancel()
		return
	if state == State.PREVIEW and _entry.placement == DeployableResource.Placement.PREVIEW and follow_mouse:
		set_preview_position(actor.get_global_mouse_position(), true)
	_refresh_remaining -= delta
	if _refresh_remaining <= 0.0:
		_refresh_remaining = PREVIEW_INTERVAL
		refresh()

func _unhandled_input(event: InputEvent) -> void:
	if state == State.IDLE:
		return
	var handled := false
	if event.is_action_pressed(&"ui_cancel"):
		handled = cancel()
	elif event.is_action_pressed(&"toggle_inventory") and state == State.PREVIEW:
		handled = cancel()
		if handled:
			inventory_open_requested.emit()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			handled = cancel()
		elif event.button_index == MOUSE_BUTTON_LEFT and state == State.PREVIEW:
			confirm()
			handled = true
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		handled = rotate()
	if handled:
		get_viewport().set_input_as_handled()

func _finish(serial: int) -> void:
	if serial != _serial or state != State.BUILDING:
		return
	_busy = true
	_action_owned = false
	var actor := get_parent() as Node2D
	if not _sources_current() or _placement_reason() != &"":
		_reset()
		_busy = false
		return
	var inventory := actor.get("inventory") as PlayerInventory
	if not inventory.item_actions.can_act():
		_reset()
		_busy = false
		return
	for index in _items.size():
		if not inventory.item_actions.is_item_source_current(_items[index], _sources[index]):
			_reset()
			_busy = false
			return
	var node := _entry.variants[variant_index].scene.instantiate() as Node2D
	if node == null:
		_reset()
		_busy = false
		return
	node.transform = entities_root.global_transform.affine_inverse() * Transform2D(placement_angle, preview_position)
	if node is Trap and not node.configure(effect_rng, actor):
		node.free()
		_reset()
		_busy = false
		return
	var committed := inventory.commit_action(_entry.costs(_items), null, Callable(), false,
		entities_root.add_child.bind(node, true))
	if committed.is_empty():
		node.free()
		_reset()
		_busy = false
		return
	_reset()
	_busy = false
	deployed.emit(node)

func _abort(serial: int) -> void:
	if serial == _serial:
		_action_owned = false
		_reset()

func _sources_current(saved_binding := false) -> bool:
	var actor := get_parent() as Node2D
	var actor_live: bool = _actor_live(actor) or (saved_binding and WorldActionContext.is_live(self) \
		and actor is Player and WorldActionContext.is_live(actor) and actor.can_bind_saved_action() \
		and actor.can_process() and actor.status.health > 0.0)
	if not actor_live or actor.get_parent() != _parent or not WorldActionContext.is_live(_world) \
			or WorldActionContext.world_owner(actor) != _world or entities_root != _entities \
			or surface_query != _surface_query or restricted_query != _restricted_query \
			or effect_rng != _effect_rng \
			or not WorldActionContext.belongs_to(entities_root, actor):
		return false
	if entities_root.get_parent() != _entities_parent:
		return false
	var inventory := actor.get("inventory") as PlayerInventory
	if inventory == null or inventory.data_generation != _generation or not _entry.matches(_items) \
			or _entry.configuration() != _configuration:
		return false
	for index in _items.size():
		if not inventory.can_accept_item(_items[index]) \
				or not _source_description_current(inventory, index) \
				or (not _sources[index].ground and PlayerInventory.get_inventory_owner(_items[index]) != _sources[index].owner):
			return false
		if _sources[index].ground:
			var node := _sources[index].world_item as Node
			if not WorldActionContext.belongs_to(node, actor) or node.get_parent() != _sources[index].parent:
				return false
		if _entry.requires_equipped and not inventory.equipment_slots.has(_items[index]):
			return false
	return true

func _source_description_current(inventory: PlayerInventory, index: int) -> bool:
	var current := inventory.item_actions.describe_item_source(_items[index])
	var expected := _descriptions[index].duplicate(true)
	if _entry.requires_equipped and _items[index] is DurabilityItem:
		if _items[index].durability <= 0.0 or current.is_empty():
			return false
		# Incoming damage may wear equipped gear while its identity and slot stay valid.
		expected.item_state = current.item_state
	return current == expected

func _actor_live(actor: Node2D) -> bool:
	return WorldActionContext.is_live(self) and actor is Player and WorldActionContext.is_live(actor) \
		and WorldActionContext.is_live(actor.status) and actor.can_process() \
		and actor.get("input_enabled") == true \
		and (actor.get("status") as PlayerStatus).health > 0.0

func _placement_reason() -> StringName:
	return PlacementRules.check(get_parent() as Node2D, _entry, variant_index, preview_position,
		placement_angle, surface_query, restricted_query)

func _create_ghost() -> void:
	ghost = Sprite2D.new()
	ghost.top_level = true
	ghost.z_index = 10
	var material := ShaderMaterial.new()
	material.shader = GHOST_SHADER
	ghost.material = material
	add_child(ghost)
	_update_ghost()

func _update_ghost() -> void:
	var variant := _entry.variants[variant_index]
	ghost.texture = variant.ghost_texture
	ghost.hframes = variant.ghost_hframes
	ghost.vframes = variant.ghost_vframes
	ghost.frame = variant.ghost_frame
	ghost.centered = variant.ghost_centered
	ghost.offset = variant.ghost_offset
	ghost.global_position = preview_position
	ghost.rotation = placement_angle

func _reset() -> void:
	if is_instance_valid(_sound):
		_sound.stop()
	var actor := get_parent() as Node2D
	state = State.IDLE
	_action_owned = false
	_clear_sources()
	if is_instance_valid(ghost):
		ghost.queue_free()
	ghost = null
	if is_instance_valid(actor):
		var locks := actor.get("locks") as ControlLocks
		if is_instance_valid(locks):
			locks.remove_lock(self)
	state_changed.emit(state)

func _clear_sources() -> void:
	_entry = null
	_items.clear()
	_sources.clear()
	_descriptions.clear()
	_configuration.clear()

func _feedback() -> void:
	var actor := get_parent()
	if WorldActionContext.is_live(actor) and actor.has_method("show_message"):
		actor.call("show_message", tr("I can't build here."), &"failure")
