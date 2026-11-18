class_name BunkerHost
extends Node

signal visit_changed
signal transition_finished

const SCENES := [preload("res://bunker/bunker_world.tscn"), preload("res://bunker/bunker_depth_2.tscn"),
	preload("res://bunker/bunker_depth_3.tscn")]
const OUTSIDE_MAP_MARGIN := 1680.0
const FADE_SECONDS := 0.3
const EXIT_REACH_RADIUS := 32.0

var world: GameWorld
var bunker: BunkerWorld
var environment := BunkerEnvironment.new()
var dialog: Dialog
var veil := ColorRect.new()
var transitioning := false
var _pending_actor: Player
var _pending_entrance: BunkerEntrance
var _pending_exit := false
var _resident: Player
var _entrance: BunkerEntrance
var _transition_actor: Player
var _fade: Tween
var _surface_modes: Array[Dictionary] = []
var _surface_visibility: Array[Dictionary] = []
var _surface_audio: Array[Dictionary] = []
var _noise_connections: Array[Callable] = []
var _confirmation_tree: SceneTree
var _confirmation_process_mode: Node.ProcessMode

func setup(host_world: GameWorld) -> void:
	world = host_world
	add_child(environment)
	var menu_layer := CanvasLayer.new()
	menu_layer.name = &"BunkerMenu"
	menu_layer.layer = 5
	add_child(menu_layer)
	dialog = preload("res://gui/dialog/dialog.tscn").instantiate()
	dialog.visible = false
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	menu_layer.add_child(dialog)
	dialog.confirmed.connect(_confirm_entry)
	dialog.canceled.connect(_clear_pending)
	dialog.get_node("Background/Title").text = tr("Enter bunker?")
	dialog.get_node("Background/Button/ButtonLabel").text = tr("Enter")
	veil.name = &"TransitionVeil"
	veil.color = Color.BLACK
	veil.modulate.a = 0.0
	veil.visible = false
	menu_layer.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func connect_entrance(entrance: BunkerEntrance) -> void:
	if not entrance.entry_requested.is_connected(request_entry):
		entrance.entry_requested.connect(request_entry)

func request_entry(actor: Player, entrance: BunkerEntrance) -> void:
	if not is_inside_tree() or get_tree().paused or not _can_enter(actor, entrance) or dialog.visible:
		return
	_pending_actor = actor
	_pending_entrance = entrance
	dialog.get_node("Background/Title").text = tr("Enter bunker?")
	dialog.get_node("Background/Button/ButtonLabel").text = tr("Enter")
	_show_confirmation(actor)

func _show_confirmation(actor: Player) -> void:
	actor.locks.set_locked(dialog, ControlLocks.ALL, true)
	_confirmation_tree = get_tree()
	_confirmation_process_mode = process_mode
	process_mode = Node.PROCESS_MODE_ALWAYS
	dialog.show()
	_confirmation_tree.paused = true

func _can_enter(actor: Player, entrance: BunkerEntrance) -> bool:
	return WorldActionContext.belongs_to(world, actor) and world.player == actor and actor.can_process() \
		and actor.status.health > 0.0 and not actor.is_driving() and actor.locks.allows(ControlLocks.INTERACT) and not transitioning \
		and not world.world_state.in_bunker and WorldActionContext.belongs_to(world, entrance) \
		and entrance.can_process() and entrance.reopen_remaining == 0.0 \
		and _touching_interaction(actor, entrance.get_node("Interaction"))

func _touching_interaction(actor: Player, interaction: Area2D) -> bool:
	var reach := actor.detection_area.reach_area
	if not reach.overlaps_area(interaction):
		return false
	# Pause stops contact updates. Recheck current transforms before accepting a restored or moved actor.
	return BunkerContact.overlaps_current_shapes(reach, interaction)

func _confirm_entry(_value: Variant) -> void:
	var actor := _pending_actor
	var entrance := _pending_entrance
	var leaving := _pending_exit
	_clear_pending()
	if leaving:
		if _can_exit(actor):
			_start_transition(actor)
			_fade.tween_callback(_finish_exit)
	else:
		enter(actor, entrance)

func _clear_pending() -> void:
	if is_instance_valid(_pending_actor):
		_pending_actor.locks.remove_lock(dialog)
	_pending_actor = null
	_pending_entrance = null
	_pending_exit = false
	dialog.hide()
	if _confirmation_tree != null:
		_confirmation_tree.paused = false
		_confirmation_tree = null
		process_mode = _confirmation_process_mode

func enter(actor: Player, entrance: BunkerEntrance) -> bool:
	if not _can_enter(actor, entrance) or not actor.locks.allows(ControlLocks.ALL) \
			or world.ground.level < 1 or world.ground.level > SCENES.size():
		return false
	_start_transition(actor)
	_fade.tween_callback(_finish_entry.bind(actor, entrance))
	return true

func _start_transition(actor: Player) -> void:
	transitioning = true
	_transition_actor = actor
	actor.locks.set_locked(self, ControlLocks.ALL, true)
	veil.show()
	_fade = create_tween()
	_fade.tween_property(veil, "modulate:a", 1.0, FADE_SECONDS)

func _finish_entry(actor: Player, entrance: BunkerEntrance) -> void:
	if not is_instance_valid(actor) or not WorldActionContext.is_live(actor) or world.player != actor or actor.status.health <= 0.0 \
			or not is_instance_valid(entrance) or not WorldActionContext.is_live(entrance) or entrance.reopen_remaining > 0.0:
		_cancel_transition()
		return
	_resident = actor
	_entrance = entrance
	world.world_state.enter(world.ground.level, actor.global_position, world.get_path_to(entrance))
	bunker = SCENES[world.world_state.bunker_depth - 1].instantiate()
	bunker.name = &"Bunker"
	bunker.position = world.ground.position + Vector2(0, WorldGrid.SIZE_IN_BLOCKS * WorldGrid.BLOCK_PX + OUTSIDE_MAP_MARGIN)
	world.add_child(bunker)
	var bus := NoiseBus.new()
	bus.name = &"NoiseBus"
	bunker.add_child(bus)
	bunker.initialize(hash([world.ground.world_seed, world.world_state.bunker_depth, TimeSystem.survival_seconds]), bus)
	bunker.creature_spawner.perception_radius_query = world._perception_radius_for
	bunker.creature_spawner.creature_killed.connect(world._on_creature_killed)
	bunker.creature_spawner.creature_damaged.connect(world._on_creature_damaged)
	_install_exit()
	_move_actor(actor, bunker.entities, bunker.spawn_position())
	_pause_surface()
	environment.activate(world)
	world.bind_player(actor)
	visit_changed.emit()
	_fade_back()

func _install_exit() -> void:
	var exit := BunkerExit.new()
	exit.name = &"Interaction"
	exit.collision_layer = PhysicsLayers.INTERACTION
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = EXIT_REACH_RADIUS
	shape.shape = circle
	exit.add_child(shape)
	bunker.get_node("Exit").add_child(exit)
	exit.exit_requested.connect(request_exit)

func request_exit(actor: Player) -> void:
	if not is_inside_tree() or get_tree().paused or dialog.visible or not _can_exit(actor):
		return
	_pending_actor = actor
	_pending_exit = true
	dialog.get_node("Background/Title").text = tr("Leave bunker?")
	dialog.get_node("Background/Button/ButtonLabel").text = tr("Leave")
	_show_confirmation(actor)

func _can_exit(actor: Player) -> bool:
	return not transitioning and WorldActionContext.is_live(bunker) and is_instance_valid(actor) \
		and world.player == actor and WorldActionContext.belongs_to(bunker, actor) and actor.status.health > 0.0 \
		and actor.locks.allows(ControlLocks.ALL) and actor.can_process() \
		and _touching_interaction(actor, bunker.get_node("Exit/Interaction"))

func _finish_exit() -> void:
	_return_to_surface()
	_fade_back()

func return_dead_player_to_surface(actor: Player) -> bool:
	if not WorldActionContext.is_live(world) or not WorldActionContext.is_live(actor) \
			or not world.is_ancestor_of(actor) or world.player != actor or actor.status.health > 0.0:
		return false
	_clear_pending()
	_cancel_transition()
	_return_to_surface()
	return actor.get_parent() == world.entities and not world.world_state.in_bunker

func _return_to_surface() -> void:
	if not world.world_state.in_bunker:
		return
	if is_instance_valid(_resident) and WorldActionContext.is_live(_resident):
		_move_actor(_resident, world.entities, world.world_state.surface_position)
	environment.deactivate()
	_restore_surface()
	world.world_state.leave()
	if is_instance_valid(_entrance) and WorldActionContext.is_live(_entrance):
		_entrance.close_after_exit()
	if is_instance_valid(bunker):
		world.remove_child(bunker)
		bunker.queue_free()
	bunker = null
	_resident = null
	_entrance = null
	world.bind_player(world.player if is_instance_valid(world.player) and WorldActionContext.is_live(world.player) else null)
	visit_changed.emit()

func _fade_back() -> void:
	_fade = create_tween()
	_fade.tween_property(veil, "modulate:a", 0.0, FADE_SECONDS)
	_fade.tween_callback(_complete_transition)

func _complete_transition() -> void:
	if is_instance_valid(_transition_actor):
		_transition_actor.locks.remove_lock(self)
	_transition_actor = null
	transitioning = false
	veil.hide()
	transition_finished.emit()

func _cancel_transition() -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	veil.modulate.a = 0.0
	_complete_transition()

func _move_actor(actor: Player, target: Node2D, position: Vector2) -> void:
	if actor.get_parent() != target:
		actor.reparent(target)
	actor.global_position = position
	actor.reset_physics_interpolation()

func prepare_binding(value: Player) -> void:
	if _pending_actor != value and dialog != null:
		_clear_pending()
	if transitioning and _transition_actor != value:
		_cancel_transition()
	if not world.world_state.in_bunker or not WorldActionContext.is_live(bunker):
		return
	if value != null and value != _resident:
		if is_instance_valid(_resident) and WorldActionContext.is_live(_resident):
			_move_actor(_resident, world.entities, world.world_state.surface_position)
		environment.bind_actor(null)
		world.world_state.surface_position = value.global_position
		_resident = value
		_move_actor(value, bunker.entities, bunker.spawn_position())

func configure_binding(value: Player) -> void:
	if not world.world_state.in_bunker or not WorldActionContext.is_live(bunker):
		return
	# Listener assignment avoids resetting a paused crowd scheduler during a binding change.
	world.creature_spawner.player = null
	world.creature_spawner.voices.listener = null
	for creature in world.creature_spawner.creatures():
		creature.target = null
	world.loot_service.set_players([])
	world.vehicle_spawner.set_player(null)
	bunker.bind_player(value)
	if value != null:
		environment.bind_actor(value)
		value.inventory.world_root = bunker
		value.item_drop_target.container = bunker.entities
		value.item_drop_target.register_ground_item = bunker.loot_service.register_ground_item
		world._configure_player_camera(bunker.pixel_bounds())

func placement_reason(_shape: Shape2D, _transform: Transform2D) -> StringName:
	return &"Cannot deploy in bunker"

func planting_reason(_position: Vector2) -> StringName:
	return &"Cannot plant in bunker"

func restrict_deployment(_actor: Node2D, _position: Vector2) -> bool:
	return world.world_state.in_bunker

func _pause_surface() -> void:
	for branch in [world.ground, world.entities]:
		_surface_visibility.append({"node": branch, "visible": branch.visible})
		branch.hide()
	for branch in [world.ground, world.entities, world.loot_service, world.creature_spawner,
			world.vehicle_spawner, world.creature_spawner.voices]:
		_disable_branch(branch, true)
	_disconnect_surface_noise()

func _disable_branch(node: Node, is_root := false) -> void:
	for child in node.get_children():
		_disable_branch(child)
	if node is AudioStreamPlayer2D:
		_surface_audio.append({"node": node, "paused": node.stream_paused})
	if is_root or node.process_mode != Node.PROCESS_MODE_INHERIT:
		_surface_modes.append({"node": node, "mode": node.process_mode})
		node.process_mode = Node.PROCESS_MODE_DISABLED
	if node is AudioStreamPlayer2D:
		node.stream_paused = true

func _disconnect_surface_noise() -> void:
	var bus := world.get_node("NoiseBus") as NoiseBus
	for connection in bus.noise_emitted.get_connections():
		var callback: Callable = connection.callable
		var listener := callback.get_object() as Node
		if listener != null and world.entities.is_ancestor_of(listener):
			if not _noise_connections.has(callback):
				_noise_connections.append(callback)
			bus.noise_emitted.disconnect(callback)

func _restore_surface() -> void:
	for entry in _surface_modes:
		if is_instance_valid(entry.node):
			entry.node.process_mode = entry.mode
	for entry in _surface_visibility:
		if is_instance_valid(entry.node):
			entry.node.visible = entry.visible
	for entry in _surface_audio:
		if is_instance_valid(entry.node):
			entry.node.stream_paused = entry.paused
	var bus := world.get_node("NoiseBus") as NoiseBus
	for callback in _noise_connections:
		if callback.is_valid() and not bus.noise_emitted.is_connected(callback):
			bus.noise_emitted.connect(callback)
	_surface_modes.clear()
	_surface_visibility.clear()
	_surface_audio.clear()
	_noise_connections.clear()

func resume() -> void:
	if not WorldActionContext.is_live(world):
		return
	if world.world_state.in_bunker:
		_disconnect_surface_noise()
		environment.resume()
		world.bind_player(world.player)

func _physics_process(_seconds: float) -> void:
	if _confirmation_tree != null and (not is_instance_valid(_pending_actor) or not WorldActionContext.is_live(_pending_actor) \
			or _pending_actor.status.health <= 0.0 or world.player != _pending_actor):
		_clear_pending()
	if world != null and world.world_state.in_bunker \
			and (not is_instance_valid(_resident) or not WorldActionContext.is_live(_resident) or _resident.status.health <= 0.0):
		_cancel_transition()
		_return_to_surface()

func _exit_tree() -> void:
	if dialog != null:
		_clear_pending()
	_cancel_transition()
	environment.suspend()
