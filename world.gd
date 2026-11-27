class_name GameWorld
extends Node2D

signal world_ready
signal creature_killed(creature: CreatureBody, killer: Node)
signal world_prepared
signal world_failed(message: String)
signal player_bound(player: Player)
signal arrival_started

const SPAWN_WEST_X := 600.0
const SPAWN_NORTH_MARGIN := 1500.0
const SPAWN_SOUTH_MARGIN := 3500.0
const SPAWN_CLEARANCE := 2.0
const CREATURE_REWARDS := preload("res://progression/creature_rewards.tres")
const HUNTER_DETECTION_RADIUS := 250.0
const NIGHTCRAWLER_STRENGTH := 0.9
const ARRIVAL_BOAT_OFFSET := Vector2(-145.0, 0.0)
const PREVIOUS_LEVEL_OFFSET := 1
const LAST_LEVEL := 3
const ARRIVAL_RESTORE_DELAY := 0.5
const BOUNDARY_RESOURCE_SEARCH_STEP := 4.0
const BOUNDARY_RESOURCE_SEARCH_STEPS := 255

@onready var ground: Ground = $Ground
@onready var entities: Node2D = $Entities
@onready var player: Player = $Entities/Player
@onready var status_ui: StatusUI = $UI/StatusUI
@onready var inventory_ui: InventoryUI = $UI/InventoryUI
var _inventory_lock_player: Player
@onready var perk_panel: PerkPanel = $UI/PerkPanel
@onready var experience_hud: ExperienceHUD = $UI/ExperienceHUD
var _perk_lock_player: Player
@onready var weapon_hud: WeaponHUD = $UI/WeaponHUD
@onready var loot_service: LootService = $LootSystem
@onready var atmosphere: WorldAtmosphere = $Atmosphere
@onready var time_ui: TimeUI = $UI/TimeUI
@onready var run_menu: RunMenu = $UI/RunMenu
@onready var hud_navigation: HUDNavigation = $UI/HUDNavigation
@onready var interaction_hint: InteractionHint = $UI/InteractionHint

var is_world_ready := false
var is_world_prepared := false
var deferred_start := false
var startup_ms := 0.0
var creature_spawner: CreatureSpawner
var spawn_mode_controller: SpawnModeController
var radiation_controller: RadiationController
var radiation_hud: RadiationHUD
var casual_respawn_controller: CasualRespawnController
var vehicle_spawner: VehicleSpawner
var vehicle_hud: VehicleHUD
var event_sites: Array[Node2D] = []
var world_state: WorldState
var bunker_host: BunkerHost
var airdrop_system: AirdropSystem
var breach_world: BreachWorld
var breach_controller: BreachWaveController
var breach_hud: BreachHUD
var minimap_state: MinimapState
var minimap: Minimap
var island_boat: IslandBoat
var island_travel_enabled := false
var level_change_controller: LevelChangeController
var _pending_player_record := {}
var arrival_boat: ArrivalBoat
var _map_lock_player: Player
var _radio_player: Player
var _progression_bindings := SignalBindings.new()
var _started_usec: int
var _buildings: Array[Building] = []
var _deployment_rng := RandomNumberGenerator.new()
var _deployment_rng_seeded := false
var persistent_nodes := WorldObjects.new()
var surface_services := WorldServices.new()
var runtime_objects := RuntimeObjects.new()
var dropped_items := DroppedItems.new()
var world_events := WorldEvents.new()
var world_actions := WorldActions.new()
var pending_nodes: Dictionary = {}
var _pending_record: Dictionary = {}
var _restoring_world := false
var _capturing_world := false
var _finishing_start := false
var _suspended_player_ticks: Array[WeakRef] = []
var save_error := ""
var restore_failed := false
var startup_error := ""
var _boundary_offsets: Dictionary = {}
var _moved_boundary_bodies: Array[Node] = []

func _enter_tree() -> void:
	add_to_group(&"game_world")
	$LootSystem.world_root = self
	$LootSystem.entities_root = $Entities
	$LootSystem.pending_restore = WorldObjects.loot_records(pending_nodes)
	if is_world_ready:
		call_deferred("_resume_world")
		return
	_started_usec = Time.get_ticks_usec()
	$Ground.map_seed = GameConfig.map_seed
	$Ground.level = GameConfig.level
	if GameConfig.mode_profile.breach_enabled:
		$Ground.fixed_layout_scene = preload("res://game/breach_world.tscn")
	$Entities/Player.set_input_enabled(false)

func _ready() -> void:
	GameConfig.map_seed = ground.world_seed
	if not inventory_ui.opened_changed.is_connected(_on_inventory_opened_changed):
		inventory_ui.opened_changed.connect(_on_inventory_opened_changed)
	perk_panel.opened_changed.connect(_on_perks_opened_changed)
	experience_hud.toggle_requested.connect(perk_panel.toggle)
	hud_navigation.inventory_requested.connect(inventory_ui.toggle_inventory)
	hud_navigation.pause_requested.connect(run_menu.open_pause)
	player.inventory.world_root = self
	_configure_deployment(player)
	loot_service.bind_world(self, entities, [player], ground.world_seed)
	airdrop_system = AirdropSystem.new()
	airdrop_system.name = &"AirdropSystem"
	add_child(airdrop_system)
	airdrop_system.setup(loot_service, ground.world_seed)
	if GameConfig.mode_profile.breach_enabled:
		BreachAirdropCatalog.register_all(airdrop_system)
	player.item_drop_target.container = entities
	player.item_drop_target.register_ground_item = loot_service.register_ground_item
	world_state = WorldState.new()
	world_state.name = &"WorldState"
	add_child(world_state)
	level_change_controller = LevelChangeController.new()
	level_change_controller.name = &"LevelChangeController"
	add_child(level_change_controller)
	level_change_controller.setup(self)
	island_travel_enabled = GameConfig.game_mode == GameConfig.GameMode.NORMAL and ground.level < LAST_LEVEL
	if island_travel_enabled:
		island_boat = preload("res://events/island_boat.tscn").instantiate() as IslandBoat
		island_boat.name = &"IslandBoat"
		entities.add_child(island_boat)
		island_boat.discovered_changed.connect(_on_boat_discovered)
		island_boat.tree_exiting.connect(_on_island_boat_exiting.bind(island_boat))
		island_boat.tree_entered.connect(_on_island_boat_entered.bind(island_boat))
	bunker_host = BunkerHost.new()
	bunker_host.name = &"BunkerHost"
	add_child(bunker_host)
	bunker_host.setup(self)
	refresh_event_sites()
	minimap_state = MinimapState.new()
	minimap_state.name = &"MinimapState"
	add_child(minimap_state)
	minimap_state.setup(self)
	minimap = preload("res://gui/minimap.tscn").instantiate()
	$UI.add_child(minimap)
	minimap.opened_changed.connect(_on_map_opened_changed)
	minimap.setup(minimap_state, player)
	hud_navigation.notebook_requested.connect(minimap.toggle)
	_bind_radio_provider()
	VehicleObstacle.install(ground.locations_root)
	if GameConfig.mode_profile.replaces_spawn_points() and not GameConfig.mode_profile.breach_enabled:
		spawn_mode_controller = SpawnModeController.new()
		spawn_mode_controller.name = &"SpawnModeController"
		add_child(spawn_mode_controller)
		spawn_mode_controller.setup(self)
	if GameConfig.mode_profile.casual_respawn:
		casual_respawn_controller = CasualRespawnController.new()
		casual_respawn_controller.name = &"CasualRespawnController"
		add_child(casual_respawn_controller)
		casual_respawn_controller.setup(self)
	if GameConfig.mode_profile.radiation_enabled:
		radiation_controller = RadiationController.new()
		radiation_controller.name = &"RadiationController"
		add_child(radiation_controller)
		radiation_controller.setup(self)
		radiation_hud = preload("res://gui/status/radiation_hud.tscn").instantiate()
		status_ui.add_radiation_panel(radiation_hud)
		radiation_hud.setup(player)
	_configure_tree_sorting(ground.locations_root)
	if not persistent_nodes.capture(self, ground.locations_root):
		_fail_start("A persistent world object has no stable path.")
		return
	if not pending_nodes.is_empty() and not persistent_nodes.from_dict(pending_nodes):
		_fail_start("The saved world state does not match the generated objects.")
		return
	if not pending_nodes.is_empty():
		persistent_nodes.suspend_ticks()
	if deferred_start:
		_suspend_player_ticks(player)
	for node in get_tree().get_nodes_in_group(&"world_building"):
		if ground.is_ancestor_of(node):
			_buildings.append(node)
	# Generated collision bodies become queryable after the physics server has synchronized them.
	for frame in range(2):
		await get_tree().physics_frame
		await get_tree().process_frame
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if not _prepare_boundary_resources():
		_fail_start("There is no safe position for a boundary resource.")
		return
	if is_instance_valid(island_boat):
		var boat_rng := RandomNumberGenerator.new()
		boat_rng.seed = hash([ground.world_seed, "island_boat"])
		if not island_boat.setup(self, ground.level, boat_rng):
			_fail_start("There is no accessible boat landing on this map.")
			return
	var spawn := _find_spawn_position()
	if not is_finite(spawn.x):
		_fail_start("There is no valid player spawn on this map.")
		return
	player.global_position = spawn
	player.progression.reset()
	_configure_player_camera()
	status_ui.setup(player.status)
	inventory_ui.setup(player)
	perk_panel.setup(player)
	experience_hud.setup(player)
	weapon_hud.setup(player)
	run_menu.setup(self, player)
	hud_navigation.setup(player)
	interaction_hint.setup(player)
	vehicle_hud = preload("res://gui/vehicle_hud.tscn").instantiate()
	$UI.add_child(vehicle_hud)
	vehicle_hud.setup(player)
	_start_vehicles(not deferred_start)
	if not deferred_start:
		_start_creatures()
		_setup_breach_mode()
		TimeSystem.initialize_level(ground.level)
		WeatherSystem.rng.seed = hash([ground.world_seed, "weather"])
	player.status.setup_environment(TimeSystem, WeatherSystem)
	atmosphere.setup(TimeSystem, WeatherSystem, player, ground.level)
	_bind_progression()
	time_ui.setup(TimeSystem)
	if deferred_start:
		is_world_prepared = true
		persistent_nodes.suspend_ticks()
		surface_services.suspend_ticks(self)
		if not _pending_record.is_empty() and not _restore_world_objects():
			_fail_start("The saved world state could not be restored.")
			return
		world_prepared.emit()
		return
	time_ui.schedule_entry_hint()
	_publish_ready()

func _publish_ready() -> void:
	TimeSystem.track_world(self, player)
	player.set_input_enabled(true)
	persistent_nodes.resume_ticks()
	is_world_ready = true
	if WorldActionContext.is_live(radiation_hud):
		radiation_hud.refresh()
	if WorldActionContext.is_live(spawn_mode_controller):
		spawn_mode_controller.tick(0.0)
	startup_ms = (Time.get_ticks_usec() - _started_usec) / 1000.0
	print("WORLD_READY seed=%d level=%d spawn=%s startup_ms=%.2f nodes=%d" % [
		ground.world_seed, ground.level, player.global_position, startup_ms, get_tree().get_node_count()])
	world_ready.emit()

func to_dict() -> Dictionary:
	save_error = ""
	if _capturing_world or _restoring_world or _finishing_start or not is_world_ready or restore_failed \
			or not WorldActionContext.is_live(player) or player.status.health <= 0.0 \
			or not player.status.can_restore() or not player.progression.can_restore():
		save_error = "The current world or player state cannot be saved."
		return {}
	_capturing_world = true
	var data := _capture_world()
	_capturing_world = false
	return data

func _capture_world() -> Dictionary:
	world_actions.error = ""
	# Environment snapshots synchronize completed refill cycles before object states are read.
	var services := surface_services.to_dict(self)
	if services.is_empty():
		save_error = "The surface services cannot be saved right now. Please try again."
		return {}
	if not runtime_objects.capture(entities, player):
		save_error = "Structures or crops are being updated. Please save again shortly."
		return {}
	if not dropped_items.capture(entities, loot_service, player.inventory.item_actions.pending_action_sources()):
		save_error = "The identity or ownership of dropped player items cannot be saved."
		return {}
	var runtime := runtime_objects.to_dict()
	var dropped := dropped_items.to_dict()
	var vehicles := vehicle_spawner.to_dict() if WorldActionContext.is_live(vehicle_spawner) else {}
	var saved_player := player.to_dict()
	var nodes := persistent_nodes.to_dict()
	var events := world_events.to_dict(self, saved_player, nodes)
	for section in [[runtime, "Structures or crops cannot be saved right now. Please try again."], [dropped, "Dropped player items cannot be saved right now. Please try again."],
			[vehicles, "Vehicles cannot be saved right now. Please try again."], [events, "Special locations or airdrops cannot be saved right now. Please try again."]]:
		if section[0].is_empty():
			save_error = section[1]
			return {}
	if not world_actions.capture(self, saved_player):
		save_error = world_actions.error if not world_actions.error.is_empty() else "The pending action cannot be saved."
		return {}
	var data := {"seed": str(ground.world_seed), "level": ground.level, "player": saved_player,
		"nodes": nodes, "services": services, "runtime": runtime, "dropped": dropped,
		"vehicles": vehicles, "events": events,
		"breach": breach_controller.to_dict() if WorldActionContext.is_live(breach_controller) else {},
		"spawn_mode": spawn_mode_controller.to_dict() if WorldActionContext.is_live(spawn_mode_controller) else {},
		"radiation": radiation_controller.to_dict() if WorldActionContext.is_live(radiation_controller) else {},
		"casual": casual_respawn_controller.to_dict() if WorldActionContext.is_live(casual_respawn_controller) else {}}
	if WorldActionContext.is_live(casual_respawn_controller) and data.casual.is_empty():
		save_error = "Please wait for respawn to finish before saving."
		return {}
	if not SaveRecord.json_value(data):
		save_error = "The world state contains data that cannot be saved."
		return {}
	var diagnostic := {}
	if PlayerRecord.prepare(saved_player, player.progression.catalog, diagnostic) == null:
		save_error = diagnostic.message
		return {}
	return data

func from_dict(data: Dictionary) -> bool:
	if is_inside_tree() or is_world_ready or is_world_prepared or _restoring_world or _capturing_world \
			or not _pending_record.is_empty() or not _pending_player_record.is_empty() \
			or not SaveRecord.json_value(data) or not SaveRecord.integer_text(data.get("seed")) \
			or data.seed.to_int() != GameConfig.map_seed or not SaveRecord.integer(data.get("level"), 0, LAST_LEVEL) \
			or int(data.level) != GameConfig.level:
		return false
	var normalized := data.duplicate(true)
	if not GameConfig.mode_profile.breach_enabled and not normalized.has("breach"):
		normalized["breach"] = {}
	for key in ["player", "nodes", "services", "runtime", "dropped", "vehicles", "events", "breach", "spawn_mode", "radiation", "casual"]:
		if not normalized.get(key) is Dictionary:
			return false
	if GameConfig.mode_profile.breach_enabled:
		if not BreachWaveController.valid_record(normalized.breach):
			return false
	elif not normalized.breach.is_empty():
		return false
	if GameConfig.mode_profile.replaces_spawn_points() and not GameConfig.mode_profile.breach_enabled:
		if not SpawnModeController.valid_record(data.spawn_mode, GameConfig.mode_profile):
			return false
	elif not data.spawn_mode.is_empty():
		return false
	if GameConfig.mode_profile.radiation_enabled:
		if not RadiationController.valid_record(data.radiation, int(data.level)):
			return false
	elif not data.radiation.is_empty():
		return false
	if GameConfig.mode_profile.casual_respawn:
		if not CasualRespawnController.valid_record(data.casual):
			return false
	elif not data.casual.is_empty():
		return false
	var catalog := ($Entities/Player/Progression as PlayerProgression).catalog
	if PlayerRecord.prepare(data.player, catalog) == null or not WorldServices.valid_record(data.services):
		return false
	if not data.player.status.action.get("sources", {}) is Dictionary:
		return false
	_pending_record = normalized
	pending_nodes = _pending_record.nodes.duplicate(true)
	deferred_start = true
	return true

func set_pending_player_record(record: Dictionary) -> bool:
	if not deferred_start or is_inside_tree() or is_world_ready or is_world_prepared or restore_failed \
			or not _pending_record.is_empty() or not _pending_player_record.is_empty() \
			or PlayerRecord.prepare(record, ($Entities/Player/Progression as PlayerProgression).catalog) == null:
		return false
	_pending_player_record = record.duplicate(true)
	return true

func _restore_world_objects() -> bool:
	_restoring_world = true
	var data := _pending_record
	var restored := surface_services.from_dict(self, data.services, true) \
		and runtime_objects.from_dict(data.runtime, entities, player) \
		and dropped_items.from_dict(data.dropped, entities, loot_service, data.player.status.action.get("sources", {})) \
		and vehicle_spawner.from_dict(data.vehicles) and world_events.from_dict(self, data.events)
	if restored and WorldActionContext.is_live(spawn_mode_controller):
		restored = spawn_mode_controller.from_dict(data.spawn_mode)
	if restored and WorldActionContext.is_live(radiation_controller):
		restored = radiation_controller.from_dict(data.radiation)
	if restored and WorldActionContext.is_live(casual_respawn_controller):
		restored = casual_respawn_controller.from_dict(data.casual)
	if restored:
		# Restore posture before overlap queries; inventory/status/progression are committed later.
		player.global_position = Vector2(data.player.position[0], data.player.position[1])
		restored = _move_restored_player_from_boundary()
	_restoring_world = false
	return restored

func finish_start() -> bool:
	if not deferred_start or not is_world_prepared or is_world_ready or restore_failed \
			or _restoring_world or _capturing_world or _finishing_start or not WorldActionContext.is_live(player):
		return false
	var actor := player
	_finishing_start = true
	# Physics contacts must reflect the restored position before preparing reserved world actions.
	for frame in range(2):
		await get_tree().physics_frame
		await get_tree().process_frame
		if not WorldActionContext.is_live(self) or restore_failed or player != actor or not WorldActionContext.is_live(actor):
			_finishing_start = false
			return false
	if not _pending_record.is_empty():
		if not player.from_dict(_pending_record.player, world_actions.resolve.bind(self, float(_pending_record.player.status.values.thirst))) \
				or not vehicle_spawner.restore_driver(player):
			_finishing_start = false
			_fail_start("The saved player or pending action could not be restored.")
			return false
		for frame in range(2):
			await get_tree().physics_frame
			await get_tree().process_frame
			if not WorldActionContext.is_live(self) or restore_failed or player != actor or not WorldActionContext.is_live(actor):
				_finishing_start = false
				return false
	elif not _pending_player_record.is_empty():
		var prepared_spawn := player.global_position
		_pending_player_record.position = [prepared_spawn.x, prepared_spawn.y]
		arrival_boat = preload("res://events/arrival_boat.tscn").instantiate() as ArrivalBoat
		arrival_boat.name = &"ArrivalBoat"
		entities.add_child(arrival_boat)
		arrival_boat.setup(ground.level - PREVIOUS_LEVEL_OFFSET, prepared_spawn + ARRIVAL_BOAT_OFFSET)
		arrival_started.emit()
		await get_tree().create_timer(ARRIVAL_RESTORE_DELAY).timeout
		if not WorldActionContext.is_live(self) or restore_failed or player != actor or not WorldActionContext.is_live(actor):
			_finishing_start = false
			return false
		if not player.from_dict(_pending_player_record):
			_finishing_start = false
			_fail_start("The player record could not be restored on the new island.")
			return false
		_pending_player_record.clear()
		if not vehicle_spawner.spawn_initial():
			_finishing_start = false
			_fail_start("There is no suitable road spawn for a vehicle on this map.")
			return false
	else:
		if not vehicle_spawner.spawn_initial():
			_finishing_start = false
			_fail_start("There is no suitable road spawn for a vehicle on this map.")
			return false
	_start_creatures()
	_setup_breach_mode()
	if not _pending_record.is_empty() and breach_controller != null and _pending_record.get("breach", {}).size() > 0:
		if not breach_controller.from_dict(_pending_record.breach):
			_finishing_start = false
			_fail_start("The saved wave creatures could not be restored.")
			return false
	_pending_record.clear()
	pending_nodes.clear()
	_resume_player_ticks()
	runtime_objects.resume_ticks()
	vehicle_spawner.resume_ticks()
	airdrop_system.resume_ticks()
	surface_services.resume_ticks()
	_finishing_start = false
	_publish_ready()
	return true

func _suspend_player_ticks(root: Node) -> void:
	if root.is_physics_processing():
		_suspended_player_ticks.append(weakref(root))
		root.set_physics_process(false)
	for child in root.get_children():
		_suspend_player_ticks(child)

func _resume_player_ticks() -> void:
	for reference in _suspended_player_ticks:
		var node := reference.get_ref() as Node
		if WorldActionContext.is_live(node) and (node == player or player.is_ancestor_of(node)):
			node.set_physics_process(true)
	_suspended_player_ticks.clear()

func _fail_start(message: String) -> void:
	restore_failed = true
	startup_error = message
	if is_instance_valid(loot_service):
		loot_service.restore_failed = true
	if is_instance_valid(player):
		player.set_input_enabled(false)
	world_failed.emit(message)

func refresh_event_sites() -> void:
	event_sites = EventSiteRenderer.install(ground.grid, ground.locations_root)
	if is_instance_valid(bunker_host):
		for site in event_sites:
			if site is BunkerEntrance:
				bunker_host.connect_entrance(site)
	if is_instance_valid(minimap):
		minimap.refresh_grid()
		minimap.refresh_markers()
	if is_instance_valid(breach_controller):
		_setup_breach_mode()

func can_offer_boat_coordinates() -> bool:
	return WorldActionContext.is_live(self) and island_travel_enabled and is_world_ready and not restore_failed \
		and WorldActionContext.is_live(island_boat) and island_boat.world == self and not island_boat.discovered

func _on_boat_discovered() -> void:
	if is_instance_valid(minimap_state) and minimap_state.is_inside_tree():
		minimap_state.markers_changed.emit()

func _on_island_boat_exiting(boat: IslandBoat) -> void:
	if island_boat == boat:
		island_boat = null
		_on_boat_discovered()

func _on_island_boat_entered(boat: IslandBoat) -> void:
	if island_boat == null and entities.is_ancestor_of(boat):
		island_boat = boat
		_on_boat_discovered()

func _configure_tree_sorting(root: Node) -> void:
	if root is ChoppableTree:
		# Template sorting otherwise uses the raised canopy sprite as the tree's anchor.
		root.y_sort_enabled = false
	for child in root.get_children():
		_configure_tree_sorting(child)

func bind_player(value: Player) -> void:
	if is_instance_valid(value) and (value.is_queued_for_deletion() or not is_ancestor_of(value)):
		push_warning("GameWorld.bind_player 拒绝绑定：玩家已排队删除或不是本 World 的后代。")
		return
	if is_instance_valid(bunker_host):
		bunker_host.prepare_binding(value)
	player = value if is_instance_valid(value) else null
	_configure_deployment(player)
	var loot_players: Array[Node2D] = []
	var surface_active := world_state == null or not world_state.in_bunker
	if player != null and surface_active:
		loot_players.append(player)
	loot_service.set_players(loot_players)
	if creature_spawner != null and surface_active:
		creature_spawner.set_player(player)
	if is_instance_valid(breach_controller):
		breach_controller.set_player(player)
	if vehicle_spawner != null:
		vehicle_spawner.set_player(player if surface_active else null)
	status_ui.setup(player.status if player != null else null)
	inventory_ui.setup(player)
	_on_inventory_opened_changed(inventory_ui.is_open)
	perk_panel.setup(player)
	_on_perks_opened_changed(perk_panel.is_open)
	experience_hud.setup(player)
	weapon_hud.setup(player)
	run_menu.setup(self, player)
	hud_navigation.setup(player)
	interaction_hint.setup(player)
	if is_instance_valid(vehicle_hud):
		vehicle_hud.setup(player)
	if is_instance_valid(minimap):
		minimap.setup(minimap_state, player)
	_bind_radio_provider()
	if surface_active:
		atmosphere.setup(TimeSystem, WeatherSystem, player, ground.level)
	_bind_progression()
	TimeSystem.track_world(self, player)
	_restore_time_ui()
	if player != null:
		player.status.setup_environment(TimeSystem, WeatherSystem)
		player.inventory.world_root = self
		player.item_drop_target.container = entities
		player.item_drop_target.register_ground_item = loot_service.register_ground_item
		_configure_player_camera()
		if is_instance_valid(breach_world):
			_configure_player_camera(Rect2(breach_world.global_position, breach_world.MAP_SIZE))
		if is_world_ready and player.status.health > 0.0:
			player.set_input_enabled(true)
	if not surface_active:
		bunker_host.configure_binding(player)
	player_bound.emit(player)
	if WorldActionContext.is_live(radiation_hud):
		radiation_hud.setup(player)

func _start_vehicles(spawn_initial := true) -> void:
	vehicle_spawner = VehicleSpawner.new()
	vehicle_spawner.name = "VehicleSpawner"
	add_child(vehicle_spawner)
	vehicle_spawner.bind(entities, ground.grid, ground.to_global(Vector2.ZERO), ground.world_seed)
	vehicle_spawner.set_player(player)
	if spawn_initial and not vehicle_spawner.spawn_initial():
		push_error("There is no suitable road spawn for a vehicle on this map.")

func _start_creatures() -> void:
	creature_spawner = CreatureSpawner.new()
	creature_spawner.name = "CreatureSpawner"
	creature_spawner.noise_bus = $NoiseBus
	creature_spawner.perception_radius_query = _perception_radius_for
	creature_spawner.creature_killed.connect(_on_creature_killed)
	creature_spawner.creature_damaged.connect(_on_creature_damaged)
	add_child(creature_spawner)
	var map_origin := ground.to_global(Vector2.ZERO)
	var map_pixels := float(ground.grid.size_in_blocks * WorldGrid.BLOCK_PX)
	creature_spawner.bind(entities, player, Rect2(map_origin, Vector2.ONE * map_pixels), hash([ground.world_seed, "creatures"]),
		ground.grid, ground.locations_root, map_origin)

func _setup_breach_mode() -> void:
	if not GameConfig.mode_profile.breach_enabled or not is_instance_valid(creature_spawner):
		return
	breach_world = ground.fixed_layout as BreachWorld
	if not is_instance_valid(breach_controller):
		breach_controller = BreachWaveController.new()
		breach_controller.name = &"BreachWaveController"
		add_child(breach_controller)
	breach_controller.setup(self, creature_spawner, player, breach_world.center_global())
	breach_controller.set_spawn_positions(breach_world.spawn_positions_global())
	breach_world.wave_button.setup(breach_controller)
	creature_spawner.set_physics_process(false)
	_configure_player_camera(Rect2(breach_world.global_position, breach_world.MAP_SIZE))
	if not is_instance_valid(breach_hud):
		breach_hud = preload("res://gui/breach_hud.tscn").instantiate()
		breach_hud.name = &"BreachHUD"
		$UI.add_child(breach_hud)
	breach_hud.setup(breach_controller)

func commit_breach_supplies(first_group: int, second_group: int) -> bool:
	if breach_controller == null or not is_instance_valid(airdrop_system) \
			or not is_instance_valid(breach_world):
		return false
	var position := breach_controller.center
	return airdrop_system.drop_batch(
		[position + BreachWorld.SUPPLY_DROP_OFFSET, position + BreachWorld.WEAPON_DROP_OFFSET],
		[first_group, second_group])

func _configure_player_camera(bounds := Rect2()) -> void:
	var camera := player.get_node("Camera2D") as Camera2D
	if not bounds.has_area():
		bounds = ground.boundary_bounds()
	camera.limit_left = floori(bounds.position.x)
	camera.limit_top = floori(bounds.position.y)
	camera.limit_right = ceili(bounds.end.x)
	camera.limit_bottom = ceili(bounds.end.y)
	camera.reset_smoothing()
	camera.force_update_scroll()


func _prepare_boundary_resources() -> bool:
	_boundary_offsets.clear()
	_moved_boundary_bodies.clear()
	for template in ground.locations_root.get_children():
		var slots := template.get_node_or_null("Slots")
		if slots == null:
			continue
		for slot in slots.get_children():
			if not slot is Node2D:
				continue
			var bodies := slot.find_children("*", "PhysicsBody2D", true, false)
			if slot is PhysicsBody2D:
				bodies.append(slot)
			if not _resource_touches_boundary(slot, bodies):
				continue
			var excluded: Array[RID] = []
			for body: PhysicsBody2D in bodies:
				excluded.append(body.get_rid())
			var local_position := ground.to_local(slot.global_position)
			var direction := 1.0 if local_position.y < CoastalFishing.MAP_PIXELS * 0.5 else -1.0
			var moved := false
			for step in range(1, BOUNDARY_RESOURCE_SEARCH_STEPS + 1):
				var offset := Vector2(0, direction * BOUNDARY_RESOURCE_SEARCH_STEP * step)
				if not _boundary_slot_clear(slot, bodies, excluded, offset):
					continue
				slot.global_position += offset
				_moved_boundary_bodies.append_array(bodies)
				for key in persistent_nodes.to_dict():
					var node := persistent_nodes.node_for(key)
					if node == slot or slot.is_ancestor_of(node):
						_boundary_offsets[key] = offset
				moved = true
				break
			if not moved:
				push_error("No safe boundary resource position " + str(slot.get_path()))
				return false
	return true


func _resource_touches_boundary(slot: Node2D, bodies: Array[Node]) -> bool:
	if slot is BerryBush:
		var point := ground.to_local(slot.global_position)
		if ground.north_forest.contains_ground_point(point) or ground.south_forest.contains_ground_point(point):
			return true
	for body: PhysicsBody2D in bodies:
		for owner_id in body.get_shape_owners():
			var transform := ground.global_transform.affine_inverse() * body.global_transform * body.shape_owner_get_transform(owner_id)
			for index in range(body.shape_owner_get_shape_count(owner_id)):
				var bounds := transform * body.shape_owner_get_shape(owner_id, index).get_rect()
				if ground.north_forest.intersects_ground_rect(bounds) or ground.south_forest.intersects_ground_rect(bounds):
					return true
	return false


func _boundary_slot_clear(slot: Node2D, bodies: Array[Node], excluded: Array[RID], offset: Vector2) -> bool:
	var query := PhysicsShapeQueryParameters2D.new()
	query.collision_mask = PhysicsLayers.WORLD
	query.exclude = excluded
	for body: PhysicsBody2D in bodies:
		for owner_id in body.get_shape_owners():
			for index in range(body.shape_owner_get_shape_count(owner_id)):
				query.shape = body.shape_owner_get_shape(owner_id, index)
				query.transform = (body.global_transform * body.shape_owner_get_transform(owner_id)).translated(offset)
				if not ground.placement_surface_reason(query.shape, query.transform).is_empty() \
						or not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty() \
						or _boundary_hits_moved_shape(query):
					return false
	if slot is BerryBush:
		var position: Vector2 = slot.global_position + offset
		if not ground.planting_surface_reason(position).is_empty():
			return false
		var player_body := player.get_node("CollisionShape2D") as CollisionShape2D
		query.shape = player_body.shape
		query.transform = player_body.global_transform.translated(position + Vector2(0, 20) - player.global_position)
		query.margin = SPAWN_CLEARANCE
		if not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty() or _boundary_hits_moved_shape(query):
			return false
	return true


func _boundary_hits_moved_shape(query: PhysicsShapeQueryParameters2D) -> bool:
	for body: PhysicsBody2D in _moved_boundary_bodies:
		for owner_id in body.get_shape_owners():
			if body.is_shape_owner_disabled(owner_id):
				continue
			var transform := body.global_transform * body.shape_owner_get_transform(owner_id)
			for index in range(body.shape_owner_get_shape_count(owner_id)):
				if query.shape.collide(query.transform, body.shape_owner_get_shape(owner_id, index), transform):
					return true
	return false


func _move_restored_player_from_boundary() -> bool:
	var body := player.get_node("CollisionShape2D") as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = body.shape
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	query.margin = SPAWN_CLEARANCE
	query.transform = body.global_transform
	var local_bounds: Rect2 = ground.global_transform.affine_inverse() * query.transform * query.shape.get_rect()
	if not ground.north_forest.intersects_ground_rect(local_bounds) \
			and not ground.south_forest.intersects_ground_rect(local_bounds):
		return true
	if get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
		return true
	var saved_position := player.global_position
	var target: String = _pending_record.player.status.action.get("target", "")
	if target.begins_with("template/"):
		saved_position += _boundary_offsets.get(target.trim_prefix("template/"), Vector2.ZERO)
	else:
		var nearest_key := ""
		var nearest_distance := INF
		for key in _boundary_offsets:
			var node := persistent_nodes.node_for(key)
			if node == null:
				continue
			var distance: float = node.global_position.distance_squared_to(saved_position)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest_key = key
		if nearest_key != "":
			saved_position += _boundary_offsets[nearest_key]
	var direction := 1.0 if ground.to_local(saved_position).y < CoastalFishing.MAP_PIXELS * 0.5 else -1.0
	for step in range(BOUNDARY_RESOURCE_SEARCH_STEPS + 1):
		var position := saved_position + Vector2(0, direction * BOUNDARY_RESOURCE_SEARCH_STEP * step)
		query.transform = body.global_transform
		query.transform.origin += position - player.global_position
		if get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
			player.global_position = position
			_pending_record.player.position = [position.x, position.y]
			return true
	return false

func _resume_world() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	TimeSystem.track_world(self, player)
	_restore_time_ui()
	time_ui.schedule_entry_hint()
	if is_instance_valid(player):
		player.set_input_enabled(player.input_enabled)
	_bind_progression()
	_bind_radio_provider()
	if is_instance_valid(bunker_host):
		bunker_host.resume()
	if is_instance_valid(breach_controller):
		breach_controller.refresh_tracked_members()

func _restore_time_ui() -> void:
	if is_inside_tree() and time_ui.clock != TimeSystem:
		time_ui.setup(TimeSystem)

func _exit_tree() -> void:
	TimeSystem.untrack_world(self)
	_progression_bindings.clear()
	if is_instance_valid(_radio_player):
		_radio_player.inventory.item_actions.unregister_provider(&"radio_scan")
	_radio_player = null

func _unhandled_key_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_F6:
		debug_advance(90.0)
	elif event.physical_keycode == KEY_F7:
		var level := WeatherSystem.rains_level
		if not WeatherSystem.is_raining:
			WeatherSystem.set_weather(true, GameWeather.Precipitation.RAIN)
		elif level == GameWeather.Precipitation.RAIN:
			WeatherSystem.set_weather(true, GameWeather.Precipitation.BLIZZARD)
		else:
			WeatherSystem.set_weather(false, level)

func debug_advance(seconds: float) -> void:
	if not OS.is_debug_build() or not is_instance_valid(player) or not can_process() \
			or seconds <= 0.0 or not is_finite(seconds):
		return
	var remaining := seconds
	while remaining > 0.0 and player.status.health > 0.0:
		var step := minf(remaining, TimeSystem.minute_remaining)
		player.status.tick(step)
		TimeSystem.advance(step)
		remaining -= step

func _find_spawn_position(rng: RandomNumberGenerator = null) -> Vector2:
	if GameConfig.mode_profile.breach_enabled:
		return ground.fixed_layout.player_spawn_global()
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.seed = ground.world_seed
	var map_pixels := float(WorldGrid.SIZE_IN_BLOCKS * WorldGrid.BLOCK_PX)
	var spawn_y := rng.randf_range(SPAWN_NORTH_MARGIN, map_pixels - SPAWN_SOUTH_MARGIN)
	var preferred := ground.to_global(Vector2(SPAWN_WEST_X, spawn_y))
	if is_spawn_position_valid(preferred):
		return preferred
	var blocks := ground.grid.blocks_of([WorldGrid.BlockType.EMPTY])
	blocks.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var a_distance := _block_center(a).distance_squared_to(preferred)
		var b_distance := _block_center(b).distance_squared_to(preferred)
		return a_distance < b_distance if not is_equal_approx(a_distance, b_distance) else (a.y < b.y or (a.y == b.y and a.x < b.x))
	)
	for block in blocks:
		var candidates: Array[Vector2] = [_block_center(block)]
		for y in range(WorldGrid.BLOCK_SIZE_IN_TILE):
			for x in range(WorldGrid.BLOCK_SIZE_IN_TILE):
				candidates.append(ground.to_global(WorldGrid.block_origin_px(block) + (Vector2(x, y) + Vector2.ONE * 0.5) * WorldGrid.TILE_PX))
		candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(preferred) < b.distance_squared_to(preferred))
		for candidate in candidates:
			if is_spawn_position_valid(candidate):
				return candidate
	return Vector2(INF, INF)

func _block_center(block: Vector2i) -> Vector2:
	return ground.to_global(WorldGrid.block_origin_px(block) + Vector2.ONE * WorldGrid.BLOCK_PX * 0.5)

func is_spawn_position_valid(candidate: Vector2) -> bool:
	if not candidate.is_finite() or not is_instance_valid(player) or ground.grid == null:
		return false
	var local := ground.to_local(candidate)
	var map_pixels := float(ground.grid.size_in_blocks * WorldGrid.BLOCK_PX)
	if not Rect2(Vector2.ZERO, Vector2.ONE * map_pixels).grow(-WorldGrid.TILE_PX).has_point(local):
		return false
	if not GameConfig.mode_profile.breach_enabled:
		var block := Vector2i(floori(local.x / WorldGrid.BLOCK_PX), floori(local.y / WorldGrid.BLOCK_PX))
		if ground.grid.get_block(block) != WorldGrid.BlockType.EMPTY:
			return false
	for building in _buildings:
		if building.footprint_contains(candidate, SPAWN_CLEARANCE):
			return false
	var collision := player.get_node("CollisionShape2D") as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = collision.shape
	query.transform = collision.global_transform
	query.transform.origin += candidate - player.global_position
	query.margin = SPAWN_CLEARANCE
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

# The open inventory blocks combat on the player it shows; the lock follows player rebinding.
func _on_inventory_opened_changed(is_open: bool) -> void:
	if is_instance_valid(_inventory_lock_player):
		_inventory_lock_player.locks.remove_lock(inventory_ui)
	_inventory_lock_player = inventory_ui.player if is_open and is_instance_valid(inventory_ui.player) else null
	if _inventory_lock_player != null:
		_inventory_lock_player.locks.set_locked(inventory_ui, ControlLocks.COMBAT, true, &"vehicle_braking")

func _configure_deployment(actor: Player) -> void:
	if is_instance_valid(actor):
		if not _deployment_rng_seeded:
			_deployment_rng.seed = hash([ground.world_seed, "deployment"])
			_deployment_rng_seeded = true
		actor.deploy_controller.entities_root = entities
		if is_instance_valid(bunker_host):
			actor.deploy_controller.restricted_query = bunker_host.restrict_deployment
		actor.deploy_controller.surface_query = bunker_host.placement_reason if world_state != null and world_state.in_bunker else ground.placement_surface_reason
		actor.deploy_controller.effect_rng = _deployment_rng
		actor.plant_controller.entities_root = entities
		actor.plant_controller.soil_query = bunker_host.planting_reason if world_state != null and world_state.in_bunker else ground.planting_surface_reason
		actor.plant_controller.effect_rng = _deployment_rng

func _bind_progression() -> void:
	_progression_bindings.clear()
	if is_instance_valid(player):
		_progression_bindings.bind(player.progression.perk_learned, _on_world_perk_learned)
		_progression_bindings.bind(player.progression.perks_reset, _sync_world_perks)
	_sync_world_perks()

func _on_perks_opened_changed(is_open: bool) -> void:
	if is_instance_valid(_perk_lock_player):
		_perk_lock_player.locks.remove_lock(perk_panel)
	_perk_lock_player = perk_panel.player if is_open and is_instance_valid(perk_panel.player) else null
	if _perk_lock_player != null:
		_perk_lock_player.locks.set_locked(perk_panel, ControlLocks.MOVE | ControlLocks.COMBAT, true, &"vehicle_braking")

func _on_map_opened_changed(is_open: bool) -> void:
	if is_instance_valid(_map_lock_player):
		_map_lock_player.locks.remove_lock(minimap)
	_map_lock_player = minimap.player if is_open and is_instance_valid(minimap.player) else null
	if _map_lock_player != null:
		_map_lock_player.locks.set_locked(minimap, ControlLocks.MOVE | ControlLocks.COMBAT, true, &"vehicle_braking")

func _bind_radio_provider() -> void:
	if is_instance_valid(_radio_player):
		_radio_player.inventory.item_actions.unregister_provider(&"radio_scan")
	_radio_player = null
	if WorldActionContext.is_live(player) and WorldActionContext.is_live(minimap_state):
		player.inventory.item_actions.register_provider(RadioScanProvider.new(minimap_state))
		_radio_player = player

func _on_world_perk_learned(_id: StringName) -> void:
	_sync_world_perks()

func _sync_world_perks() -> void:
	var bound := is_instance_valid(player)
	loot_service.farmer_perk_active = bound and player.progression.has_perk(&"farmer")
	atmosphere.set_night_strength(NIGHTCRAWLER_STRENGTH if bound and player.progression.has_perk(&"eye") else 1.0)

func _perception_radius_for(creature: CreatureBody, target: Node2D) -> float:
	if target == player and is_instance_valid(player) and player.progression.has_perk(&"hunter") \
			and creature.resource.id in [&"wolf", &"deer", &"rabbit"]:
		return HUNTER_DETECTION_RADIUS
	return creature.resource.detection_radius

func _on_creature_killed(creature: CreatureBody, killer: Node) -> void:
	if is_instance_valid(player) and killer == player:
		player.progression.add_xp(CREATURE_REWARDS.experience_for(creature.resource))
	creature_killed.emit(creature, killer)

func _on_creature_damaged(creature: CreatureBody, info: DamageInfo, health_lost: float) -> void:
	if is_instance_valid(player) and info.attacker == player and health_lost > 0.0 \
			and info.source in [DamageInfo.Source.BULLET, DamageInfo.Source.MELEE]:
		player.progression.add_xp(CREATURE_REWARDS.hit_experience_for(creature.resource))
