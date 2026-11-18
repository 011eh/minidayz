extends Node

const Support := preload("res://dev_res/verify/verify_support.gd")
const BunkerReference := preload("res://dev_res/verify/bunker_reference.gd")
const SURFACE_PASSIVE_EXPERIENCE := [1, 2, 3, 3]
const EXPECTED_COUNTS := [[0, 1, 0], [2, 3, 1], [3, 5, 1], [4, 6, 1]]
const BUNKER_SCENES := ["res://bunker/bunker_world.tscn", "res://bunker/bunker_depth_2.tscn", "res://bunker/bunker_depth_3.tscn"]
const BUNKER_POOL_COUNTS := [[4, 2, 0], [8, 4, 2], [10, 10, 4]]
const BUNKER_LAYOUT_COUNTS := [[16, 6, 6, 5, 2], [16, 18, 14, 12, 3], [16, 31, 24, 21, 0]]
const SPECIAL_BUNDLE_OFFSETS := [
	[Vector2(0, 5), Vector2(10, 5)], [Vector2(0, 5), Vector2(10, 5)],
	[Vector2(0, 5)], [Vector2(0, 5)], [Vector2(0, 5)], [Vector2(0, 5)],
	[Vector2(10, 5), Vector2(-10, 5)],
	[Vector2(10, 5), Vector2(-10, 5), Vector2(-10, 5)],
	[Vector2(10, 5), Vector2(-10, 5), Vector2(-10, 5)],
	[Vector2(0, 5)], [Vector2(0, 5)], [Vector2(0, 5), Vector2(0, -5), Vector2(0, -5)],
]
const BUNKER_MEMBER_GROUPS := [
	[&"zed_fast", &"zed_fast", &"zed_fast", &"zed_fast", &"zed_fast"],
	[&"zed_army", &"zed_army", &"zed_army", &"zed_army", &"zed_army", &"zed_army", &"zed_army"],
	[&"zed_shooter", &"zed_shooter", &"zed_shooter"],
	[&"zed_shooter", &"zed_army", &"zed_army", &"zed_army", &"zed_army"],
	[&"zed_tank"],
]
const BUNKER_WEIGHTED_GROUPS := [0, 1, 2, 3, 0, 1, 2, 3, 4]
const ARMORED_TYPES: Array[WorldGrid.BlockType] = [
	WorldGrid.BlockType.MILITARY_UPGRADED, WorldGrid.BlockType.FIRESTATION,
	WorldGrid.BlockType.ROAD_V, WorldGrid.BlockType.ROAD_V_LEFT, WorldGrid.BlockType.ROAD_V_RIGHT,
]
const AIRDROP_SAMPLES := 100000
const AIRDROP_TIER_COUNTS := [9, 20, 22, 29]
const EXPECTED_DROP_GROUPS := {"NORMAL": 0, "UNKNOWN_DIRECTED": 5, "DEFENSE_SUPPLIES": 10, "MEDICAL": 11,
	"MAINTENANCE": 12, "WEAPONS_AMMO": 20, "ADVANCED_WEAPONS": 21, "ELITE_WEAPONS": 22}
const MAP_MARKER_ART := {
	&"BUNKER": ["minimap_hint-sheet0.png", Rect2(1, 1, 13, 16), Vector2(6, 8)],
	&"HIDDEN_STORAGE": ["minimap_hint-sheet0.png", Rect2(1, 19, 10, 11), Vector2(5, 5)],
	&"TENT": ["minimap_hint-sheet1.png", Rect2(1, 1, 11, 16), Vector2(6, 8)],
	&"AIRDROP": ["minimap_hint-sheet1.png", Rect2(14, 1, 10, 11), Vector2(5, 5)],
	&"HELI_WRECK": ["minimap_mark-sheet0.png", Rect2(28, 28, 20, 20), Vector2(10, 10)],
	&"HAMMER_WRECK": ["minimap_mark-sheet0.png", Rect2(55, 21, 7, 7), Vector2(3, 3)],
}
const DEFENSE_PROJECT_ITEMS := [43, 43, 45, 45, 46, 46] # Project ids: Barbed Wire, Landmine, Claymore, two of each.
const AIRDROP_CRATE_FRAMES := {
	AirdropTable.DropGroup.NORMAL: 0,
	AirdropTable.DropGroup.UNKNOWN_DIRECTED: 1,
	AirdropTable.DropGroup.DEFENSE_SUPPLIES: 2,
	AirdropTable.DropGroup.MEDICAL: 2,
	AirdropTable.DropGroup.MAINTENANCE: 2,
	AirdropTable.DropGroup.WEAPONS_AMMO: 2,
	AirdropTable.DropGroup.ADVANCED_WEAPONS: 2,
	AirdropTable.DropGroup.ELITE_WEAPONS: 2,
}
const ORIGINAL_ITEM_DROP_FUNCTION := "Spawn_drop"
const MAP_EXPECTED_FRAMES := [0, 4, 6, 27, 8, 9, 2, 1, 3, 11, 10, 12, 13, 0, 7, 5, 26, 17, 16]
var _drop_service: LootService
var _drop_system: AirdropSystem
var _drop_actor: Player
var _drop_entities: Node2D

class InterruptedDropService extends LootService:
	var attempts := 0
	var fail_at := 2
	func spawn_item_at(pos: Vector2, project_item_id: int, context: Node = null, random: RandomNumberGenerator = null, apply_loot_values := true) -> WorldItem:
		attempts += 1
		if attempts == fail_at:
			return null
		return super.spawn_item_at(pos, project_item_id, context, random, apply_loot_values)

var _host: Node2D
var _name: String
var _failed: bool

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	var cases: Array[Dictionary] = []
	for level in 4:
		for map_seed in [1, 2, 3, 42, 12345]:
			cases.append({"name": "event_sites_counts_%d_%d" % [level, map_seed], "callback": _counts.bind(level, map_seed)})
	cases.append({"name": "event_sites_exhausted_candidates", "callback": _scarcity})
	cases.append({"name": "event_sites_invalid_profile_is_atomic", "callback": _invalid_profile})
	cases.append({"name": "event_sites_random_stream_and_snapshots", "callback": _streams})
	for feature in [WorldGrid.Feature.HELI_WRECK, WorldGrid.Feature.HAMMER_WRECK, WorldGrid.Feature.BUNKER_ENTRANCE]:
		cases.append({"name": "event_sites_render_and_prune_%s" % WorldGrid.Feature.keys()[feature], "callback": _render.bind(feature)})
	for type in ARMORED_TYPES:
		cases.append({"name": "event_sites_armored_orientation_%s" % WorldGrid.BlockType.keys()[type], "callback": _orientation.bind(type)})
	for scene in [EventSiteRenderer.HELICOPTER, EventSiteRenderer.ARMORED_HORIZONTAL, EventSiteRenderer.ARMORED_VERTICAL]:
		cases.append({"name": "wreck_sensors_%s" % scene.resource_path.get_file(), "callback": _fader.bind(scene)})
	cases.append({"name": "bunker_entrance_cooldown_boundary", "callback": _entrance_clock})
	cases.append({"name": "event_sites_world_rebind_and_reentry", "callback": _world_rebind})
	for depth in [1, 2, 3]:
		cases.append({"name": "bunker_visit_%d" % depth, "callback": _bunker_visit.bind(depth)})
		cases.append({"name": "bunker_layout_%d" % depth, "callback": _bunker_layout.bind(depth)})
		cases.append({"name": "bunker_contact_boxes_%d" % depth, "callback": _bunker_boxes.bind(depth)})
		cases.append({"name": "bunker_contact_doors_%d" % depth, "callback": _bunker_doors.bind(depth)})
		cases.append({"name": "bunker_spawn_window_%d" % depth, "callback": _bunker_zeds.bind(depth)})
		cases.append({"name": "bunker_spawn_complete_depth_%d" % depth, "callback": _bunker_complete_groups.bind(depth)})
		cases.append({"name": "bunker_door_visual_restore_%d" % depth, "callback": _bunker_door_restore.bind(depth)})
		cases.append({"name": "bunker_box_pre_tree_restore_%d" % depth, "callback": _bunker_box_pre_tree_restore.bind(depth)})
		cases.append({"name": "bunker_confirmation_contact_%d" % depth, "callback": _bunker_confirmation_contact.bind(depth)})
		cases.append({"name": "bunker_confirmation_modal_%d" % depth, "callback": _bunker_confirmation_modal.bind(depth)})
	for depth in [2, 3]:
		cases.append({"name": "bunker_special_bundle_positions_%d" % depth, "callback": _bunker_special_positions.bind(depth)})
	cases.append({"name": "bunker_spawn_complete_normal_entry", "callback": _bunker_complete_entry})
	cases.append({"name": "bunker_spawn_blocked_then_retry", "callback": _bunker_blocked_retry})
	cases.append({"name": "bunker_visit_rebinding_and_reentry", "callback": _bunker_visit_lifecycle})
	cases.append({"name": "bunker_surface_service_clocks", "callback": _bunker_surface_service_clocks})
	cases.append({"name": "bunker_visit_cancellation_and_released_actor", "callback": _bunker_visit_cancellation})
	for leaving in [false, true]:
		cases.append({"name": "bunker_confirmation_cleanup_%s" % ("exit" if leaving else "entry"), "callback": _bunker_confirmation_cleanup.bind(leaving)})
	cases.append({"name": "bunker_confirmation_two_worlds", "callback": _bunker_confirmation_two_worlds})
	cases.append({"name": "airdrop_source_and_thresholds", "callback": _airdrop_source})
	for difficulty in 3:
		cases.append({"name": "airdrop_distribution_%d" % difficulty, "callback": _airdrop_distribution.bind(difficulty)})
	for group in AirdropTable.DropGroup.values():
		cases.append({"name": "airdrop_contact_group_%d" % group, "callback": _airdrop_contact.bind(group)})
	cases.append({"name": "airdrop_lifetime_all_players", "callback": _airdrop_lifetime})
	cases.append({"name": "airdrop_first_eligible_reclaim", "callback": _airdrop_first_reclaim})
	cases.append({"name": "airdrop_shared_reclaim_and_saved_remainder", "callback": _airdrop_shared_reclaim})
	cases.append({"name": "airdrop_complete_json_state", "callback": _airdrop_complete_state})
	cases.append({"name": "airdrop_bundle_complete_delivery", "callback": _airdrop_bundle})
	cases.append({"name": "airdrop_bundle_atomic_retry", "callback": _airdrop_bundle_retry})
	cases.append({"name": "airdrop_delivery_value_overrides", "callback": _airdrop_overrides})
	cases.append({"name": "airdrop_contact_guards", "callback": _airdrop_guards})
	cases.append({"name": "airdrop_state_reentry_and_atomic_restore", "callback": _airdrop_state})
	cases.append({"name": "airdrop_full_condition_keeps_ammo_sampling", "callback": _airdrop_condition})
	cases.append({"name": "airdrop_rebinding_opened_restore_and_released_contact", "callback": _airdrop_rebinding})
	for map_seed in [1, 2, 3]:
		cases.append({"name": "minimap_grid_%d" % map_seed, "callback": _minimap_grid.bind(map_seed)})
	cases.append({"name": "minimap_markers_all_kinds_and_crate_groups", "callback": _minimap_markers})
	cases.append({"name": "minimap_radio_cost_range_and_state", "callback": _minimap_radio})
	cases.append({"name": "minimap_binding_input_and_reentry", "callback": _minimap_lifecycle})
	cases.append({"name": "shooting_range_template_and_local_switch", "callback": _shooting_template})
	cases.append({"name": "shooting_range_clock_state_and_contact_guards", "callback": _shooting_state})
	for mask in [PhysicsLayers.ENEMY, PhysicsLayers.PLAYER]:
		cases.append({"name": "shooting_range_projectiles_%d" % mask, "callback": _shooting_projectiles.bind(mask)})
	cases.append({"name": "shooting_range_shrapnel", "callback": _shooting_shrapnel})
	for material in [[154, "Fire axe", 0.2], [157, "Pipe Wrench", 0.2], [153, "Crowbar", 0.2],
			[152, "Baseball bat", 1.0], [151, "Hatchet", 1.0], [159, "Shovel", 1.0]]:
		cases.append({"name": "shooting_range_melee_%s" % material[1], "callback": _shooting_melee.bind(material)})
	cases.append({"name": "shooting_range_melee_priority_and_lifetime", "callback": _shooting_melee_guards})
	for key in [LootTable.BUNKER_SUPPLIES, LootTable.BUNKER_EQUIPMENT, LootTable.BUNKER_SPECIAL]:
		cases.append({"name": "bunker_bundle_distribution_%s" % key, "callback": _bunker_pool_distribution.bind(key)})
	var count := 0
	var failed := 0
	for entry in cases:
		if args.has("--case") and not args["--case"] in entry.name:
			continue
		_name = "events/" + entry.name
		_failed = false
		_host = Node2D.new()
		_host.name = &"EventFixture"
		_host.add_to_group(&"game_world")
		add_child(_host)
		await entry.callback.call()
		_host.queue_free()
		await _frames(3)
		for event in engine_log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "ENGINE " + event.message)
		count += 1
		failed += int(_failed)
		print("CASE=%s RESULT=%s" % [_name, "FAIL" if _failed else "PASS"])
	return {"cases": count, "failed": failed + int(count == 0)}

func _check(value: bool, message: String) -> void:
	if not value:
		_failed = true
		print("FAIL %s %s" % [_name, message])

func _frames(count: int = 3) -> void:
	for index in count:
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _shooting_fixture() -> ShootingRangePanel:
	var location := Node2D.new()
	_host.add_child(location)
	for at in [Vector2(100, 15), Vector2(200, 15)]:
		var target := load("res://environment/objects/shooting_target_base.tscn").instantiate() as ShootingTarget
		target.position = at
		location.add_child(target)
	var panel := load("res://environment/objects/shooting_range_panel.tscn").instantiate() as ShootingRangePanel
	panel.position = Vector2(0, 100)
	location.add_child(panel)
	panel.set_physics_process(false)
	return panel

func _shooting_template() -> void:
	var location := load("res://environment/location_template/wild/shooting_range_32.tscn").instantiate() as LocationTemplate
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	location.build(rng)
	_host.add_child(location)
	var panel := location.get_node("Slots/ControlPanel") as ShootingRangePanel
	panel.set_physics_process(false)
	_check(panel.targets().size() == 2, "Built template has exactly two local targets")
	var other := _shooting_fixture()
	var actor := _new_player(_host, panel.global_position)
	await _frames()
	actor.detection_area.request_interaction()
	_check(panel.raised and panel.cooldown_remaining == 1.0, "Real player interaction raises targets and locks the panel for one second")
	_check(not other.raised and other.targets().all(func(t): return not t.raised), "A panel only affects its own location")
	for target in panel.targets():
		_check(target.raised and not target.get_node("Sprite").visible and target.get_node("TargetBody/Sprite").visible,
			"Both targets show raised bodies and hide bases")
		_check(not (target.get_node("Sound").stream as AudioStreamOggVorbis).loop, "Target switch audio plays once")
	panel.advance(0.999999)
	_check(not panel.press(actor), "Panel rejects presses immediately before the one-second boundary")
	panel.advance(0.000001)
	_check(panel.press(actor) and not panel.raised, "Press at the exact one-second boundary retracts targets")
	await _frames()
	for target in panel.targets():
		_check(target.get_node("TargetBody/Shape").disabled and target.get_node("Sprite").visible,
			"Retracted targets have no projectile collision and show their bases")

func _shooting_state() -> void:
	var panel := _shooting_fixture()
	var actor := _new_player(_host, panel.global_position)
	await _frames()
	_check(panel.press(actor), "Contact press succeeds")
	panel.advance(0.4)
	var snapshot := panel.to_dict()
	var parent := panel.get_parent()
	parent.remove_child(panel)
	panel.advance(2.0)
	parent.add_child(panel)
	_check(panel.to_dict() == snapshot and panel.targets().all(func(t): return t.raised), "Tree reentry preserves targets and pending cooldown")
	panel.process_mode = Node.PROCESS_MODE_DISABLED
	panel.advance(2.0)
	_check(panel.to_dict() == snapshot and not panel.press(actor), "Paused surface panel preserves cooldown and rejects interaction")
	panel.process_mode = Node.PROCESS_MODE_INHERIT
	_check(panel.from_dict(JSON.parse_string(JSON.stringify(snapshot))), "Panel state accepts JSON numeric values")
	for bad in [{"raised": 1, "cooldown_remaining": 0.0}, {"raised": true, "cooldown_remaining": -1.0},
		{"raised": false, "cooldown_remaining": INF}, {"raised": true, "cooldown_remaining": true}]:
		_check(not panel.from_dict(bad) and panel.to_dict() == snapshot, "Invalid panel state is rejected atomically")
	panel.advance(0.6)
	actor.global_position += Vector2(100, 0)
	await _frames()
	_check(not panel.press(actor), "Direct call rechecks actual player reach")
	actor.global_position = panel.global_position
	await _frames()
	actor.locks.set_locked(panel, ControlLocks.INTERACT, true)
	_check(not panel.press(actor), "Interaction lock rejects press")
	actor.locks.set_locked(panel, ControlLocks.INTERACT, false)
	actor.status.health = 0.0
	_check(not panel.press(actor), "Dead player cannot switch targets")
	var foreign := Node2D.new()
	add_child(foreign)
	var outsider := _new_player(foreign, panel.global_position)
	await _frames()
	_check(not panel.press(outsider), "Coincident player from another world cannot switch targets")
	foreign.queue_free()
	actor = _new_player(_host, panel.global_position)
	await _frames()
	_check(panel.press(actor) and not panel.raised, "Replacement player uses existing panel and target state")
	panel.advance(1.0)
	_check(panel.press(actor), "Start a second exact clock interval")
	for frame in 60:
		panel.advance(1.0 / 60.0)
	_check(panel.cooldown_remaining == 0.0, "Sixty physics steps complete the one-second gate")
	parent.queue_free()
	_check(not panel.press(actor), "Queued ancestor rejects a stale panel call")

func _shooting_firer(mask: int) -> RangedFirer:
	var shooter := Node2D.new()
	_host.add_child(shooter)
	var firer := load("res://combat/ranged_firer.tscn").instantiate() as RangedFirer
	firer.target_layers = mask
	shooter.add_child(firer)
	firer.set_physics_process(false)
	firer.muzzle.position = Vector2.ZERO
	return firer

func _shooting_projectiles(mask: int) -> void:
	var panel := _shooting_fixture()
	var actor := _new_player(_host, panel.global_position)
	await _frames()
	_check(panel.press(actor), "Raise both targets through contact")
	actor.global_position = Vector2(-100, 100)
	await _frames()
	var target := panel.targets()[0]
	var body := target.get_node("TargetBody") as StaticBody2D
	_check(ProjectileHit.resolve(body, mask) == null and not body.has_method("take_damage"), "Target blocks projectiles without being a damage receiver")
	var firer := _shooting_firer(mask)
	var blocked: Array[Vector2] = []
	firer.shot_blocked.connect(func(at): blocked.append(at))
	_check(firer.fire_fixed(Vector2.RIGHT, 20.0, 0.0, 4) == 0 and blocked.size() == 4,
		"All pellets stop at the target and emit impact events without damage hits")
	_check(blocked.all(func(at): return at.x > 90.0 and at.x < 100.0), "Pellets hit the nearer of two targets")
	_check(body.collision_layer & actor.collision_mask == 0, "Target does not block player movement")
	var arrow := load("res://combat/arrow.tscn").instantiate() as ArrowProjectile
	_host.add_child(arrow)
	arrow.set_physics_process(false)
	var finished: Array[Vector2] = []
	arrow.finished.connect(func(at, _item): finished.append(at))
	var arrow_type := load("res://item/res/number_item/composite_arrow.tres") as NumberItemResource
	arrow.launch(firer, Vector2.ZERO, 0.0, arrow_type, 20.0, 1000.0, 0.0, false)
	arrow.step(0.3)
	_check(finished.size() == 1 and finished[0].x > 90.0 and finished[0].x < 100.0, "Arrow stops at the target through the shared collision path")
	panel.advance(1.0)
	actor.global_position = panel.global_position
	await _frames()
	_check(panel.press(actor), "Retract targets")
	await _frames()
	blocked.clear()
	firer.fire_fixed(Vector2.RIGHT, 20.0, 0.0)
	_check(blocked.is_empty() and firer.tracer.points[-1].x == CombatRules.PROJECTILE_RANGE, "Retracted targets do not stop shots")

func _shooting_shrapnel() -> void:
	var panel := _shooting_fixture()
	panel.targets()[0].position.x = 50.0
	var actor := _new_player(_host, panel.global_position)
	var service := LootService.new()
	_host.add_child(service)
	service.bind_world(_host, _host, [actor], 13)
	await _frames()
	_check(panel.press(actor), "Raise target for shrapnel collision")
	actor.global_position = Vector2(-100, 100)
	await _frames()
	var burst := ShrapnelBurst.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	_check(burst.configure(rng, PackedInt32Array([8]), 0.0, 0.0), "Configure deterministic forward shrapnel")
	var traces: Array[Dictionary] = []
	burst.batch_fired.connect(func(batch): traces.append_array(batch))
	_host.add_child(burst)
	burst.set_physics_process(false)
	_check(traces.size() == 8 and traces.all(func(trace): return not trace.hit and trace.end.x > 40.0 and trace.end.x < 50.0),
		"Every shrapnel trace stops at target geometry without delivering damage")

func _shooting_melee(material: Array) -> void:
	var saved_seed := GameConfig.map_seed
	var saved_level := GameConfig.level
	GameConfig.map_seed = 1
	GameConfig.level = 1
	var world: GameWorld = load("res://world.tscn").instantiate()
	_host.add_child(world)
	for frame in 90:
		if world.is_world_ready:
			break
		await _frames(1)
	_check(world.is_world_ready, "Real world finishes startup for material collision")
	if not world.is_world_ready:
		GameConfig.map_seed = saved_seed
		GameConfig.level = saved_level
		return
	world.creature_spawner.process_mode = Node.PROCESS_MODE_DISABLED
	world.vehicle_spawner.process_mode = Node.PROCESS_MODE_DISABLED
	var actor := world.player
	actor.set_physics_process(false)
	actor.status.process_mode = Node.PROCESS_MODE_DISABLED
	var panel := world.get_node("Ground/Locations/Block_3_12/Slots/ControlPanel") as ShootingRangePanel
	actor.global_position = panel.global_position
	await _frames()
	actor.detection_area.request_interaction()
	_check(panel.raised, "Real player interaction raises the unmodified world targets")
	var target := panel.targets()[0]
	var body := target.get_node("TargetBody") as StaticBody2D
	var weapon := ItemCreator.create_item_from_id(material[0]) as DurabilityItem
	_check(weapon.resource.item_name == material[1], "Named project item id agrees with its independent material case")
	_check(actor.inventory.put_to_inventory(weapon), "Normal inventory acquisition equips the named melee weapon")
	_check(actor.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON), "Hold the acquired melee weapon")
	weapon.durability = 100.0
	actor.global_position = body.global_position + Vector2(0, -12)
	await _frames()
	var impacts: Array[Vector2] = []
	var damage_hits: Array[Node] = []
	actor.melee_attacker.obstacle_hit.connect(func(at): impacts.append(at))
	actor.melee_attacker.target_hit.connect(func(hit, _info): damage_hits.append(hit))
	var experience := actor.progression.experience
	_check(actor.melee_attacker.swing(Vector2.RIGHT), "Start a real swing beside the raised target")
	actor.melee_attacker.hit_cast.force_shapecast_update()
	var detected := false
	for index in actor.melee_attacker.hit_cast.get_collision_count():
		detected = detected or actor.melee_attacker.hit_cast.get_collider(index) == body
	_check(detected, "Actual swing geometry intersects the existing target body")
	await _frames(18)
	_check(is_equal_approx(weapon.durability, 100.0 - material[2]), "Material wear is applied once to the named project weapon")
	_check(impacts.size() == 1 and not actor.melee_attacker.is_swinging(), "Material contact emits one obstacle impact and ends the swing")
	_check(damage_hits.is_empty() and actor.progression.experience == experience, "Target material contact awards no damage hit or experience")
	_check(body.collision_layer == 12 and body.collision_mask == 0 and not body.has_method("take_damage"), "Target retains projectile-only layers and no life receiver")
	print("SHOOTING_MATERIAL project_item_id=%d name=%s expected=%s actual=%s impacts=%d" % [material[0], material[1], 100.0 - material[2], weapon.durability, impacts.size()])
	GameConfig.map_seed = saved_seed
	GameConfig.level = saved_level

func _shooting_melee_guards() -> void:
	var panel := _shooting_fixture()
	var target := panel.targets()[0]
	target.set_raised(true)
	var actor := _new_player(_host, target.global_position + Vector2(0, -12))
	var weapon := ItemCreator.create_item_from_id(153) as DurabilityItem # Project item id: Crowbar.
	_check(actor.inventory.put_to_inventory(weapon), "Acquire the material weapon through inventory")
	var impacts: Array[Vector2] = []
	actor.melee_attacker.obstacle_hit.connect(func(at): impacts.append(at))
	var dummy := load("res://combat/dummy.tscn").instantiate() as CombatDummy
	_host.add_child(dummy)
	dummy.global_position = target.global_position
	await _frames()
	_check(actor.melee_attacker.swing(Vector2.RIGHT), "Begin a swing with an enemy overlapping the target")
	_check(not target.resolve_melee(actor.melee_attacker), "Material bridge leaves all live enemy candidates to shared enemy selection")
	await _frames(18)
	_check(dummy.received.size() == 1 and impacts.is_empty(), "Enemy priority delivers one real damage hit instead of target feedback")
	dummy.queue_free()
	await _frames()
	var vehicle := load("res://vehicle/drivable_vehicle.tscn").instantiate() as DrivableVehicle
	_host.add_child(vehicle)
	vehicle.set_physics_process(false)
	vehicle.global_position = actor.global_position
	var vehicle_hits: Array[Node] = []
	actor.melee_attacker.target_hit.connect(func(hit, _info): vehicle_hits.append(hit))
	actor.melee_attacker.cooldown_remaining = 0.0
	weapon.durability = 100.0
	await _frames()
	_check(actor.melee_attacker.swing(Vector2.RIGHT), "Begin a swing with a drivable vehicle overlapping the target")
	_check(not target.resolve_melee(actor.melee_attacker), "Material bridge leaves vehicle damage to shared selection")
	await _frames(18)
	_check(vehicle.health < 800.0 and vehicle_hits == [vehicle] and impacts.is_empty(), "Vehicle receives one actual melee hit instead of target feedback")
	vehicle.queue_free()
	await _frames()
	var wall := StaticBody2D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	wall.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(12, 20)
	shape.shape = rectangle
	wall.add_child(shape)
	_host.add_child(wall)
	wall.global_position = actor.global_position
	actor.melee_attacker.cooldown_remaining = 0.0
	weapon.durability = 100.0
	await _frames()
	_check(actor.melee_attacker.swing(Vector2.RIGHT), "Begin a swing with a world obstacle beside the target")
	_check(not target.resolve_melee(actor.melee_attacker), "Material bridge preserves the existing world-obstacle path")
	await _frames(18)
	_check(weapon.durability == 99.0 and impacts.size() == 1, "Ordinary world obstacles still apply their own single wear and impact")
	wall.queue_free()
	target.set_raised(false)
	await _frames()
	actor.melee_attacker.cooldown_remaining = 0.0
	weapon.durability = 100.0
	_check(actor.melee_attacker.swing(Vector2.RIGHT), "Swing through a retracted target")
	await _frames(18)
	_check(weapon.durability == 100.0 and impacts.size() == 1, "Retracted target neither wears the weapon nor emits an impact")
	target.set_raised(true)
	var foreign := Node2D.new()
	foreign.add_to_group(&"game_world")
	_host.add_child(foreign)
	var outsider := _new_player(foreign, actor.global_position)
	var outsider_weapon := ItemCreator.create_item_from_id(153) as DurabilityItem # Project item id: Crowbar.
	_check(outsider.inventory.put_to_inventory(outsider_weapon), "Acquire an independent weapon in the other world")
	await _frames()
	_check(outsider.melee_attacker.swing(Vector2.RIGHT), "Foreign player starts a coincident swing")
	_check(not target.resolve_melee(outsider.melee_attacker), "Coincident foreign-world swing cannot use the material bridge")
	await _frames(18)
	_check(outsider_weapon.durability == 100.0, "Foreign-world contact causes no target wear")
	foreign.queue_free()
	var second := _new_player(_host, actor.global_position)
	var second_weapon := ItemCreator.create_item_from_id(151) as DurabilityItem # Project item id: Hatchet.
	_check(second.inventory.put_to_inventory(second_weapon), "Acquire the second same-world material weapon")
	var second_impacts: Array[Vector2] = []
	second.melee_attacker.obstacle_hit.connect(func(at): second_impacts.append(at))
	weapon.durability = 0.1
	actor.melee_attacker.cooldown_remaining = 0.0
	await _frames()
	_check(actor.melee_attacker.swing(Vector2.RIGHT) and second.melee_attacker.swing(Vector2.RIGHT), "Both same-world players start their own swings")
	await _frames(18)
	_check(weapon.durability == 0.0 and second_weapon.durability == 99.0 and impacts.size() == 2 and second_impacts.size() == 1,
		"Each actor settles its captured weapon once, including material wear at the zero boundary")
	actor.melee_attacker.cooldown_remaining = 0.0
	_check(actor.melee_attacker.swing(Vector2.RIGHT), "Broken weapon still starts a swing")
	await _frames(18)
	_check(weapon.durability == 0.0 and impacts.size() == 3, "Broken weapon emits one impact without negative durability")
	target.get_parent().process_mode = Node.PROCESS_MODE_DISABLED
	actor.melee_attacker.cooldown_remaining = 0.0
	_check(actor.melee_attacker.swing(Vector2.RIGHT), "Start a swing before the target branch is resumed")
	_check(not target.resolve_melee(actor.melee_attacker), "Paused target branch cannot consume an active swing")
	target.get_parent().process_mode = Node.PROCESS_MODE_INHERIT
	_check(target.resolve_melee(actor.melee_attacker), "Resumed target resolves the still-live swing once")
	_check(not target.resolve_melee(actor.melee_attacker), "Repeated resolver call cannot repeat an ended impact")

func _bunker_pool_distribution(key: StringName) -> void:
	var table := load("res://loot/loot_tables.tres") as LootTable
	var pool := table.pools[key] as LootPool
	var expected := {}
	var actual := {}
	var choices := BunkerReference.pool_choices(key)
	_check(pool.bundle_choices.size() == choices.size(), "Bunker choice count agrees with independent named bundles")
	for index in choices.size():
		_check(not choices[index].has(-1), "Every independent bundle item name maps to a project item")
		_check(index < pool.bundle_choices.size() and pool.bundle_choices[index].project_item_ids == choices[index], "Every ordered bunker choice agrees with its independent named pool fixture")
		var signature := str(choices[index])
		expected[signature] = expected.get(signature, 0) + 1
		actual[signature] = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 13603
	var reference := RandomNumberGenerator.new()
	reference.seed = rng.seed
	for sample in AIRDROP_SAMPLES:
		var signature := str(pool.roll_bundle(rng))
		_check(signature == str(choices[reference.randi_range(0, choices.size() - 1)]) and rng.state == reference.state, "Every complete bundle and draw agrees with independent uniform choices")
		if not actual.has(signature):
			_check(false, "Bunker pool produced an unregistered bundle")
			return
		actual[signature] += 1
	for signature in expected:
		var probability := float(expected[signature]) / choices.size()
		var mean := AIRDROP_SAMPLES * probability
		var sigma := sqrt(AIRDROP_SAMPLES * probability * (1.0 - probability))
		_check(absf(actual[signature] - mean) <= 4.0 * sigma, "Every configured bunker bundle is within four standard deviations")
	print("BUNKER_BUNDLE_DISTRIBUTION pool=%s samples=%d choices=%d counts=%s" % [key, AIRDROP_SAMPLES, pool.bundle_choices.size(), actual.values()])

func _counts(level: int, map_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed
	var grid := WorldGenerator.generate(level, rng)
	var counts: Array[int] = []
	for feature in [WorldGrid.Feature.HELI_WRECK, WorldGrid.Feature.HAMMER_WRECK, WorldGrid.Feature.BUNKER_ENTRANCE]:
		var blocks := grid.blocks_with_feature(feature)
		counts.append(blocks.size())
		for block in blocks:
			_check(grid.get_block(block) in ARMORED_TYPES if feature == WorldGrid.Feature.HAMMER_WRECK \
				else grid.get_block(block) == WorldGrid.BlockType.EMPTY, "Each special location has an allowed block type")
	_check(counts == EXPECTED_COUNTS[level], "Exact per-level location counts: " + str(counts))
	_check(grid.feature_snapshot().size() == counts[0] + counts[1] + counts[2], "Locations never share a block")
	var repeated := RandomNumberGenerator.new()
	repeated.seed = map_seed
	_check(grid.feature_snapshot() == WorldGenerator.generate(level, repeated).feature_snapshot(), "Same seed recreates every location identity")
	print("EVENT_SITE_COUNTS seed=%d level=%d counts=%s" % [map_seed, level, counts])

func _scarcity() -> void:
	var grid := WorldGrid.new()
	for y in WorldGrid.SIZE_IN_BLOCKS:
		for x in WorldGrid.SIZE_IN_BLOCKS:
			grid.set_block(Vector2i(x, y), WorldGrid.BlockType.CITY)
	grid.set_block(Vector2i(0, 0), WorldGrid.BlockType.EMPTY)
	grid.set_block(Vector2i(1, 0), WorldGrid.BlockType.FIRESTATION)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	_check(EventSitePlacer.place(grid, 1, rng), "Exhausted candidates terminate successfully")
	_check(grid.blocks_with_feature(WorldGrid.Feature.HELI_WRECK) == [Vector2i(0, 0)], "Only available forest gets a wreck")
	_check(grid.blocks_with_feature(WorldGrid.Feature.HAMMER_WRECK) == [Vector2i(1, 0)], "Only available armored location gets a wreck")
	_check(grid.blocks_with_feature(WorldGrid.Feature.BUNKER_ENTRANCE).is_empty(), "Entrance cannot reuse occupied forest")

func _invalid_profile() -> void:
	var grid := WorldGrid.new()
	grid.set_feature(Vector2i.ONE, WorldGrid.Feature.HELI_WRECK)
	var snapshot := grid.feature_snapshot()
	var profile := EventSiteProfile.new()
	profile.rules.append(EventSitePlacer.DEFAULT_PROFILE.rules[0])
	profile.rules.append(EventSitePlacer.DEFAULT_PROFILE.rules[0])
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var state := rng.state
	_check(not EventSitePlacer.place(grid, 1, rng, profile), "Duplicate feature rules are rejected")
	_check(grid.feature_snapshot() == snapshot and rng.state == state, "Rejected profile preserves features and random state")
	_check(not EventSitePlacer.place(grid, 1, null), "Missing random source is rejected")

func _streams() -> void:
	var grid := WorldGrid.new()
	var type_rng := RandomNumberGenerator.new()
	type_rng.seed = 42
	grid = WorldGenerator.generate(2, type_rng)
	var previous := type_rng.state
	var blocks: Array[int] = []
	for y in WorldGrid.SIZE_IN_BLOCKS:
		for x in WorldGrid.SIZE_IN_BLOCKS:
			blocks.append(grid.get_block(Vector2i(x, y)))
	EventSitePlacer.place(grid, 2, WorldGrid.rng_for(8, WorldGrid.RandomStream.EVENT_SITES))
	_check(type_rng.state == previous, "Special locations do not advance the grid random stream")
	var index := 0
	for y in WorldGrid.SIZE_IN_BLOCKS:
		for x in WorldGrid.SIZE_IN_BLOCKS:
			_check(grid.get_block(Vector2i(x, y)) == blocks[index], "Special locations do not overwrite block types")
			index += 1
	var snapshot := grid.feature_snapshot()
	snapshot.clear()
	_check(not grid.feature_snapshot().is_empty(), "Feature snapshot is independent")
	grid.set_feature(Vector2i(-1, 0), WorldGrid.Feature.HAMMER_WRECK)
	_check(grid.get_feature(Vector2i(-1, 0)) == WorldGrid.Feature.NONE, "Outside-grid feature queries are empty")

func _render(feature: WorldGrid.Feature) -> void:
	var locations := Node2D.new()
	locations.name = &"Locations"
	locations.position = Vector2(1000, 300)
	locations.rotation = PI / 6.0
	_host.add_child(locations)
	var template := LocationTemplate.new()
	template.name = &"Block_0_0"
	template.requires_footprint = false
	var slots := Node2D.new()
	slots.name = &"Slots"
	template.add_child(slots)
	var markers := Node2D.new()
	markers.name = &"Markers"
	template.add_child(markers)
	locations.add_child(template)
	var offset := Vector2(500, 600) if feature == WorldGrid.Feature.HAMMER_WRECK else Vector2(500, 500)
	var overlapping := StaticBody2D.new()
	overlapping.position = offset
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(40, 40)
	collision.shape = shape
	overlapping.add_child(collision)
	slots.add_child(overlapping)
	var distant := Node2D.new()
	distant.position = Vector2.ZERO
	slots.add_child(distant)
	var marker := Marker2D.new()
	marker.position = offset
	markers.add_child(marker)
	var grid := WorldGrid.new()
	grid.set_block(Vector2i.ZERO, WorldGrid.BlockType.ROAD_V if feature == WorldGrid.Feature.HAMMER_WRECK else WorldGrid.BlockType.EMPTY)
	grid.set_feature(Vector2i.ZERO, feature)
	var sites := EventSiteRenderer.install(grid, locations)
	_check(sites.size() == 1 and sites[0].name == &"EventSite", "One stable named special location is rendered")
	_check(sites[0].position == offset and sites[0].global_position.is_equal_approx(template.to_global(offset)), "Location offset follows transformed template")
	_check(overlapping.get_parent() == null and overlapping.is_queued_for_deletion(), "Overlapping object leaves the tree immediately")
	_check(distant.get_parent() == slots and marker.get_parent() == markers, "Distant objects and all markers survive")
	_check(EventSiteRenderer.install(grid, locations) == sites, "Repeated installation returns existing nodes")
	await _frames()
	_check(not is_instance_valid(overlapping), "Pruned object is actually freed")
	if feature != WorldGrid.Feature.BUNKER_ENTRANCE:
		var anchors := sites[0].get_node("LootAnchors")
		_check(anchors.get_child_count() == 3, "Wreck retains three loot anchors")
		for point: LootPoint in anchors.get_children():
			_check(point.pool.key == (LootTable.RARE_MILITARY if feature == WorldGrid.Feature.HELI_WRECK else LootTable.ARMORY), "Each wreck anchor uses its named pool")
		_check(sites[0].get_node("BehindFader") is BehindFader, "Each wreck kind has automatic sensor shading")

func _orientation(type: WorldGrid.BlockType) -> void:
	var expected := "hammer_crash_v.tscn" if type in [WorldGrid.BlockType.ROAD_V, WorldGrid.BlockType.ROAD_V_LEFT, WorldGrid.BlockType.ROAD_V_RIGHT] else "hammer_crash_h.tscn"
	_check(EventSiteRenderer.scene_for(WorldGrid.Feature.HAMMER_WRECK, type).resource_path.get_file() == expected, "Armored wreck orientation matches every allowed block kind")

func _new_player(host: Node2D, at: Vector2) -> Player:
	var actor: Player = load("res://character/player/player.tscn").instantiate()
	actor.position = at
	host.add_child(actor)
	actor.set_physics_process(false)
	actor.status.process_mode = Node.PROCESS_MODE_DISABLED
	return actor

func _fader(scene: PackedScene) -> void:
	var wreck := scene.instantiate() as Node2D
	wreck.position = Vector2(500, 500)
	_host.add_child(wreck)
	var sprite := wreck.get_node("Sprite") as Sprite2D
	var bounds := sprite.global_transform * sprite.get_rect()
	var behind := Vector2(bounds.get_center().x, 450)
	var foreign := Node2D.new()
	foreign.add_to_group(&"game_world")
	_host.add_child(foreign)
	var outside := _new_player(foreign, behind)
	await _frames(4)
	_check(sprite.self_modulate.a == 1.0, "Coincident foreign world sensor does not fade wreck")
	var first := _new_player(_host, behind)
	await _frames(4)
	_check(is_equal_approx(sprite.self_modulate.a, 0.4), "Same-world player fades every wreck kind")
	var second := _new_player(_host, behind)
	first.queue_free()
	await _frames(4)
	_check(is_equal_approx(sprite.self_modulate.a, 0.4), "Replacement player preserves shading after first is freed")
	second.position = Vector2(2000, 2000)
	await _frames(4)
	_check(sprite.self_modulate.a == 1.0, "Last same-world sensor leaving restores shading")
	_host.remove_child(wreck)
	_host.add_child(wreck)
	second.position = behind
	await _frames(4)
	_check(is_equal_approx(sprite.self_modulate.a, 0.4), "Wreck reentry resumes automatic shading")
	outside.queue_free()

func _entrance_clock() -> void:
	var entrance: BunkerEntrance = EventSiteRenderer.ENTRANCE.instantiate()
	_host.add_child(entrance)
	entrance.set_physics_process(false)
	entrance.close_after_exit()
	entrance.tick(1799.0)
	_check(entrance.reopen_remaining == 1.0, "Entrance remains closed until the full cooldown ends")
	entrance.tick(1.0)
	_check(entrance.reopen_remaining == 0.0, "Entrance opens at exactly 1800 seconds")
	entrance.close_after_exit()
	for index in 108000:
		entrance.tick(1.0 / 60.0)
	_check(entrance.reopen_remaining == 0.0, "Fractional physics steps reach the same cooldown boundary")
	entrance.close_after_exit()
	entrance.tick(123.5)
	var record := entrance.to_dict()
	_check(not entrance.from_dict({"discovered": true, "reopen_remaining": NAN}), "Non-finite cooldown record is rejected")
	_check(entrance.to_dict() == record, "Rejected restore does not change entrance state")
	_check(entrance.from_dict({"discovered": true, "reopen_remaining": 4.5}), "Valid entrance state restores")
	_check(entrance.discovered and entrance.reopen_remaining == 4.5, "Restore keeps discovery and exact remaining time")
	entrance.tick(4.5)
	_check(entrance.reopen_remaining == 0.0, "Restored cooldown completes at its own remaining boundary")

func _world_rebind() -> void:
	var saved_seed := GameConfig.map_seed
	var saved_level := GameConfig.level
	GameConfig.map_seed = 1
	GameConfig.level = 1
	var world: GameWorld = load("res://world.tscn").instantiate()
	_host.add_child(world)
	for frame in 90:
		if world.is_world_ready:
			break
		await _frames(1)
	_check(world.is_world_ready, "Real world reaches startup completion")
	if not world.is_world_ready:
		GameConfig.map_seed = saved_seed
		GameConfig.level = saved_level
		return
	world.creature_spawner.process_mode = Node.PROCESS_MODE_DISABLED
	world.vehicle_spawner.process_mode = Node.PROCESS_MODE_DISABLED
	world.player.set_physics_process(false)
	world.player.status.process_mode = Node.PROCESS_MODE_DISABLED
	_check(world.event_sites.size() == 6, "Real second-island world includes all six special locations")
	var actor := world.player
	var entrance: BunkerEntrance
	for site in world.event_sites:
		if site is BunkerEntrance:
			entrance = site
	_check(entrance != null, "Real world publishes its bunker entrance")
	if entrance == null:
		GameConfig.map_seed = saved_seed
		GameConfig.level = saved_level
		return
	actor.global_position = entrance.global_position
	await _frames(4)
	_check(entrance.discovered, "Touching real entrance discovers it")
	world.bunker_host.dialog.cancel()
	var requested := {"count": 0}
	entrance.entry_requested.connect(func(_actor: Player, _entrance: BunkerEntrance) -> void: requested.count += 1)
	entrance.request_entry(actor)
	_check(requested.count == 1, "Reachable player can request entrance confirmation")
	world.bunker_host.dialog.cancel()
	actor.global_position += Vector2(0, 150)
	await _frames(4)
	entrance.request_entry(actor)
	_check(requested.count == 1, "Direct entrance API rejects players outside its own reach area")
	var wreck: Node2D
	for site in world.event_sites:
		if site.scene_file_path == EventSiteRenderer.HELICOPTER.resource_path:
			wreck = site
			break
	_check(wreck != null, "Real world has a generated helicopter wreck for shading checks")
	if wreck == null:
		GameConfig.map_seed = saved_seed
		GameConfig.level = saved_level
		return
	var sprite := wreck.get_node("Sprite") as Sprite2D
	var bounds := sprite.global_transform * sprite.get_rect()
	actor.global_position = Vector2(bounds.get_center().x, wreck.global_position.y - 50.0)
	await _frames(4)
	_check(is_equal_approx(sprite.self_modulate.a, 0.4), "Real-world generated wreck responds to bound player's sensor")
	world.bind_player(null)
	await _frames(4)
	_check(is_equal_approx(sprite.self_modulate.a, 0.4), "Null binding leaves actual area occupancy authoritative")
	world.bind_player(actor)
	var retained_sites := world.event_sites.duplicate()
	world.refresh_event_sites()
	_check(world.event_sites == retained_sites, "Explicit refresh reuses stable location nodes")
	_host.remove_child(world)
	_host.add_child(world)
	await _frames(4)
	_check(world.event_sites == retained_sites and world.player == actor, "World reentry preserves locations and the same player")
	_check(is_equal_approx(sprite.self_modulate.a, 0.4), "World reentry resumes wreck sensors")
	GameConfig.map_seed = saved_seed
	GameConfig.level = saved_level

func _bunker_fixture(depth: int) -> BunkerWorld:
	var bunker := load(BUNKER_SCENES[depth - 1]).instantiate() as BunkerWorld
	bunker.position = Vector2(0, 18000)
	_host.add_child(bunker)
	bunker.set_physics_process(false)
	bunker.initialize(417)
	return bunker

func _bunker_layout(depth: int) -> void:
	var bunker := _bunker_fixture(depth)
	await _frames(3)
	var actual: Array[int] = []
	for branch in ["Doors", "Crates", "Boxes", "ZedPoints"]:
		actual.append(bunker.get_node(branch).get_child_count())
	var locked := 0
	for door: BunkerDoor in bunker.get_node("Doors").get_children():
		locked += int(door.locked)
	actual.append(locked)
	_check(actual == BUNKER_LAYOUT_COUNTS[depth - 1], "Every depth has the independently counted doors, crates, boxes and spawn points")
	var counts: Array[int] = [0, 0, 0]
	for box: BunkerLootbox in bunker.get_node("Boxes").get_children():
		counts[[LootTable.BUNKER_SUPPLIES, LootTable.BUNKER_EQUIPMENT, LootTable.BUNKER_SPECIAL].find(box.pool_key)] += 1
	_check(counts == BUNKER_POOL_COUNTS[depth - 1], "Every depth keeps the correct count for each named bunker pool")
	var layout := BunkerReference.layout(depth)
	for branch in layout:
		var children := bunker.get_node(branch).get_children()
		_check(children.size() == layout[branch].size(), "Generation covers every authored object on this depth")
		for index in mini(children.size(), layout[branch].size()):
			var expected: Dictionary = layout[branch][index]
			_check(children[index].position == expected.position, "Every door, decoration, box and spawn point has its configured coordinate")
			if children[index] is BunkerDoor:
				_check(children[index].locked == expected.locked, "Every door has its configured per-depth lock")
				var texture := children[index].get_node("Sprite").texture as AtlasTexture
				_check(texture.region == BunkerReference.door_region(expected.frame), "Every door has its configured horizontal or vertical frame")
			elif children[index] is BunkerLootbox:
				_check(children[index].pool_key == expected.pool_key, "Every box has its configured per-depth named pool")
	var source := BunkerReference.tilemaps()
	for branch in ["Floor", "Walls"]:
		var layer := bunker.get_node("Shell/" + branch) as TileMapLayer
		var expected: Dictionary = source[branch]
		_check(layer.tile_set.tile_size == Vector2i(30, 30), "Bunker tiles have their authored pixel size")
		_check(expected.width == 413 and expected.height == 75 and expected.tiles.size() == expected.stride * expected.rows, "Tile buffers cover the full authored width and trailing empty row")
		var atlas := layer.tile_set.get_source(0) as TileSetAtlasSource
		var columns := int(atlas.texture.get_width()) / 30
		for y in expected.height:
			for x in expected.width:
				var tile: int = expected.tiles[y * expected.stride + x]
				var coord := Vector2i(x, y)
				_check(layer.get_cell_source_id(coord) == (0 if tile >= 0 else -1), "Every occupied and empty cell has the right tile source")
				_check(layer.get_cell_atlas_coords(coord) == (Vector2i(tile % columns, tile / columns) if tile >= 0 else Vector2i(-1, -1)), "Every bunker cell matches independently decoded tile runs")
		_check(layer.get_used_rect() == Rect2i(0, 0, 413, 74), "No tile lies outside the configured nonempty bounds")
		if branch == "Walls":
			_check(layer.tile_set.get_physics_layer_collision_layer(0) == PhysicsLayers.WORLD and layer.tile_set.get_physics_layer_collision_mask(0) == 0, "Tile collision retains the authored world layer")
			for index in source.wall_polygons.size():
				var raw: Variant = source.wall_polygons[index]
				var points := PackedVector2Array()
				if raw == null:
					points = PackedVector2Array([Vector2(-15, -15), Vector2(15, -15), Vector2(15, 15), Vector2(-15, 15)])
				else:
					for point in range(0, raw.size(), 2):
						points.append(Vector2(raw[point] * 30 - 15, raw[point + 1] * 30 - 15))
				var tile_data := atlas.get_tile_data(Vector2i(index % columns, index / columns), 0)
				_check(tile_data.get_collision_polygons_count(0) == 1 and tile_data.get_collision_polygon_points(0, 0) == points, "Every wall collision polygon matches its independent object fixture")
	_check(bunker.pixel_bounds() == Rect2(0, 18000, 12390, 2220), "Bunker bounds cover all nonempty tiles outside the surface map")
	_check(bunker.spawn_position() == bunker.to_global(Vector2(6119, 986)), "Player spawn is relative to the bunker origin")
	_check(bunker.get_node("Exit").position == Vector2(6135, 897), "Exit has the independently recorded local position")
	_check(bunker.loot_service.get_child_count() == 1, "Loot service has one internal Timer after scene instantiation")
	var shape := CircleShape2D.new()
	shape.radius = 4.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.collision_mask = PhysicsLayers.WORLD
	query.transform.origin = bunker.spawn_position()
	_check(bunker.get_world_2d().direct_space_state.intersect_shape(query).is_empty(), "Player spawn has no wall collision")
	query.transform.origin = bunker.to_global(Vector2(15, 15))
	_check(not bunker.get_world_2d().direct_space_state.intersect_shape(query).is_empty(), "Unwalkable background tiles remain solid")
	var first_textures: Array[Texture2D] = []
	for crate in bunker.get_node("Crates").get_children():
		first_textures.append(crate.get_node("Sprite").texture)
	bunker.initialize(417)
	for index in first_textures.size():
		_check(bunker.get_node("Crates").get_child(index).get_node("Sprite").texture == first_textures[index], "Same seed selects the same decoration frame")

func _bunker_boxes(depth: int) -> void:
	var bunker := _bunker_fixture(depth)
	var actor := _new_player(bunker.entities, bunker.entities.to_local(bunker.spawn_position()))
	bunker.bind_player(actor)
	await _frames(3)
	var inventory_before := actor.inventory.data.to_dict()
	_check(not (bunker.get_node("Boxes").get_child(0) as BunkerLootbox).try_open(actor), "Direct API rejects an out-of-contact player")
	for box: BunkerLootbox in bunker.get_node("Boxes").get_children():
		var previous := bunker.loot_service.metrics().ground_items as int
		var previous_items := bunker.entities.get_children()
		var reference := RandomNumberGenerator.new()
		reference.state = bunker.loot_service.rng.state
		var choices := BunkerReference.pool_choices(box.pool_key)
		var expected := choices[reference.randi_range(0, choices.size() - 1)].duplicate()
		actor.global_position = box.global_position
		await _frames(3)
		_check(box.opened, "Contact opens every box on every depth")
		_check(bunker.loot_service.metrics().ground_items == previous + expected.size(), "Box drops its entire selected bundle")
		var contents := PackedInt32Array()
		for item in bunker.entities.get_children():
			if item is WorldItem and not previous_items.has(item):
				contents.append(item.instance.get_item_id())
		contents.sort()
		expected.sort()
		_check(contents == expected, "Every item in the selected bundle is dropped with its project item id")
		var after := bunker.loot_service.metrics().ground_items as int
		_check(not box.try_open(actor) and bunker.loot_service.metrics().ground_items == after, "Opened box never drops twice")
		_check(box.to_dict() == {"opened": true}, "Opened flag is available to the active bunker save")
		_check(not box.from_dict({"opened": 1}) and box.opened, "Invalid box restore is rejected without changing its state")
	_check(actor.inventory.data.to_dict() == inventory_before, "All contact boxes drop complete bundles on the ground without changing the backpack")
	var box := bunker.get_node("Boxes").get_child(0) as BunkerLootbox
	var second := _new_player(bunker.entities, box.position)
	_check(box.from_dict({"opened": false}), "A closed box record prepares a second-player contact fixture")
	await _frames(3)
	var ground_before: int = bunker.loot_service.metrics().ground_items
	_check(not box.opened and not box.try_open(second) and bunker.loot_service.metrics().ground_items == ground_before, "Unbound player cannot open a contact box on any depth")
	bunker.bind_player(second)
	_check(box.try_open(second) and box.opened, "Explicit replacement binding permits the same contacting player to open")
	ground_before = bunker.loot_service.metrics().ground_items
	_check(box.from_dict(JSON.parse_string(JSON.stringify({"opened": true}))) and not box.try_open(second) and bunker.loot_service.metrics().ground_items == ground_before, "Restoring an already opened box never reissues loot")
	_check(box.from_dict({"opened": false}), "Closed record is accepted before null binding")
	bunker.bind_player(null)
	_check(not box.try_open(second) and not box.opened and bunker.loot_service.metrics().ground_items == ground_before, "Null binding rejects the previously active contacting player")
	bunker.bind_player(actor)
	_check(not box.try_open(second), "Rebinding the first player keeps the old replacement contact unauthorized")
	actor.global_position = box.global_position
	await _frames(3)
	_check(box.opened, "The rebound first player can again open through actual contact")
	var record := bunker.to_dict()
	record.boxes[0].opened = false
	_check(box.opened and bunker.to_dict().boxes[0].opened, "Changing a returned box record cannot change the live box state")
	var probe := actor.status.heat_probe
	_check(probe.is_under_eave() and probe.is_illuminated(), "Bunker heat covers its far room and provides the daylight perception gate")
	var heat := 0.0
	for source in probe.heating_sources():
		heat += source.heat_value
	_check(heat == 5.0, "Bunker supplies exactly five environmental heat units")

func _bunker_special_positions(depth: int) -> void:
	var bunker := _bunker_fixture(depth)
	var actor := _new_player(bunker.entities, bunker.entities.to_local(bunker.spawn_position()))
	bunker.bind_player(actor)
	await _frames(3)
	var choices := BunkerReference.pool_choices(LootTable.BUNKER_SPECIAL)
	var seeds: Array[int] = []
	var random := RandomNumberGenerator.new()
	for choice in choices.size():
		var selected_seed := -1
		for candidate in 4096:
			random.seed = candidate
			if random.randi_range(0, choices.size() - 1) == choice:
				selected_seed = candidate
				break
		_check(selected_seed >= 0, "Every special bundle has a deterministic contact seed")
		seeds.append(selected_seed)
	var boxes_checked := 0
	for box: BunkerLootbox in bunker.get_node("Boxes").get_children():
		if box.pool_key != LootTable.BUNKER_SPECIAL:
			continue
		boxes_checked += 1
		for choice in choices.size():
			actor.global_position = bunker.spawn_position()
			await _frames(3)
			_check(box.from_dict({"opened": false}), "Closed box state permits the next independent contact fixture")
			bunker.loot_service.rng.seed = seeds[choice]
			random.seed = seeds[choice]
			var selection := bunker.loot_service.table.roll_bundle_selection(bunker.loot_service.table.pools[box.pool_key], random)
			_check(selection.project_item_ids == choices[choice] and selection.drop_offsets == PackedVector2Array(SPECIAL_BUNDLE_OFFSETS[choice]), "Bundle selection returns independent item and position fixtures together")
			var selected_state := random.state
			random.seed = seeds[choice]
			_check(bunker.loot_service.table.roll_bundle(bunker.loot_service.table.pools[box.pool_key], random) == choices[choice] and random.state == selected_state, "Item-only selection keeps the same single-draw random sequence")
			selection.drop_offsets[0] += Vector2.ONE
			random.seed = seeds[choice]
			_check(bunker.loot_service.table.roll_bundle_selection(bunker.loot_service.table.pools[box.pool_key], random).drop_offsets == PackedVector2Array(SPECIAL_BUNDLE_OFFSETS[choice]), "Changing a returned position cannot alter the configured bundle")
			var previous_items := bunker.entities.get_children()
			actor.global_position = box.global_position
			await _frames(3)
			_check(box.opened, "Every special box opens through actual contact for every bundle")
			var delivered: Array[WorldItem] = []
			for item in bunker.entities.get_children():
				if item is WorldItem and not previous_items.has(item):
					delivered.append(item)
			_check(delivered.size() == choices[choice].size(), "Special contact delivers the complete selected bundle")
			for index in mini(delivered.size(), choices[choice].size()):
				_check(delivered[index].instance.get_item_id() == choices[choice][index], "Special delivery preserves the independent named item order")
				_check(delivered[index].global_position == box.global_position + SPECIAL_BUNDLE_OFFSETS[choice][index], "Every special bundle member uses its independently recorded box offset")
			var count: int = bunker.loot_service.metrics().ground_items
			_check(not box.try_open(actor) and bunker.loot_service.metrics().ground_items == count, "Positioned bundle cannot be delivered twice")
	_check(boxes_checked == BUNKER_POOL_COUNTS[depth - 1][2], "Every special box on this depth was checked")

func _bunker_box_pre_tree_restore(depth: int) -> void:
	for restore_opened in [true, false]:
		var bunker := load(BUNKER_SCENES[depth - 1]).instantiate() as BunkerWorld
		var signals := [0]
		for box: BunkerLootbox in bunker.get_node("Boxes").get_children():
			box.opened_changed.connect(func(): signals[0] += 1)
			_check(box.from_dict({"opened": true}), "Pre-tree opened record is accepted for every box")
			if not restore_opened:
				_check(box.from_dict({"opened": false}), "A pre-tree closed record replaces an opened record")
		_host.add_child(bunker)
		bunker.set_physics_process(false)
		bunker.initialize(417)
		await _frames(4)
		for box: BunkerLootbox in bunker.get_node("Boxes").get_children():
			var sprite := box.get_node("Sprite") as Sprite2D
			_check(box.opened == restore_opened and sprite.modulate.a == (0.0 if restore_opened else 1.0), "Every restored box applies its opened or closed visibility on ready")
			_check(sprite.texture == (box.opened_texture if restore_opened else box.closed_texture), "Every restored box applies the matching texture")
		_check(signals[0] == 0 and bunker.loot_service.metrics().ground_items == 0, "Pre-tree restore emits no opening event and never regenerates loot")
		bunker.queue_free()
		await _frames(3)

func _bunker_doors(depth: int) -> void:
	var bunker := _bunker_fixture(depth)
	var actor := _new_player(bunker.entities, bunker.entities.to_local(bunker.spawn_position()))
	bunker.bind_player(actor)
	await _frames(3)
	for door: BunkerDoor in bunker.get_node("Doors").get_children():
		actor.global_position = door.global_position + Vector2(10, 20)
		await _frames(3)
		_check(door.opened == not door.locked, "All doors use their depth-specific lock state on contact")
		_check(door.collision_layer == (PhysicsLayers.WORLD if door.locked else 0), "Open doors release solid collision and locked doors retain it")
		_check(not door.try_open(actor), "Door contact cannot open an already opened or locked door")
		_check(not door.from_dict({"opened": 1}), "Door restore validates its boolean flag")
		if door.locked:
			_check(not door.from_dict({"opened": true}), "Locked door cannot be opened by a restore")

func _bunker_zeds(depth: int) -> void:
	var bunker := _bunker_fixture(depth)
	var actor := _new_player(bunker.entities, bunker.entities.to_local(bunker.spawn_position()))
	bunker.bind_player(actor)
	bunker.creature_spawner.creature_spawned.connect(func(creature: CreatureBody) -> void: creature.set_physics_process(false))
	var points := bunker.get_node("ZedPoints").get_children()
	for index in range(1, points.size()):
		points[index].position = Vector2(-20000, -20000)
	var point := points[0] as Marker2D
	await _frames(3)
	actor.global_position = point.global_position + Vector2(800, 0)
	bunker.advance(3.0)
	_check(bunker.spent_points.is_empty(), "Exactly 800 pixels does not activate a spawn point")
	actor.global_position = point.global_position + Vector2(1500.1, 0)
	bunker.advance(3.0)
	_check(bunker.spent_points.is_empty(), "Beyond 1500 pixels does not activate a spawn point")
	actor.global_position = point.global_position + Vector2(800.1, 0)
	bunker.advance(2.99)
	_check(bunker.spent_points.is_empty(), "Spawn check waits for its complete three-second interval")
	var reference := RandomNumberGenerator.new()
	reference.state = bunker.creature_spawner.rng.state
	var selected: int = BUNKER_WEIGHTED_GROUPS[reference.randi_range(0, 8)]
	bunker.advance(0.01)
	_check(bunker.spent_points == [0], "Inside the spawn window activates the point once")
	var creatures := bunker.creature_spawner.creatures()
	_check(creatures.size() == BUNKER_MEMBER_GROUPS[selected].size(), "Shared creature spawning preserves the selected group's full size")
	for index in creatures.size():
		var creature := creatures[index] as CreatureBody
		_check(creature.resource.id == BUNKER_MEMBER_GROUPS[selected][index] and creature.target == actor and creature.persistent, "Every spawned member has the expected type, target and persistence")
	bunker.advance(30.0)
	_check(bunker.creature_spawner.creatures().size() == creatures.size(), "Spent points never refresh during the same visit")
	var replacement := _new_player(bunker.entities, actor.position)
	bunker.bind_player(replacement)
	for creature in creatures:
		_check(creature.target == replacement, "Bunker creatures follow player rebinding")
	bunker.bind_player(null)
	_check(bunker.loot_service.players.is_empty(), "Null rebinding pauses bunker loot")
	for creature in creatures:
		_check(creature.target == null, "Null rebinding clears bunker creature targets")

func _bunker_group_at(bunker: BunkerWorld, point: Node2D) -> Array[StringName]:
	var members: Array[StringName] = []
	for creature in bunker.creature_spawner.creatures():
		var offset := creature.global_position - point.global_position
		if absf(offset.x) <= 200.0 and absf(offset.y) <= 100.0:
			members.append(creature.resource.id)
			_check(creature.persistent and creature.target == bunker.player, "Every member remains persistent and bound to the local player")
	return members

func _bunker_complete_groups(depth: int) -> void:
	var seen: Array[int] = []
	for visit_seed_value in [417, 1, 19, 83, 1462136124]:
		var bunker := _bunker_fixture(depth)
		bunker.initialize(visit_seed_value)
		var actor := _new_player(bunker.entities, bunker.entities.to_local(bunker.spawn_position()))
		bunker.bind_player(actor)
		bunker.creature_spawner.creature_spawned.connect(func(creature: CreatureBody) -> void: creature.set_physics_process(false))
		await _frames(3)
		for point in bunker.get_node("ZedPoints").get_children():
			actor.global_position = point.global_position + Vector2(900, 0)
			bunker.check_zed_points()
		_check(bunker.spent_points.size() == [5, 12, 21][depth - 1], "Visiting every authored point commits every complete group")
		for point in bunker.get_node("ZedPoints").get_children():
			var members := _bunker_group_at(bunker, point)
			var selected := BUNKER_MEMBER_GROUPS.find(members)
			_check(selected >= 0, "Every authored point creates one complete five-fast, seven-army, three-shooter, mixed, or tank group: %s %s" % [point.name, members])
			if selected >= 0 and not seen.has(selected):
				seen.append(selected)
		var count := bunker.creature_spawner.creatures().size()
		bunker.advance(30.0)
		_check(bunker.creature_spawner.creatures().size() == count, "Complete committed groups never produce replacement members")
		bunker.queue_free()
		await _frames(3)
	_check(seen.size() == 5, "Real layouts and visit seeds exercise all five independent group definitions")

func _bunker_complete_entry() -> void:
	var saved_seconds := TimeSystem.survival_seconds
	var world := await _visit_world(1, 1)
	TimeSystem.survival_seconds = 900.0
	await _visit_start(world)
	var bunker := world.bunker_host.bunker
	bunker.set_physics_process(false)
	bunker.creature_spawner.creature_spawned.connect(func(creature: CreatureBody) -> void: creature.set_physics_process(false))
	bunker.advance(3.0)
	var point := bunker.get_node("ZedPoints/Point2") as Marker2D
	_check(bunker.spent_points.has(2) and _bunker_group_at(bunker, point) == BUNKER_MEMBER_GROUPS[0], "Normal seed-one entry at 900 survival seconds creates all five fast zombies at its eastern point")
	bunker.advance(30.0)
	_check(_bunker_group_at(bunker, point) == BUNKER_MEMBER_GROUPS[0], "Normal entry keeps the complete eastern group through later checks")
	world.queue_free()
	await _frames(3)
	TimeSystem.survival_seconds = saved_seconds

func _bunker_door_restore(depth: int) -> void:
	var bunker := _bunker_fixture(depth)
	var actor := _new_player(bunker.entities, bunker.entities.to_local(bunker.spawn_position()))
	bunker.bind_player(actor)
	var door := bunker.get_node("Doors/Door2") as BunkerDoor
	var sprite := door.get_node("Sprite") as Sprite2D
	var authored_position := sprite.position
	actor.global_position = door.global_position + Vector2(10, 20)
	await _frames(45)
	_check(door.opened and sprite.position == authored_position - Vector2(0, 100), "Contact finishes the upward door animation")
	actor.global_position = bunker.spawn_position()
	await _frames(3)
	_check(door.from_dict({"opened": false}), "A valid closed record replaces an opened door")
	await _frames(3)
	_check(sprite.position == authored_position and sprite.modulate.a == 1.0 and door.collision_layer == PhysicsLayers.WORLD, "Closed restore synchronizes authored sprite position, opacity and solid collision")
	_check(door.from_dict({"opened": true}), "A valid open record replaces a closed door")
	await _frames(3)
	_check(sprite.position == authored_position - Vector2(0, 100) and sprite.modulate.a == 0.0 and door.collision_layer == 0, "Open restore synchronizes the final slide, opacity and collision")
	_check(door.from_dict({"opened": false}), "Door can return to its authored closed position repeatedly")
	await _frames(3)
	actor.global_position = door.global_position + Vector2(10, 20)
	await _frames(5)
	actor.global_position = bunker.spawn_position()
	_check(door.from_dict({"opened": false}), "Closed restore interrupts an active opening tween")
	await _frames(45)
	_check(sprite.position == authored_position and sprite.modulate.a == 1.0 and not door.opened, "An interrupted tween cannot move a restored closed sprite")
	bunker.queue_free()
	await _frames(3)
	var restored := load(BUNKER_SCENES[depth - 1]).instantiate() as BunkerWorld
	var restored_door := restored.get_node("Doors/Door2") as BunkerDoor
	var restored_sprite := restored_door.get_node("Sprite") as Sprite2D
	var restored_origin := restored_sprite.position
	_check(restored_door.from_dict({"opened": true}), "Door accepts an open record before entering the scene tree")
	restored.position = Vector2(0, 18000)
	_host.add_child(restored)
	restored.set_physics_process(false)
	await _frames(3)
	_check(restored_door.opened and restored_sprite.position == restored_origin - Vector2(0, 100) and restored_sprite.modulate.a == 0.0 and restored_door.collision_layer == 0, "Ready applies a restored open record to authored sprite position and collision")
	_check(restored_door.from_dict({"opened": false}), "A preloaded open door can be closed after ready")
	await _frames(3)
	_check(restored_sprite.position == restored_origin and restored_sprite.modulate.a == 1.0 and restored_door.collision_layer == PhysicsLayers.WORLD, "Closing a preloaded door restores its authored visual and physics state")

func _bunker_blocked_retry() -> void:
	var bunker := _bunker_fixture(1)
	var actor := _new_player(bunker.entities, bunker.entities.to_local(bunker.spawn_position()))
	bunker.bind_player(actor)
	bunker.creature_spawner.creature_spawned.connect(func(creature: CreatureBody) -> void: creature.set_physics_process(false))
	var obstacle := StaticBody2D.new()
	obstacle.collision_layer = PhysicsLayers.WORLD
	obstacle.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(12390, 2220)
	shape.shape = rectangle
	obstacle.add_child(shape)
	bunker.add_child(obstacle)
	obstacle.position = rectangle.size / 2.0
	await _frames(3)
	var saved_rng := bunker.creature_spawner.rng.state
	bunker.check_zed_points()
	_check(bunker.spent_points.is_empty() and bunker.creature_spawner.creatures().is_empty(), "Completely blocked scatter consumes no point and leaves no partial group")
	_check(bunker.creature_spawner.rng.state == saved_rng, "Rejected complete groups preserve the visit random stream")
	obstacle.queue_free()
	await _frames(3)
	bunker.check_zed_points()
	_check(not bunker.spent_points.is_empty(), "A previously blocked point retries after the obstacle is removed")
	for index in bunker.spent_points:
		_check(BUNKER_MEMBER_GROUPS.has(_bunker_group_at(bunker, bunker.get_node("ZedPoints").get_child(index))), "Retry commits an entire independent member group")

func _visit_world(depth: int, map_seed := 1) -> GameWorld:
	GameConfig.map_seed = map_seed
	GameConfig.level = depth
	TimeSystem.set_physics_process(false)
	TimeSystem.reset_run()
	var world: GameWorld = load("res://world.tscn").instantiate()
	_host.add_child(world)
	for frame in 90:
		if world.is_world_ready:
			break
		await _frames(1)
	_check(world.is_world_ready, "Visit world finishes normal startup")
	world.player.set_physics_process(false)
	world.player.status.process_mode = Node.PROCESS_MODE_DISABLED
	return world

func _visit_entrance(world: GameWorld) -> BunkerEntrance:
	for site in world.event_sites:
		if site is BunkerEntrance:
			return site
	return null

func _wait_transition(host: BunkerHost) -> void:
	for frame in 120:
		if not host.transitioning:
			break
		await _frames(1)
	_check(not host.transitioning, "Transition finishes within its animation budget")

func _visit_start(world: GameWorld) -> void:
	var actor := world.player
	var entrance := _visit_entrance(world)
	_check(entrance != null, "Visit has its generated entrance")
	actor.global_position = entrance.global_position
	await _frames(4)
	entrance.request_entry(actor)
	_check(world.bunker_host.dialog.visible and not actor.locks.allows(ControlLocks.ALL), "Entry request opens confirmation and locks only the actor")
	world.bunker_host.dialog.button_action()
	await _wait_transition(world.bunker_host)
	_check(world.world_state.in_bunker, "Confirmed request enters the bunker")

func _bunker_visit(depth: int) -> void:
	var world := await _visit_world(depth)
	world.airdrop_system.set_physics_process(false)
	var airdrop := world.airdrop_system.drop(world.player.global_position + Vector2(2000, 0))
	world.airdrop_system.tick(2.0)
	var airdrop_age := airdrop.age
	var actor := world.player
	var entrance := _visit_entrance(world)
	actor.global_position = entrance.global_position
	await _frames(4)
	var position := actor.global_position
	world.bunker_host.dialog.cancel()
	var inventory := actor.inventory.data.to_dict()
	var status := actor.status.to_dict()
	var held_slot := actor.weapon_hands.held_slot
	var ui := world.inventory_ui
	var status_ui := world.status_ui
	var surface_count := world.entities.get_child_count()
	var old_vehicles := world.vehicle_spawner.to_dict()
	var surface_item := world.loot_service.spawn_item_at(position + Vector2(50, 100), load("res://item/res/number_item/rag.tres").id)
	TimeSystem.total_minutes = 120
	WeatherSystem.set_weather(true, GameWeather.Precipitation.BLIZZARD)
	await _visit_start(world)
	var bunker := world.bunker_host.bunker
	world.airdrop_system.tick(1480.0)
	_check(airdrop.age == airdrop_age and world.airdrop_system.drop(bunker.spawn_position()) == null, "Surface airdrop descent and requests pause inside bunker")
	_check(world.world_state.bunker_depth == depth and bunker.depth == depth, "Current island selects its corresponding depth")
	_check(actor.get_parent() == bunker.entities and actor.global_position == bunker.spawn_position(), "Same player migrates to the authored bunker spawn")
	_check(actor.inventory.data.to_dict() == inventory and actor.status.to_dict() == status and actor.weapon_hands.held_slot == held_slot, "Migration preserves inventory, status and held slot")
	_check(world.inventory_ui == ui and world.status_ui == status_ui and ui.player == actor and status_ui.status == actor.status, "Existing inventory and status interfaces keep the same player")
	_check(not world.ground.visible and not world.entities.visible and not world.ground.can_process() and not world.entities.can_process(), "Surface branches are hidden and disabled")
	_check(not world.loot_service.can_process() and not world.creature_spawner.can_process() and not world.vehicle_spawner.can_process() and not world.creature_spawner.voices.can_process(), "Every surface service is paused")
	_check(bunker.pixel_bounds().position.y > WorldGrid.SIZE_IN_BLOCKS * WorldGrid.BLOCK_PX, "Bunker is beyond surface physics coordinates")
	var camera := actor.get_node("Camera2D") as Camera2D
	_check(camera.limit_top == int(bunker.pixel_bounds().position.y) and camera.limit_right == int(bunker.pixel_bounds().end.x), "Camera uses bunker pixel limits")
	_check(TimeSystem.is_night() and not actor.status.time_system.is_night() and world.atmosphere.tint.color == Color.WHITE, "Real night clock continues with daylight environment")
	_check(not WeatherSystem.is_raining and not world.atmosphere.particles.emitting and world.atmosphere.overlay.modulate.a == 0.0, "Entering immediately stops rain and all precipitation visuals")
	_check(actor.status.compute_temperature_delta() == actor.status.clothing_heat_sum() - GameConfig.profile.day_cold + 5.0, "Bunker temperature includes five heat units and no night or rain cold")
	_check(actor.deploy_controller.restricted_query.call(actor, actor.global_position) and actor.plant_controller.soil_query.call(actor.global_position) != &"", "All deployment kinds and planting are forbidden")
	var passive := actor.progression.to_dict()
	passive.energy_remaining = PlayerProgression.ENERGY_BOOST_SECONDS
	passive.passive_elapsed = 9.5
	_check(actor.progression.from_dict(passive), "Drink boost and nearly complete passive interval are prepared")
	for step in 600:
		actor.status.clock_advanced.emit(1.0 / 60.0)
	_check(actor.progression.energy_boost_remaining == 0.0 and actor.progression.to_dict().passive_elapsed == 9.5 \
		and actor.progression.experience == passive.experience, "Drink timer expires in fractional steps while passive experience remains frozen")
	var weather_rng := WeatherSystem.rng.state
	var weather_left := WeatherSystem.check_remaining
	var surface_rng := world.loot_service.rng.state
	var creature_rng := world.creature_spawner.rng.state
	var survival_seconds := TimeSystem.survival_seconds
	TimeSystem.advance(1480.0)
	world.loot_service.tick(1480.0)
	world.creature_spawner.tick(1480.0)
	world.vehicle_spawner.advance(1480.0)
	await _frames(4)
	_check(TimeSystem.survival_seconds == survival_seconds + 1480.0 and WeatherSystem.rng.state == weather_rng and not WeatherSystem.is_raining, "Survival clock advances across weather checks without precipitation or weather random draws")
	_check(is_equal_approx(WeatherSystem.check_remaining, fposmod(weather_left - 1480.0, GameWeather.CHECK_SECONDS)), "Weather check remainder continues while underground")
	_check(WorldActionContext.is_live(surface_item) and world.loot_service.rng.state == surface_rng and world.creature_spawner.rng.state == creature_rng \
		and world.vehicle_spawner.to_dict() == old_vehicles, "Full surface recycle cycle preserves its loot, spawn random states and vehicle clocks")
	ui.show()
	_check(ui.is_open and not actor.locks.allows(ControlLocks.COMBAT), "Inventory remains operable underground with its normal combat lock")
	_drop_inventory_rag(actor)
	_check(actor.item_drop_target.container == bunker.entities and actor.item_drop_target.register_ground_item == bunker.loot_service.register_ground_item, "Underground drops use the bunker service")
	ui.hide()
	actor.global_position = bunker.get_node("Exit").global_position
	await _frames(4)
	(bunker.get_node("Exit/Interaction") as BunkerExit).interact(actor)
	_check(world.bunker_host.dialog.visible and not world.bunker_host.transitioning, "Exit opens confirmation before migration")
	world.bunker_host.dialog.button_action()
	await _wait_transition(world.bunker_host)
	_check(not world.world_state.in_bunker and actor.get_parent() == world.entities and actor.global_position == position, "Exit restores the same player to its saved surface position")
	_check(actor.inventory.data.to_dict() == inventory and actor.status.to_dict() == status and actor.weapon_hands.held_slot == held_slot, "Exit preserves inventory, status and held slot")
	_check(world.entities.get_child_count() == surface_count + 1 and WorldActionContext.is_live(surface_item), "Surface entities and ground loot survive the visit")
	_check(world.ground.visible and world.entities.visible and world.ground.can_process() and world.entities.can_process(), "Surface visibility and processing resume")
	world.airdrop_system.tick(1.0)
	_check(airdrop.is_landed(), "Surface airdrop descent resumes at its saved remainder")
	_check(actor.item_drop_target.container == world.entities and camera.limit_top == 0 and camera.limit_bottom == WorldGrid.SIZE_IN_BLOCKS * WorldGrid.BLOCK_PX, "Surface drop container and camera are restored")
	ui.show()
	_drop_inventory_rag(actor)
	ui.hide()
	_check(entrance.reopen_remaining > 1799.0 and not actor.deploy_controller.restricted_query.call(actor, actor.global_position), "Exit closes entrance and restores deployment gate")
	actor.status.clock_advanced.emit(0.5)
	_check(actor.progression.experience == passive.experience + SURFACE_PASSIVE_EXPERIENCE[depth], "Surface passive accumulation resumes at its saved remainder")
	_check(TimeSystem.advanced.is_connected(WeatherSystem.advance), "Weather service source is restored on exit")
	TimeSystem.set_physics_process(true)

func _drop_inventory_rag(actor: Player) -> void:
	var dropped := (load("res://item/res/number_item/rag.tres") as ItemResource).create_instance()
	_check(actor.inventory.put_to_inventory(dropped), "Rag is stored for a real inventory drop command")
	var source: ItemSlotRef
	for gear in actor.inventory.equipment_slots:
		if gear is Gear:
			for index in gear.slots.size():
				if gear.slots[index] == dropped:
					source = ItemSlotRef.in_gear(gear, index)
	_check(source != null and actor.inventory.drop(source, dropped), "Real inventory drop command uses the currently injected container")

func _bunker_visit_lifecycle() -> void:
	var world := await _visit_world(2)
	await _visit_start(world)
	var actor := world.player
	var first_origin := world.world_state.surface_position
	var bunker := world.bunker_host.bunker
	world.bind_player(null)
	_check(world.world_state.in_bunker and world.inventory_ui.player == null and bunker.loot_service.players.is_empty(), "Null binding keeps the visit and clears interface and bunker services")
	world.bind_player(actor)
	_check(world.inventory_ui.player == actor and bunker.creature_spawner.player == actor and actor.get_parent() == bunker.entities, "Same resident rebind restores interfaces and creature targets")
	world.inventory_ui.show()
	var inventory := actor.inventory.data.to_dict()
	_host.remove_child(world)
	_check(TimeSystem.advanced.is_connected(WeatherSystem.advance), "World leaving tree releases the global weather gate")
	_host.add_child(world)
	await _frames(6)
	_check(world.bunker_host.bunker == bunker and actor.inventory.data.to_dict() == inventory and not world.entities.can_process(), "World reentry preserves the visit, inventory and surface pause")
	_check(world.inventory_ui.player == actor and world.inventory_ui.is_open and not actor.locks.allows(ControlLocks.COMBAT), "Visible inventory lock resumes after world reentry")
	_check(not TimeSystem.advanced.is_connected(WeatherSystem.advance) and actor.status.time_system == world.bunker_host.environment.daylight, "Reentry reinstates weather and daylight gates")
	world.inventory_ui.hide()
	var second := _new_player(world.entities, Vector2(800, 2000))
	var second_origin := second.global_position
	world.bind_player(second)
	_check(second.get_parent() == bunker.entities and actor.get_parent() == world.entities and world.inventory_ui.player == second, "Replacement actor enters and previous resident returns to surface")
	_check(actor.global_position == first_origin and second.global_position == bunker.spawn_position() and world.world_state.surface_position == second_origin, "Each replacement preserves its own exact surface origin")
	_check(actor.status.time_system == TimeSystem and second.status.time_system == world.bunker_host.environment.daylight, "Daylight injection follows the explicit resident")
	world.bind_player(actor)
	_check(second.get_parent() == world.entities and second.global_position == second_origin and actor.global_position == bunker.spawn_position() and world.world_state.surface_position == first_origin, "Rebinding the first resident returns the second to its own origin")
	world.bind_player(second)
	_check(actor.global_position == first_origin and world.world_state.surface_position == second_origin, "Repeated replacement retains both exact return points")
	second.status.health = 0.0
	await _frames(6)
	_check(not world.world_state.in_bunker and world.bunker_host.bunker == null and second.get_parent() == world.entities, "Death removes bunker and returns the same dead actor to surface")
	_check(second.global_position == second_origin and actor.global_position == first_origin, "Death returns the current resident without moving the former resident")
	_check(not second.input_enabled and world.entities.can_process() and TimeSystem.advanced.is_connected(WeatherSystem.advance), "Death leaves player controls disabled and restores surface services")
	TimeSystem.set_physics_process(true)

func _bunker_surface_service_clocks() -> void:
	var world := await _visit_world(2)
	var actor := world.player
	actor.global_position = _visit_entrance(world).global_position + Vector2(0, 200)
	world.vehicle_spawner.set_physics_process(false)
	world.creature_spawner.set_physics_process(false)
	var voices := world.creature_spawner.voices
	voices.set_physics_process(false)
	var vehicle := world.vehicle_spawner.vehicles()[0]
	var spawn_id := vehicle.spawn_id
	vehicle.take_damage(DamageInfo.new(10000.0, DamageInfo.Source.BULLET, actor))
	await _frames(maxi(200, ceili(VehicleExplosion.EXPLOSION_SOUND.get_length() * 60.0) + 12))
	var vehicle_record: Dictionary = world.vehicle_spawner.to_dict()
	var waiting := false
	for entry in vehicle_record.entries:
		if entry.spawn_id == String(spawn_id):
			waiting = entry.waiting and entry.respawn_remaining == 600.0 and entry.vehicle.is_empty()
	_check(waiting, "Destroying a real surface vehicle prepares a nonzero ten-minute respawn record")
	var resource := load("res://creature/resources/zed_normal.tres") as CreatureResource
	var engaged := 0
	var voice_source: CreatureBody
	for attempt in 64:
		var creature := world.creature_spawner.spawn(resource, actor.global_position + Vector2(120 + attempt * 10, 150), true)
		if creature != null:
			creature.set_physics_process(false)
			creature.set_engaged(true)
			voice_source = creature
			engaged += 1
		if engaged == 6:
			break
	_check(engaged == 6 and voices.tier == 2 and voices._crowd_left > 0.0, "Six real engaged zombies prepare an active nonzero crowd scheduler")
	_check(voices.play(voice_source, resource.spotted_sound), "A real creature voice prepares a nonzero active audio slot")
	voices.tick(0.125)
	var crowd_left := voices._crowd_left
	var voice_rng := voices.rng.state
	var voice_slots := voices._slots.duplicate(true)
	var voice_cooldowns := voices._cooldowns.duplicate()
	world.loot_service.respawn_timer.start(40.0)
	await _visit_start(world)
	var bunker := world.bunker_host.bunker
	bunker.depth = 1
	var passive := actor.progression.to_dict()
	passive.energy_remaining = 4.25
	passive.passive_elapsed = 9.5
	_check(actor.progression.from_dict(passive), "Independent drink and passive remainders are prepared with an island different from layout depth")
	for step in 255:
		actor.status.clock_advanced.emit(1.0 / 60.0)
	_check(actor.progression.energy_boost_remaining == 0.0 and actor.progression.experience == passive.experience and actor.progression.to_dict().passive_elapsed == 9.5, "Drink expiry progresses while passive remainder stays frozen irrespective of layout depth")
	var timer_left := world.loot_service.respawn_timer.time_left
	var cycles: int = world.loot_service.metrics().cycles
	await _frames(30)
	world.vehicle_spawner.advance(600.0)
	world.loot_service.tick(1480.0)
	_check(timer_left > 0.0 and world.loot_service.respawn_timer.time_left == timer_left and world.loot_service.metrics().cycles == cycles, "The actual surface loot Timer and refresh cycle retain their nonzero remainder underground")
	_check(world.vehicle_spawner.to_dict() == vehicle_record, "The destroyed vehicle waiting record and random stream do not advance underground")
	_check(voices._crowd_left == crowd_left and voices.rng.state == voice_rng and voices.crowd_player.stream_paused, "Paused surface audio preserves nonzero crowd timing and random state")
	_check(voices._slots == voice_slots and voices._cooldowns == voice_cooldowns, "Actual active voice slots and cooldowns retain their saved remaining time")
	world.bind_player(null)
	world.bind_player(actor)
	await _frames(3)
	_check(voices._crowd_left == crowd_left and voices.rng.state == voice_rng, "Null and resident rebinding do not reset the suspended crowd scheduler")
	_check(voices._slots == voice_slots and voices._cooldowns == voice_cooldowns, "Rebinding preserves active surface voices as well as the crowd scheduler")
	actor.global_position = bunker.get_node("Exit").global_position
	await _frames(4)
	world.bunker_host.request_exit(actor)
	world.bunker_host.dialog.button_action()
	await _wait_transition(world.bunker_host)
	await _frames(6)
	_check(world.loot_service.respawn_timer.time_left < timer_left and world.loot_service.respawn_timer.time_left > 0.0, "The same loot Timer resumes without restarting its saved remainder")
	world.vehicle_spawner.advance(0.25)
	for entry in world.vehicle_spawner.to_dict().entries:
		if entry.spawn_id == String(spawn_id):
			_check(entry.waiting and entry.respawn_remaining == 599.75 and entry.vehicle.is_empty(), "Vehicle respawn continues from its saved remainder after returning")
	_check(not voices.crowd_player.stream_paused and voices._crowd_left == crowd_left, "Returning restores audio playback without resetting the frozen scheduler")
	voices.tick(0.125)
	_check(is_equal_approx(voices._crowd_left, crowd_left - 0.125), "The active crowd scheduler resumes at its saved nonzero remainder")
	actor.status.clock_advanced.emit(0.5)
	_check(actor.progression.experience == passive.experience + 3, "Island two grants the independently fixed three passive experience after the saved half-second")
	TimeSystem.set_physics_process(true)

func _bunker_confirmation_contact(depth: int) -> void:
	var world := await _visit_world(depth)
	var actor := world.player
	var entrance := _visit_entrance(world)
	var dialog := world.bunker_host.dialog
	var messages: Array[String] = []
	actor.message_requested.connect(func(message: String, _tone: StringName): messages.append(message))
	actor.global_position = entrance.global_position + Vector2(0, 200)
	await _frames(4)
	actor.global_position = entrance.global_position
	await _frames(4)
	_check(dialog.visible and entrance.discovered, "Moving into the entrance opens confirmation without an interaction key")
	if not dialog.visible:
		entrance.request_entry(actor)
	dialog.cancel()
	await _frames(8)
	_check(not dialog.visible, "Canceled entrance confirmation stays closed while the actor remains in contact")
	actor.global_position += Vector2(0, 200)
	await _frames(4)
	actor.global_position = entrance.global_position
	await _frames(4)
	_check(dialog.visible, "Leaving and reentering the entrance permits another contact confirmation")
	if not dialog.visible:
		entrance.request_entry(actor)
	dialog.button_action()
	await _wait_transition(world.bunker_host)
	_check(world.world_state.in_bunker, "Contact confirmation enters the selected bunker depth")
	var exit := world.bunker_host.bunker.get_node("Exit/Interaction") as BunkerExit
	actor.global_position = exit.global_position
	await _frames(4)
	_check(dialog.visible, "Moving into every bunker exit opens confirmation without an interaction key")
	if not dialog.visible:
		exit.interact(actor)
	dialog.cancel()
	await _frames(8)
	_check(not dialog.visible and world.world_state.in_bunker, "Canceled exit confirmation requires a new contact")
	exit.interact(actor)
	actor.global_position += Vector2(0, 150)
	await _frames(4)
	dialog.button_action()
	_check(not world.bunker_host.transitioning and world.world_state.in_bunker, "Exit confirmation rechecks current shapes when an actor moves during the physics pause")
	await _frames(4)
	actor.global_position = exit.global_position
	await _frames(4)
	_check(dialog.visible, "Leaving and reentering the exit opens confirmation again")
	if not dialog.visible:
		exit.interact(actor)
	dialog.button_action()
	await _wait_transition(world.bunker_host)
	await _frames(4)
	_check(not world.world_state.in_bunker and not dialog.visible and messages.is_empty(), "Returning to the saved contact position does not retrigger the entrance")
	actor.global_position += Vector2(0, 200)
	await _frames(4)
	actor.global_position = entrance.global_position
	await _frames(4)
	_check(messages == [tr("Bunker closed")] and not dialog.visible, "Contact with a closed entrance displays its message")
	await _frames(8)
	_check(messages.size() == 1, "Closed entrance contact does not repeat its message")
	actor.global_position += Vector2(0, 200)
	await _frames(4)
	actor.global_position = entrance.global_position
	await _frames(4)
	_check(messages == [tr("Bunker closed"), tr("Bunker closed")], "A new closed-entrance contact displays the message again")
	TimeSystem.set_physics_process(true)

func _bunker_confirmation_modal(depth: int) -> void:
	var world := await _visit_world(depth)
	var actor := world.player
	var entrance := _visit_entrance(world)
	var dialog := world.bunker_host.dialog
	actor.global_position = entrance.global_position + Vector2(0, 200)
	await _frames(4)
	actor.status.process_mode = Node.PROCESS_MODE_INHERIT
	TimeSystem.set_physics_process(true)
	world.loot_service.respawn_timer.start(40.0)
	actor.global_position = entrance.global_position
	await _frames(4)
	if not dialog.visible:
		entrance.request_entry(actor)
	var attacker := await _bunker_modal_hold(world, actor, world.loot_service.respawn_timer)
	var cancel_event := InputEventAction.new()
	cancel_event.action = &"ui_cancel"
	cancel_event.pressed = true
	Input.parse_input_event(cancel_event)
	await _frames(4)
	_check(not dialog.visible and not get_tree().paused and actor.locks.allows(ControlLocks.ALL), "Cancel input works during pause and releases only the confirmation session")
	await _frames(75)
	_check(actor.status.clock_time > 1.0 and world.loot_service.respawn_timer.time_left < 39.0, "Native status and the same Timer resume after cancel")
	_check(attacker.hits[0] > 0, "The same native creature attack resumes after entry cancellation")
	if is_instance_valid(attacker.creature):
		attacker.creature.remove_quietly()
	actor.global_position += Vector2(0, 200)
	await _frames(4)
	actor.global_position = entrance.global_position
	await _frames(4)
	if not dialog.visible:
		entrance.request_entry(actor)
	dialog.get_node("Background/Button").pressed.emit()
	await _wait_transition(world.bunker_host)
	_check(world.world_state.in_bunker and not get_tree().paused, "The dialog button confirms while paused and resumes before migration")
	var bunker := world.bunker_host.bunker
	var exit := bunker.get_node("Exit/Interaction") as BunkerExit
	bunker.loot_service.respawn_timer.start(40.0)
	actor.global_position = exit.global_position + Vector2(0, 30)
	await _frames(4)
	if not dialog.visible:
		exit.interact(actor)
	attacker = await _bunker_modal_hold(world, actor, bunker.loot_service.respawn_timer)
	dialog.cancel()
	await _frames(75)
	_check(not get_tree().paused and bunker.loot_service.respawn_timer.time_left < 39.0, "The underground Timer resumes after exit cancellation")
	_check(attacker.hits[0] > 0, "The same native creature attack resumes after exit cancellation")
	if is_instance_valid(attacker.creature):
		attacker.creature.remove_quietly()
	exit.interact(actor)
	_check(dialog.visible and get_tree().paused, "The explicit exit API remains available after contact cancellation")
	dialog.get_node("Background/Button").pressed.emit()
	await _wait_transition(world.bunker_host)
	_check(not get_tree().paused and not world.world_state.in_bunker, "Exit confirmation resumes the tree before returning to the surface")

func _bunker_modal_hold(world: GameWorld, actor: Player, timer: Timer) -> Dictionary:
	var spawner := world.bunker_host.bunker.creature_spawner if world.world_state.in_bunker else world.creature_spawner
	var target := actor
	if world.world_state.in_bunker:
		var bunker := world.bunker_host.bunker
		target = _new_player(bunker.entities, bunker.entities.to_local(bunker.spawn_position()))
	var creature: CreatureBody
	for offset in [Vector2(0, 10), Vector2(10, 0), Vector2(-10, 0), Vector2(0, -10), Vector2(20, 0), Vector2(-20, 0)]:
		var candidate := spawner.spawn(load("res://creature/resources/zed_normal.tres"), target.global_position + offset, true)
		if candidate != null:
			candidate.target = target
			if candidate.touching_target() and candidate.has_clear_line_to(target.global_position):
				creature = candidate
				break
			candidate.remove_quietly()
	_check(creature != null, "A real creature prepares the confirmation attack fixture")
	if creature == null:
		return {"creature": null, "hits": [0]}
	creature.target = target
	_check(creature.touching_target() and creature.has_clear_line_to(target.global_position), "The native creature has actual contact and a clear attack path")
	creature.state_machine.set_state(&"Attack")
	var attack := creature.state_machine.current as CreatureAttackState
	attack._left = 0.125
	var hits := [0]
	creature.player_hit.connect(func(_info: DamageInfo): hits[0] += 1)
	actor.status.health = 50.0
	actor.status.hunger = 0.0
	actor.status.thirst = 0.0
	actor.status.is_bleeding = true
	var status := actor.status.to_dict()
	var time := TimeSystem.survival_seconds
	var left := timer.time_left
	_check(left > 0.0 and world.bunker_host.dialog.visible and get_tree().paused, "An active confirmation pauses the scene tree with a nonzero native Timer")
	_check(world.bunker_host.dialog.can_process() and world.bunker_host.dialog.get_node("Background/Button").can_process(), "The dialog and its button process during the pause")
	await _frames(90)
	_check(actor.status.to_dict() == status, "Native starvation, bleeding and status clocks remain unchanged across a long confirmation")
	_check(timer.time_left == left and TimeSystem.survival_seconds == time, "Native service Timer and survival time do not advance while confirming")
	_check(attack._left == 0.125 and hits[0] == 0, "The real creature attack timer and damage path remain frozen during confirmation")
	print("CONFIRMATION_HOLD health=", actor.status.health, " clock=", actor.status.clock_time, " timer=", timer.time_left, " paused=", get_tree().paused)
	return {"creature": creature, "hits": hits}

func _bunker_confirmation_two_worlds() -> void:
	var first := await _visit_world(1)
	var second := await _visit_world(1)
	var first_actor := first.player
	var second_actor := second.player
	var first_entrance := _visit_entrance(first)
	var second_entrance := _visit_entrance(second)
	first_actor.global_position = first_entrance.global_position
	await _frames(4)
	_check(first.bunker_host.dialog.visible and get_tree().paused and not second.bunker_host.dialog.visible, "Only the contacting world owns the modal confirmation")
	second.bunker_host.request_entry(second_actor, second_entrance)
	second.bind_player(null)
	_check(get_tree().paused and first.bunker_host.dialog.visible and not second.bunker_host.dialog.visible, "Another world cannot acquire or clear an existing confirmation pause")
	first.bunker_host.dialog.cancel()
	_check(not get_tree().paused, "The owning world can release its confirmation")
	second.bind_player(second_actor)
	second_actor.global_position = second_entrance.global_position
	await _frames(4)
	_check(second.bunker_host.dialog.visible and get_tree().paused, "The second world can own a later confirmation")
	first.queue_free()
	await _frames(4)
	_check(get_tree().paused and second.bunker_host.dialog.visible, "Removing an unrelated world does not resume the owner's modal pause")
	second.bunker_host.dialog.cancel()
	_check(not get_tree().paused, "The second owner releases its own pause")
	TimeSystem.set_physics_process(true)

func _bunker_confirmation_cleanup(leaving: bool) -> void:
	var world := await _visit_world(1)
	var actor := world.player
	var entrance := _visit_entrance(world)
	var dialog := world.bunker_host.dialog
	actor.global_position = entrance.global_position
	await _frames(4)
	if leaving:
		dialog.button_action()
		await _wait_transition(world.bunker_host)
		actor.global_position = world.bunker_host.bunker.get_node("Exit").global_position
		await _frames(4)
	_check(dialog.visible and get_tree().paused, "Contact prepares an owned pause for confirmation cleanup")
	world.bind_player(null)
	_check(not get_tree().paused and not dialog.visible and actor.locks.allows(ControlLocks.ALL), "Null binding releases the old actor lock and the owned pause")
	world.bind_player(actor)
	var open := func():
		if leaving:
			world.bunker_host.request_exit(world.player)
		else:
			entrance.request_entry(world.player)
	open.call()
	_check(dialog.visible and get_tree().paused, "Explicit request can reopen confirmation for the rebound actor")
	var second := _new_player(world.entities, Vector2(800, 2000))
	world.bind_player(second)
	_check(not get_tree().paused and not dialog.visible and actor.locks.allows(ControlLocks.ALL), "Replacement binding clears the previous actor confirmation")
	second.global_position = world.bunker_host.bunker.get_node("Exit").global_position if leaving else entrance.global_position
	await _frames(4)
	_check(dialog.visible and get_tree().paused, "The replacement actor gets its own contact confirmation")
	dialog.cancel()
	get_tree().paused = true
	open.call()
	world.bind_player(null)
	_check(get_tree().paused and not dialog.visible, "An existing external pause is not claimed or cleared by a rejected confirmation")
	get_tree().paused = false
	world.bind_player(second)
	open.call()
	_check(dialog.visible and get_tree().paused, "The explicit API works after the external pause ends")
	_host.remove_child(world)
	_check(not get_tree().paused and not dialog.visible and second.locks.allows(ControlLocks.ALL), "World removal releases the confirmation pause and control source")
	_host.add_child(world)
	await _frames(4)
	_check(not dialog.visible and not get_tree().paused, "World reentry does not repeat the canceled contact confirmation")
	open.call()
	_check(dialog.visible and get_tree().paused, "World reentry preserves the explicit confirmation API")
	second.queue_free()
	await _frames(6)
	_check(not get_tree().paused and not dialog.visible and world.player == null, "Releasing a pending actor is detected while paused and resumes the scene tree")
	if leaving:
		_check(not world.world_state.in_bunker and world.bunker_host.bunker == null and world.entities.can_process(), "Releasing the exit actor also clears the visit and restores the surface")
	TimeSystem.set_physics_process(true)

func _bunker_visit_cancellation() -> void:
	var world := await _visit_world(1)
	var actor := world.player
	var entrance := _visit_entrance(world)
	actor.global_position = entrance.global_position
	await _frames(4)
	entrance.request_entry(actor)
	world.bunker_host.dialog.cancel()
	_check(not world.world_state.in_bunker and actor.locks.allows(ControlLocks.ALL), "Canceling confirmation releases its lock without migrating")
	entrance.request_entry(actor)
	actor.global_position += Vector2(0, 300)
	await _frames(4)
	world.bunker_host.dialog.button_action()
	_check(not world.bunker_host.transitioning and not world.world_state.in_bunker, "Confirmation revalidates actual entrance contact")
	actor.global_position = entrance.global_position
	await _frames(4)
	entrance.request_entry(actor)
	world.bunker_host.dialog.button_action()
	world.bind_player(null)
	await _frames(30)
	_check(not world.world_state.in_bunker and not world.bunker_host.transitioning and actor.locks.allows(ControlLocks.ALL), "Null binding during fade cancels migration and releases transition lock")
	world.bind_player(actor)
	await _visit_start(world)
	var bunker := world.bunker_host.bunker
	var exit := bunker.get_node("Exit/Interaction") as BunkerExit
	exit.interact(actor)
	_check(not world.bunker_host.transitioning, "Direct exit API rejects an out-of-reach actor")
	actor.queue_free()
	await _frames(8)
	_check(not world.world_state.in_bunker and world.bunker_host.bunker == null and world.player == null and world.entities.can_process(), "Released resident clears visit and restores surface without a stale actor")
	TimeSystem.set_physics_process(true)

func _airdrop_source() -> void:
	_check(AirdropTable.DropGroup == EXPECTED_DROP_GROUPS, "All eight named delivery groups retain their independent values")
	var table: AirdropTable = load("res://loot/airdrop_table.tres")
	_check(table.validation_errors().is_empty(), "Every airdrop project item and difficulty threshold is valid")
	var source := FileAccess.get_file_as_string(LootSourceData.ORIGINAL_EVENTS)
	var section := source.substr(source.find("GROUP: Airdrop "))
	var expression := RegEx.new()
	expression.compile('CallFunction\\("%s", System:exp.choose\\(([^)]+)\\)' % ORIGINAL_ITEM_DROP_FUNCTION)
	var choices := expression.search_all(section)
	var mapping := LootSourceData.read_mapping()
	var pools := [table.food, table.supplies, table.equipment, table.rare_equipment]
	_check(choices.size() >= 12, "All three ordinary difficulty branches are present in source")
	for difficulty in 3:
		for tier in 4:
			var expected := PackedInt32Array()
			for token in choices[difficulty * 4 + tier].get_string(1).split(","):
				expected.append(mapping.project_id(token.strip_edges().to_int()))
			_check(expected == pools[tier].weighted_item_ids and expected.size() == AIRDROP_TIER_COUNTS[tier], "Every ordinary airdrop weighted choice matches the independently read source")
	var thresholds := RegEx.new()
	thresholds.compile('floor\\(System:exp.random\\((\\d+)\\)\\), <, (\\d+)')
	var source_thresholds := thresholds.search_all(section)
	for difficulty in 3:
		_check(source_thresholds[difficulty * 2].get_string(1).to_int() == AirdropTable.SUPPLIES_BRANCHES \
			and source_thresholds[difficulty * 2].get_string(2).to_int() == table.supplies_thresholds[difficulty], "Supplies threshold and integer branch count match source")
		_check(source_thresholds[difficulty * 2 + 1].get_string(1).to_int() == AirdropTable.EQUIPMENT_BRANCHES \
			and source_thresholds[difficulty * 2 + 1].get_string(2).to_int() == table.equipment_thresholds[difficulty], "Equipment threshold and integer branch count match source")
	var random := RandomNumberGenerator.new()
	random.seed = 42
	var state := random.state
	_check(table.roll_selection(-1, random).is_empty() and table.roll_selection(3, random).is_empty() \
		and table.roll_selection(0, null).is_empty() and random.state == state, "Invalid roll requests preserve random state")

func _airdrop_distribution(difficulty: int) -> void:
	var table: AirdropTable = load("res://loot/airdrop_table.tres")
	var pools := _ordinary_drop_choices(difficulty)
	if pools.size() != 4:
		return
	var mid := float([40, 39, 38][difficulty]) / 50.0
	var high := float([10, 9, 8][difficulty]) / 11.0
	var probabilities := [0.5, 0.5 * mid, 0.5 * (1.0 - mid) * high, 0.5 * (1.0 - mid) * (1.0 - high)]
	var random := RandomNumberGenerator.new()
	random.seed = hash(["airdrop_distribution", difficulty])
	var reference := RandomNumberGenerator.new()
	reference.seed = random.seed
	var counts := PackedInt32Array([0, 0, 0, 0])
	var items: Dictionary[int, int] = {}
	for sample in AIRDROP_SAMPLES:
		var result := table.roll_selection(difficulty, random)
		var expected_tier := 0
		if reference.randi_range(0, 1) != 0:
			expected_tier = 1
			if reference.randi_range(0, 49) >= [40, 39, 38][difficulty]:
				expected_tier = 2
				if reference.randi_range(0, 10) >= [10, 9, 8][difficulty]:
					expected_tier = 3
		var expected_item: int = pools[expected_tier][reference.randi_range(0, pools[expected_tier].size() - 1)]
		var tier: int = result.tier
		counts[tier] += 1
		items[result.project_item_id] = items.get(result.project_item_id, 0) + 1
		if tier != expected_tier or result.project_item_id != expected_item \
				or result.full_durability != (expected_tier >= 2) or random.state != reference.state:
			_check(false, "Every selection and random draw agrees with the independently read ordinary rules")
	for tier in 4:
		_distribution_check(counts[tier], probabilities[tier], "Airdrop tier")
		var weights: Dictionary[int, int] = {}
		for project_item_id in pools[tier]:
			weights[project_item_id] = weights.get(project_item_id, 0) + 1
		for project_item_id in weights:
			_distribution_check(items.get(project_item_id, 0), probabilities[tier] * weights[project_item_id] / pools[tier].size(), "Airdrop weighted item " + ItemCreator.get_resource(project_item_id).item_name)
	print("AIRDROP_DISTRIBUTION difficulty=%d samples=%d tiers=%s" % [difficulty, AIRDROP_SAMPLES, counts])

func _ordinary_drop_choices(difficulty: int) -> Array[PackedInt32Array]:
	var source := FileAccess.get_file_as_string(LootSourceData.ORIGINAL_EVENTS)
	var section := source.substr(source.find("GROUP: Airdrop "))
	var expression := RegEx.new()
	expression.compile('CallFunction\\("%s", System:exp.choose\\(([^)]+)\\)' % ORIGINAL_ITEM_DROP_FUNCTION)
	var choices := expression.search_all(section)
	_check(choices.size() >= 12, "Independent ordinary delivery branches are available")
	var result: Array[PackedInt32Array] = []
	if choices.size() < 12:
		return result
	var mapping := LootSourceData.read_mapping()
	for tier in 4:
		var ids := PackedInt32Array()
		for token in choices[difficulty * 4 + tier].get_string(1).split(","):
			ids.append(mapping.project_id(token.strip_edges().to_int()))
		result.append(ids)
	return result

func _distribution_check(count: int, probability: float, label: String) -> void:
	var expected := AIRDROP_SAMPLES * probability
	var sigma := sqrt(AIRDROP_SAMPLES * probability * (1.0 - probability))
	_check(absf(count - expected) <= 4.0 * sigma, "%s count=%d expected=%.2f tolerance=%.2f" % [label, count, expected, 4.0 * sigma])

func _airdrop_fixture(injected: LootService = null) -> void:
	_drop_entities = Node2D.new()
	_drop_entities.name = &"SurfaceEntities"
	_host.add_child(_drop_entities)
	_drop_actor = _new_player(_drop_entities, Vector2(2000, 0))
	_drop_service = injected if injected != null else LootService.new()
	_host.add_child(_drop_service)
	_drop_service.bind_world(_host, _drop_entities, [_drop_actor], 42)
	_drop_system = AirdropSystem.new()
	_host.add_child(_drop_system)
	_drop_system.setup(_drop_service, 42)
	_drop_system.set_physics_process(false)

func _airdrop_contact(group: int) -> void:
	_airdrop_fixture()
	var table: AirdropTable = load("res://loot/airdrop_table.tres")
	if group != AirdropTable.DropGroup.NORMAL:
		_check(_drop_system.drop(Vector2.ZERO, group) == null, "Mode-specific group requires an explicitly registered table")
		table = _defense_bundle_table()
		_check(_drop_system.register_table(group, table), "Mode can register a validated table")
	var crate := _drop_system.drop(Vector2.ZERO, group)
	_check(crate != null and crate.get_node("Sprite").frame == AIRDROP_CRATE_FRAMES[group], "Every crate kind selects its documented visual frame")
	_drop_actor.position = Vector2.ZERO
	await _frames(3)
	_check(not crate.opened and _drop_service.metrics().ground_items == 0 and not crate.try_open(_drop_actor), "Falling crate cannot open on contact")
	_drop_system.tick(2.999)
	_check(not crate.is_landed(), "Descent has not landed before its deadline")
	_drop_system.tick(0.001)
	await _frames(3)
	var expected := 1 if group == AirdropTable.DropGroup.NORMAL else 6
	_check(crate.opened and crate.fading and _drop_service.metrics().ground_items == expected, "Landing on an existing player contact opens the complete registered delivery")
	_check(not crate.try_open(_drop_actor) and _drop_system.active_crates().is_empty(), "Opened crate cannot issue another item or retain an active marker")
	_drop_system.tick(1.0)
	await _frames(3)
	_check(not is_instance_valid(crate) and _drop_system.crates.is_empty(), "Opened crate fades and unregisters")

func _defense_bundle_table() -> AirdropTable:
	var pool := LootPool.new()
	pool.weighted_item_ids = PackedInt32Array(DEFENSE_PROJECT_ITEMS)
	var bundle := LootBundle.new()
	bundle.project_item_ids = PackedInt32Array(DEFENSE_PROJECT_ITEMS)
	pool.bundle_choices.append(bundle)
	var table := AirdropTable.new()
	table.food = pool
	table.supplies = pool
	table.equipment = pool
	table.rare_equipment = pool
	return table

func _airdrop_bundle() -> void:
	_airdrop_fixture()
	var table := _defense_bundle_table()
	_check(_drop_system.register_table(AirdropTable.DropGroup.DEFENSE_SUPPLIES, table), "Complete defense bundle table is accepted")
	var crate := _drop_system.drop(Vector2.ZERO, AirdropTable.DropGroup.DEFENSE_SUPPLIES)
	_drop_system.tick(3.0)
	var inventory := _drop_actor.inventory.data.to_dict()
	_drop_actor.position = Vector2.ZERO
	await _frames(3)
	var actual: Array[int] = []
	for child in _drop_entities.get_children():
		if child is WorldItem:
			actual.append(child.get_item_id())
	actual.sort()
	_check(actual == DEFENSE_PROJECT_ITEMS, "Defense crate delivers two Barbed Wire, two Landmine and two Claymore items: " + str(actual))
	_check(crate.opened and not crate.try_open(_drop_actor), "Complete bundle is delivered once")
	_check(inventory == _drop_actor.inventory.data.to_dict(), "Contact opens the bundle onto the ground without changing inventory")
	print("AIRDROP_BUNDLE expected=%s actual=%s" % [DEFENSE_PROJECT_ITEMS, actual])

func _airdrop_bundle_retry() -> void:
	var interrupted := InterruptedDropService.new()
	_airdrop_fixture(interrupted)
	_check(_drop_system.register_table(AirdropTable.DropGroup.DEFENSE_SUPPLIES, _defense_bundle_table()), "Bundle retry fixture registers its full table")
	var crate := _drop_system.drop(Vector2.ZERO, AirdropTable.DropGroup.DEFENSE_SUPPLIES)
	_drop_system.tick(3.0)
	_drop_actor.position = Vector2.ZERO
	_drop_service.set_players([])
	await _frames(3)
	_drop_service.set_players([_drop_actor])
	var before := _drop_system.to_dict()
	var peak := _drop_service.peak_ground_items
	_check(not crate.try_open(_drop_actor), "A failure on the second member refuses the complete delivery")
	_check(_drop_service.metrics().ground_items == 0 and _drop_service.peak_ground_items == peak \
		and before == _drop_system.to_dict(), "Partial delivery is removed immediately and preserves crate state, RNG and ground metrics")
	interrupted.fail_at = -1
	_check(crate.try_open(_drop_actor), "The same contact can retry the unspent complete bundle")
	_check(_drop_service.metrics().ground_items == 6 and crate.opened, "Retry yields all six members without a leftover partial item")

func _airdrop_overrides() -> void:
	_airdrop_fixture()
	var table := AirdropTable.new()
	var bundle := AirdropBundle.new()
	for values in [
		{"project_item_id": 2, "number": 50}, # Project id: 7.62 mm ammunition.
		{"project_item_id": 187, "durability": 100.0, "loaded": 7}, # Project id: SVD.
		{"project_item_id": 187, "durability": 72.0, "loaded": 0},
	]:
		var delivery := AirdropDelivery.new()
		delivery.project_item_id = values.project_item_id
		delivery.number = values.get("number", -1)
		delivery.durability = values.get("durability", -1.0)
		delivery.loaded = values.get("loaded", -1)
		bundle.deliveries.append(delivery)
	table.delivery_choices.append(bundle)
	_check(_drop_system.register_table(AirdropTable.DropGroup.WEAPONS_AMMO, table), "Mode can register explicit per-member values without ordinary tier pools")
	var random := RandomNumberGenerator.new()
	random.seed = 71
	var records := table.roll_deliveries(2, random)
	_check(records == [{"project_item_id": 2, "number": 50}, {"project_item_id": 187, "durability": 100.0, "loaded": 7}, \
		{"project_item_id": 187, "durability": 72.0, "loaded": 0}], "Complete delivery records retain each quantity, durability and loaded override")
	var crate := _drop_system.drop(Vector2.ZERO, AirdropTable.DropGroup.WEAPONS_AMMO)
	_drop_system.tick(3.0)
	_drop_actor.position = Vector2.ZERO
	await _frames(3)
	var instances: Array[Item] = []
	for child in _drop_entities.get_children():
		if child is WorldItem:
			instances.append(child.instance)
	_check(instances.size() == 3 and crate.opened, "Every explicit delivery becomes a ground item")
	if instances.size() == 3:
		_check(instances[0] is NumberItem and instances[0].number == 50, "Ammunition stack quantity is explicitly fifty")
		_check(instances[1] is RangedWeapon and instances[1].durability == 100.0 and instances[1].get_round_count() == 7, "First SVD is fully durable with seven loaded rounds")
		_check(instances[2] is RangedWeapon and instances[2].durability == 72.0 and instances[2].get_round_count() == 0, "Second SVD keeps its distinct durability and empty magazine")
	for member in bundle.deliveries:
		var saved := member.to_dict()
		member.project_item_id = -1
		_check(not _drop_system.register_table(AirdropTable.DropGroup.MEDICAL, table), "Unknown project delivery id is rejected")
		member.project_item_id = saved.project_item_id
	bundle.deliveries[0].number = 0
	_check(not _drop_system.register_table(AirdropTable.DropGroup.MEDICAL, table), "Zero quantity cannot consume a crate")
	bundle.deliveries[0].number = 50
	bundle.deliveries[1].loaded = 11
	_check(not _drop_system.register_table(AirdropTable.DropGroup.MEDICAL, table), "Loaded override cannot exceed the ten-round SVD magazine")

func _airdrop_first_reclaim() -> void:
	_airdrop_fixture()
	var crate := _drop_system.drop(Vector2.ZERO)
	_drop_system.tick(3.0)
	_drop_system.tick(300.0)
	_check(not crate.fading, "The lifetime event grants eligibility before the next reclaim evaluation")
	_drop_system.tick(1.0 / 60.0)
	_check(crate.fading and not crate.opened, "With no previous eligible crate, the next frame immediately reclaims a distant crate")
	print("AIRDROP_FIRST_RECLAIM age=%.9f fading=%s" % [crate.age, crate.fading])

func _airdrop_shared_reclaim() -> void:
	_airdrop_fixture()
	_drop_actor.position = Vector2(500, 0)
	var first := _drop_system.drop(Vector2.ZERO)
	_drop_system.tick(303.0)
	_drop_system.tick(1.0 / 60.0)
	_check(not first.fading, "The first eligible check is consumed by a crate protected at five hundred pixels")
	var second := _drop_system.drop(Vector2(2000, 0))
	_drop_system.tick(300.0)
	_drop_system.tick(3.0)
	_drop_system.tick(1.0 / 60.0)
	_check(not second.fading, "A later distant crate waits for the shared check instead of starting an independent clock")
	var snapshot := _drop_system.to_dict()
	var remaining: float = 60.0 - (snapshot.elapsed - snapshot.last_reclaim)
	_check(is_equal_approx(remaining, 56.98333333333333), "Shared check remainder follows the independently stepped six hundred three second schedule")
	_check(_drop_system.from_dict(JSON.parse_string(JSON.stringify(snapshot, "", true, true))), "Shared clock and both crate records restore through JSON")
	await _frames(3)
	_check(JSON.stringify(snapshot, "", true, true) == JSON.stringify(_drop_system.to_dict(), "", true, true), "JSON restore retains the complete clock and all crate fields: " + str(_drop_system.to_dict()))
	first = _drop_system.crates[0]
	second = _drop_system.crates[1]
	_drop_actor.position = Vector2(4000, 0)
	_drop_system.tick(remaining - 0.001)
	_check(not first.fading and not second.fading, "Both crates remain until the saved shared remainder expires")
	_drop_system.tick(0.001)
	_check(first.fading and not second.fading, "The shared condition evaluates the first eligible crate in creation order: " + str(_drop_system.to_dict()))
	_drop_system.tick(1.0)
	await _frames(3)
	_drop_system.tick(58.999)
	_check(not second.fading, "The next crate waits for the next shared sixty second check")
	_drop_system.tick(0.001)
	_check(second.fading, "The next eligible crate reclaims after the first leaves the loop")

func _airdrop_complete_state() -> void:
	_airdrop_fixture()
	_check(_drop_system.register_table(AirdropTable.DropGroup.MEDICAL, _defense_bundle_table()), "State fixture registers its mode table before restore")
	var opened := _drop_system.drop(Vector2.ZERO)
	_drop_system.drop(Vector2(1500, 123), AirdropTable.DropGroup.MEDICAL)
	_drop_system.tick(3.0)
	_drop_actor.position = Vector2.ZERO
	await _frames(3)
	_check(opened.opened, "State fixture really opens its first crate through contact")
	_drop_system.tick(0.25)
	var snapshot := _drop_system.to_dict()
	_check(snapshot.crates[0].fade_remaining == 0.75 and snapshot.crates[1].position == [1500.0, 123.0], "Snapshot contains the independently known partial fade and distinct second position")
	_check(_drop_system.from_dict(JSON.parse_string(JSON.stringify(snapshot))), "Mixed opened and active crate records restore")
	await _frames(3)
	_check(JSON.stringify(snapshot) == JSON.stringify(_drop_system.to_dict()), "All identities, groups, positions, ages, compensation, fade flags, random state and shared clock fields survive JSON")
	for key in ["elapsed", "elapsed_error", "last_reclaim"]:
		for bad in ["invalid", -1.0, INF]:
			var before := _drop_system.to_dict()
			var nodes := _drop_system.crates.duplicate()
			var invalid := before.duplicate(true)
			invalid[key] = bad
			_check(not _drop_system.from_dict(invalid) and before == _drop_system.to_dict() and nodes == _drop_system.crates, "Invalid shared clock is rejected before any node replacement: " + key)
	_drop_system.tick(0.749)
	_check(_drop_system.crates.size() == 2, "Restored partial fade remains until its saved three-quarter-second remainder")
	_drop_system.tick(0.001)
	await _frames(3)
	_check(_drop_system.crates.size() == 1 and _drop_service.metrics().ground_items == 1, "Partial fade completes without regenerating opened loot")

func _airdrop_lifetime() -> void:
	_airdrop_fixture()
	var second := _new_player(_drop_entities, Vector2(500, 0))
	var foreign := Node2D.new()
	_host.add_child(foreign)
	var foreign_player := _new_player(foreign, Vector2.ZERO)
	var foreign_service := LootService.new()
	foreign.add_child(foreign_service)
	foreign_service.bind_world(foreign, foreign, [foreign_player], 9)
	var crate := _drop_system.drop(Vector2.ZERO)
	_drop_system.tick(3.0)
	_drop_system.tick(299.999)
	_check(not crate.fading, "Crate remains before the lifetime deadline")
	_drop_system.tick(0.001)
	_check(not crate.fading, "Lifetime only makes crate eligible for the next reclaim check")
	_drop_system.tick(60.0)
	_check(not crate.fading, "Any same-world player at exactly reclaim distance protects crate, including an unbound player")
	second.position.x = 500.01
	_drop_system.tick(59.999)
	_check(not crate.fading, "Far players do not remove crate between reclaim checks")
	_drop_system.tick(0.001)
	_check(crate.fading and not crate.opened and _drop_service.metrics().ground_items == 0, "All players beyond reclaim distance allow expiry; foreign world does not protect it")
	_drop_system.tick(1.0)
	await _frames(3)
	_check(not is_instance_valid(crate), "Expired crate fades and is released")
	var huge := _drop_system.drop(Vector2(1000, 2000))
	_drop_system.tick(400.0)
	await _frames(3)
	_check(not is_instance_valid(huge), "Large step includes descent, reclaim deadline and fade")

func _airdrop_guards() -> void:
	_airdrop_fixture()
	var crate := _drop_system.drop(Vector2.ZERO)
	_drop_actor.position = Vector2.ZERO
	_drop_actor.process_mode = Node.PROCESS_MODE_DISABLED
	_drop_system.tick(3.0)
	await _frames(3)
	var state := _drop_system.rng.state
	_check(not crate.try_open(_drop_actor) and _drop_system.rng.state == state, "Disabled player cannot spend a crate roll")
	_drop_actor.process_mode = Node.PROCESS_MODE_INHERIT
	_drop_service.set_players([])
	_check(not crate.try_open(_drop_actor), "Null binding prevents contact opening")
	_drop_service.set_players([_drop_actor])
	_drop_actor.status.health = 0.0
	_check(not crate.try_open(_drop_actor), "Dead player cannot open a crate")
	_drop_actor.status.health = 100.0
	_drop_entities.process_mode = Node.PROCESS_MODE_DISABLED
	_drop_system.tick(500.0)
	_check(crate.age == 3.0 and not crate.try_open(_drop_actor) \
		and _drop_system.drop(Vector2.ZERO) == null, "Disabled surface pauses clock and rejects drops and openings")
	_drop_entities.process_mode = Node.PROCESS_MODE_INHERIT
	await _frames(3)
	_check(crate.opened and _drop_service.metrics().ground_items == 1, "Rebinding and resumed surface permit contact once")

func _airdrop_state() -> void:
	_airdrop_fixture()
	var crate := _drop_system.drop(Vector2.ZERO)
	_drop_system.tick(1.5)
	var record := _drop_system.to_dict()
	var identity := crate.crate_id
	var original_group := crate.group
	_host.remove_child(_drop_entities)
	_drop_system.tick(400.0)
	_check(crate.age == 1.5, "Detached surface preserves descent remainder")
	_host.add_child(_drop_entities)
	await _frames(3)
	_check(_drop_system.crates == [crate], "Surface reentry retains the existing crate without duplication")
	var decoded: Dictionary = JSON.parse_string(JSON.stringify(record))
	_check(AirdropCrate.valid_record(decoded.crates[0]), "JSON crate record validates: " + str(decoded))
	_check(AirdropCrate.valid_integer(decoded.next_id, 1), "JSON next identity validates")
	_check(str(decoded.rng_state.to_int()) == decoded.rng_state, "JSON random state preserves its exact integer string")
	_check(_drop_system.from_dict(decoded), "Airdrop state restores from a JSON round trip")
	await _frames(3)
	var restored := _drop_system.crates[0]
	_check(restored.age == 1.5 and restored.crate_id == identity and restored.group == original_group, "Restored crate retains identity, group and descent time")
	for mutation in ["age", "age_error", "position", "opened", "fade_remaining", "group", "crate_id"]:
		var before := _drop_system.to_dict()
		var invalid := before.duplicate(true)
		invalid.crates[0][mutation] = "invalid"
		_check(not _drop_system.from_dict(invalid) and before == _drop_system.to_dict(), "Invalid crate record is rejected atomically: " + mutation)
	var overflow := _drop_system.to_dict()
	overflow.rng_state = "9223372036854775808"
	_check(not _drop_system.from_dict(overflow), "Overflowed random state is rejected")
	_drop_system.tick(1.5)
	_check(restored.is_landed(), "Restored descent completes at its saved remainder")
	var many_steps := _drop_system.drop(Vector2(100, 0))
	for step in 18000:
		_drop_system.tick(1.0 / 60.0)
	_check(is_equal_approx(many_steps.age, 300.0) and not many_steps.fading, "Fractional clock preserves lifetime boundary without early reclaim")

func _airdrop_condition() -> void:
	_airdrop_fixture()
	var table := AirdropTable.new()
	var weapon_type := load("res://item/res/ranged_weapon/svd.tres") as RangedWeaponResource
	var pool := LootPool.new()
	pool.weighted_item_ids = PackedInt32Array([weapon_type.id])
	table.food = pool
	table.supplies = pool
	table.equipment = pool
	table.rare_equipment = pool
	_check(_drop_system.register_table(AirdropTable.DropGroup.NORMAL, table), "Condition sample table is valid")
	_drop_actor.position = Vector2.ZERO
	_drop_service.set_players([])
	var pending: Array[AirdropCrate] = []
	for sample in 64:
		pending.append(_drop_system.drop(Vector2.ZERO))
	_drop_system.tick(3.0)
	await _frames(3)
	_drop_service.set_players([_drop_actor])
	var empty := 0
	var partly_loaded := 0
	var full_condition := 0
	for candidate in pending:
		var predicted := RandomNumberGenerator.new()
		predicted.state = _drop_system.rng.state
		var selection := table.roll_selection(GameConfig.difficulty, predicted)
		_check(candidate.try_open(_drop_actor), "Each sample opens through the public contact path")
		var item: WorldItem = _drop_entities.get_child(_drop_entities.get_child_count() - 1)
		var weapon := item.instance as RangedWeapon
		_check(weapon != null and weapon.get_round_count() <= weapon_type.mag_size, "Generated weapon has a valid magazine")
		if selection.full_durability:
			full_condition += 1
			_check(weapon.durability == 100.0, "Equipment tiers force full durability")
			empty += int(weapon.get_round_count() == 0)
			partly_loaded += int(weapon.get_round_count() > 0 and weapon.get_round_count() < weapon_type.mag_size)
	_check(full_condition > 0 and empty > 0 and partly_loaded > 0, "Full-durability weapons retain both empty and partly loaded source outcomes")

func _airdrop_rebinding() -> void:
	_airdrop_fixture()
	_drop_actor.position = Vector2.ZERO
	_drop_service.set_players([])
	var second := _new_player(_drop_entities, Vector2.ZERO)
	var crate := _drop_system.drop(Vector2.ZERO)
	_drop_system.tick(3.0)
	await _frames(3)
	_drop_service.set_players([second])
	_check(not crate.try_open(_drop_actor) and crate.try_open(second), "Contact permission follows explicit player rebinding")
	var record := _drop_system.to_dict()
	_check(_drop_system.from_dict(JSON.parse_string(JSON.stringify(record))), "Opened fading crate restores from JSON")
	await _frames(3)
	var restored := _drop_system.crates[0]
	_check(restored.opened and restored.fading and not restored.try_open(second) \
		and _drop_service.metrics().ground_items == 1, "Restoring opened state keeps one prior item and does not reissue it")
	_drop_system.tick(1.0)
	await _frames(3)
	_check(not is_instance_valid(restored) and _drop_system.crates.is_empty(), "Restored fade finishes and unregisters")
	_drop_actor.position = Vector2(1000, 0)
	_drop_service.set_players([_drop_actor])
	var pending := _drop_system.drop(_drop_actor.global_position)
	await _frames(3)
	_drop_system.tick(3.0)
	_drop_actor.queue_free()
	await _frames(3)
	_check(not pending.opened and _drop_service.metrics().ground_items == 1, "Released contact target cannot open through a deferred callback")
	_drop_system.queue_free()
	await _frames(3)
	second.global_position = pending.global_position
	await _frames(3)
	_check(not pending.try_open(second), "Crate safely rejects a released host")

func _minimap_grid(map_seed: int) -> void:
	var world := await _visit_world(1, map_seed)
	var map := world.minimap
	var icons := map.icons
	_check(icons.is_valid() and map.frames.size() == 256, "Full map is drawn immediately without exploration")
	_check(not (map.radio_audio.stream as AudioStreamOggVorbis).loop, "Radio audio is a one-shot copy of the looping source")
	for type in WorldGrid.BlockType.values():
		_check(icons.frame_for(type) == MAP_EXPECTED_FRAMES[type], "Every block type uses the independent semantic frame table")
	for y in WorldGrid.SIZE_IN_BLOCKS:
		for x in WorldGrid.SIZE_IN_BLOCKS:
			var block := Vector2i(x, y)
			var template := world.ground.locations_root.get_node("Block_%d_%d" % [x, y]) as LocationTemplate
			var expected: int = MAP_EXPECTED_FRAMES[world.ground.grid.get_block(block)]
			if template.scene_file_path.ends_with("/secret_23.tscn"):
				expected = 14
			_check(map.frames[y * 16 + x] == expected, "Every cell matches independently generated expected frames at " + str(block))
	var regions := {0: Vector2(1, 1), 1: Vector2(1, 67), 2: Vector2(45, 45), 3: Vector2(67, 67),
		4: Vector2(45, 1), 5: Vector2(45, 23), 6: Vector2(67, 1), 7: Vector2(23, 1),
		8: Vector2(89, 1), 9: Vector2(1, 23), 10: Vector2(89, 45), 11: Vector2(67, 45),
		12: Vector2(23, 67), 13: Vector2(45, 67), 14: Vector2(1, 1), 16: Vector2(23, 45),
		17: Vector2(1, 45), 26: Vector2(67, 23), 27: Vector2(23, 23)}
	for frame in regions:
		_check(icons.region(frame) == Rect2(regions[frame], Vector2(20, 20)), "Reordered atlas uses the independently recorded rectangle for frame " + str(frame))
	for path in ["secret_23", "secret_43", "secret_24", "secret_49"]:
		var template: LocationTemplate = load("res://environment/location_template/secret/%s.tscn" % path).instantiate()
		_check(icons.frame_for(WorldGrid.BlockType.SECRET, template.minimap_icon) == (14 if path == "secret_23" else 0), "Shelter and castle keep their separate configured semantic frames")
		template.free()
	for point in [Vector2.ZERO, Vector2(16320, 0), Vector2(0, 16320), Vector2(16320, 16320), Vector2(8160, 8160)]:
		world.player.global_position = world.ground.to_global(point)
		map.refresh_markers()
		_check(world.minimap_state.map_position(world.player.global_position) == point / 51.0, "Map coordinates include the surface origin at corners and center")
		_check(map.player_marker.position == point / 51.0 - Vector2(10, 10), "Player marker uses its authored hotspot")
	var expected_frames := map.frames.duplicate()
	world.player.global_position = world.ground.to_global(Vector2(8160, 8160))
	map.toggle()
	_check(map.is_open and not world.player.locks.allows(ControlLocks.MOVE | ControlLocks.COMBAT), "Map visibility blocks player movement and combat")
	map.close()
	_check(world.player.locks.allows(ControlLocks.ALL) and expected_frames == map.frames, "Closing map releases its own lock without changing map data")
	print("MINIMAP_GRID seed=%d CELLS=%d" % [map_seed, map.frames.size()])

func _map_marker_count(state: MinimapState, kind: StringName) -> int:
	var count := 0
	for entry in state.marker_snapshot():
		count += int(entry.kind == kind)
	return count

func _minimap_markers() -> void:
	var world := await _visit_world(1)
	var state := world.minimap_state
	var map := world.minimap
	_check(state.marker_snapshot().is_empty(), "Undiscovered entrances and wrecks are initially hidden")
	var entrance := _visit_entrance(world)
	world.player.global_position = entrance.global_position
	await _frames(4)
	_check(_map_marker_count(state, &"BUNKER") == 1, "Contact discovers the entrance for map display")
	world.bunker_host.dialog.cancel()
	var tent: Tent = load("res://deploy/tent.tscn").instantiate()
	tent.position = Vector2(1600, 1500)
	world.entities.add_child(tent)
	tent.set_physics_process(false)
	var storage := Node2D.new()
	storage.position = Vector2(2000, 2100)
	world.entities.add_child(storage)
	_check(state.register_storage(&"cache", storage), "Storage owner can explicitly register a hidden location")
	_check(not state.register_storage(&"cache", storage), "Storage identities are unique")
	_check(_map_marker_count(state, &"TENT") == 1 and _map_marker_count(state, &"HIDDEN_STORAGE") == 1, "Tent and hidden storage markers use their own kinds")
	state.set_storage_hidden(&"cache", false)
	_check(_map_marker_count(state, &"HIDDEN_STORAGE") == 0, "Visible storage has no hidden-storage marker")
	state.set_storage_hidden(&"cache", true)
	for record in world.ground.grid.feature_snapshot():
		if world.ground.grid.get_feature(record.block) in [WorldGrid.Feature.HELI_WRECK, WorldGrid.Feature.HAMMER_WRECK]:
			var site := state._site_at(record.block)
			world.player.global_position = site.global_position
			state.scan(world.player)
	_check(_map_marker_count(state, &"HELI_WRECK") == 2 and _map_marker_count(state, &"HAMMER_WRECK") == 3, "Both wreck kinds appear only after radio discovery")
	var table: AirdropTable = load("res://loot/airdrop_table.tres")
	world.airdrop_system.set_physics_process(false)
	for group in AirdropTable.DropGroup.values():
		if group != AirdropTable.DropGroup.NORMAL:
			world.airdrop_system.register_table(group, table)
		world.airdrop_system.drop(Vector2(3000 + group * 20, 3100), group)
	_check(_map_marker_count(state, &"AIRDROP") == AirdropTable.DropGroup.size(), "Every falling crate group has one active map marker")
	map.refresh_markers()
	var node_count := map.markers.size()
	var marker_ids := {}
	for id in map.markers:
		marker_ids[id] = map.markers[id].get_instance_id()
	for step in 4:
		map.refresh_markers()
	_check(map.markers.size() == node_count and map.marker_root.get_child_count() == node_count, "Repeated map refresh reuses marker nodes")
	for entry in state.marker_snapshot():
		var marker: TextureRect = map.markers[entry.id]
		_check(marker.get_instance_id() == marker_ids[entry.id], "Every stable marker identity keeps the same display node")
		_check_map_marker_art(entry.kind, marker.texture)
		_check(marker.position == entry.position - MAP_MARKER_ART[entry.kind][2], "Every marker uses its independently recorded hotspot")
	_check(map.player_marker.texture.resource_path == "res://asset/images/minimap/minimap_player-sheet0.png", "Player marker uses its configured texture")
	map.toggle()
	var original_player_marker := map.player_marker.position
	world.player.global_position += Vector2(510, 255)
	tent.position += Vector2(510, 255)
	await _frames(9)
	_check(map.player_marker.position == (world.player.global_position - world.ground.global_position) / 51.0 - Vector2(10, 10) and map.player_marker.position != original_player_marker, "Open map updates the moved player through its real tenth-second process clock")
	for entry in state.marker_snapshot():
		if entry.kind == &"TENT":
			_check(map.markers[entry.id].position == (tent.global_position - world.ground.global_position) / 51.0 - Vector2(6, 8), "Open map updates a moving deployed marker without a manual refresh")
	map.close()
	world.airdrop_system.tick(3.0)
	var crate := world.airdrop_system.active_crates()[0]
	var opened_marker_id := "airdrop_%d" % crate.crate_id
	var remaining_marker_ids := map.markers.keys()
	world.player.global_position = crate.global_position
	await _frames(4)
	_check(crate.opened and _map_marker_count(state, &"AIRDROP") == AirdropTable.DropGroup.size() - 1, "Opening a crate removes only its active map marker")
	_check(not map.markers.has(opened_marker_id), "Opened crate removes its specific display identity")
	for id in remaining_marker_ids:
		if id != opened_marker_id:
			_check(map.markers.has(id) and map.markers[id].get_instance_id() == marker_ids[id], "Opening one crate preserves every unrelated marker node")
	tent.structure_health.take_damage(DamageInfo.new(10000, DamageInfo.Source.BULLET, world.player))
	_check(_map_marker_count(state, &"TENT") == 0, "Destroyed tent no longer has a deployed marker")
	storage.queue_free()
	_check(_map_marker_count(state, &"HIDDEN_STORAGE") == 0, "Queued storage removal cannot retain a stale marker")
	map.refresh_markers()
	_check(map.markers.size() == state.marker_snapshot().size(), "Marker nodes match the current snapshot after removals")
	var other := Node2D.new()
	_host.add_child(other)
	_check(not state.register_storage(&"foreign", other), "Foreign-world storage is rejected")

func _check_map_marker_art(kind: StringName, texture: Texture2D) -> void:
	var atlas := texture as AtlasTexture
	var expected: Array = MAP_MARKER_ART[kind]
	_check(atlas != null and atlas.atlas.resource_path == "res://asset/images/minimap/" + expected[0] and atlas.region == expected[1], "Each marker kind uses its independently recorded sheet and region")

func _radio_option(actor: Player, radio: Item) -> ItemActions.ItemAction:
	for option in actor.inventory.item_actions.create_options(radio):
		if option.name == &"Scan":
			return option
	return null

func _minimap_radio() -> void:
	var world := await _visit_world(1)
	var actor := world.player
	var state := world.minimap_state
	var radio := RadioScanProvider.RADIO.create_instance() as DurabilityItem
	(actor.inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear).slots[0] = radio
	var heli_block := world.ground.grid.blocks_with_feature(WorldGrid.Feature.HELI_WRECK)[0]
	var heli := state._site_at(heli_block)
	actor.global_position = heli.global_position + Vector2(5000.001, 0)
	_radio_option(actor, radio).action.call()
	_check(radio.durability == 90.0 and not state._scanned.has(heli_block), "Scan costs ten even without a signal and excludes just-outside radius")
	actor.global_position = heli.global_position + Vector2(5000, 0)
	_radio_option(actor, radio).action.call()
	_check(radio.durability == 80.0 and state._scanned.has(heli_block), "Exact scan-radius boundary includes the helicopter signal")
	var snapshot := state.to_dict()
	_radio_option(actor, radio).action.call()
	_check(radio.durability == 70.0 and state.to_dict() == snapshot, "Repeated scans consume battery without duplicate discoveries")
	radio.durability = 4.0
	_radio_option(actor, radio).action.call()
	_check(radio.durability == 0.0, "Any positive battery charge permits a final scan")
	_radio_option(actor, radio).action.call()
	_check(radio.durability == 0.0 and state.to_dict() == snapshot, "Empty radio reports failure without creating discoveries")
	_check(state.from_dict(JSON.parse_string(JSON.stringify(snapshot))), "Radio discoveries support JSON numeric round trip")
	var malformed := snapshot.duplicate(true)
	malformed.scanned_wrecks.append(malformed.scanned_wrecks[0].duplicate(true))
	_check(not state.from_dict(malformed) and state.to_dict() == snapshot, "Duplicate identities are rejected atomically")
	malformed = snapshot.duplicate(true)
	malformed.scanned_wrecks[0].block[0] = 0.5
	_check(not state.from_dict(malformed) and state.to_dict() == snapshot, "Fractional coordinates are rejected atomically")
	_check(not state.from_dict({"scanned_wrecks": [{"block": [0, 0], "feature": "BUNKER_ENTRANCE"}]}) and state.to_dict() == snapshot, "Non-wreck features cannot enter radio persistence")
	var stale := _radio_option(actor, radio)
	radio.durability = 40.0
	(actor.inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear).slots[0] = null
	stale.action.call()
	_check(radio.durability == 40.0, "Stale menu cannot use a detached radio")
	_check(_radio_option(actor, radio) == null, "Unowned radio outside the accessible ground cannot be queried")
	(actor.inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear).slots[0] = radio
	actor.set_input_enabled(false)
	_check(_radio_option(actor, radio) == null and state.scan(actor) == -1, "Disabled actor cannot scan through menu or public API")
	actor.set_input_enabled(true)
	world.world_state.enter(1, actor.global_position, NodePath())
	world.minimap.refresh_markers()
	_check(not world.minimap.player_marker.visible and _radio_option(actor, radio) == null and state.scan(actor) == -1, "Bunker environment hides player marker and rejects radio scanning")
	world.world_state.leave()
	_check(world.minimap.player_marker.visible, "Leaving bunker restores the surface player marker")
	world.bind_player(null)
	_check(state.scan(actor) == -1 and _radio_option(actor, radio) == null, "Null world binding rejects old actor scanning")
	world.bind_player(actor)
	actor.set_physics_process(false)
	_check(state.to_dict() == snapshot and _radio_option(actor, radio) != null, "Rebinding retains discoveries and reinstalls the provider")
	_check(RadioScanProvider.RADIO.wear_per_use == 20.0, "Radio scan does not rewrite the existing item resource")
	var scan_events: Array[Dictionary] = []
	var messages: Array[Dictionary] = []
	state.scan_finished.connect(func(scanner: Player, count: int) -> void: scan_events.append({"actor": scanner, "count": count}))
	actor.message_requested.connect(func(text: String, tone: StringName) -> void: messages.append({"text": text, "tone": tone}))
	for feature in [WorldGrid.Feature.HELI_WRECK, WorldGrid.Feature.HAMMER_WRECK]:
		var wreck := state._site_at(world.ground.grid.blocks_with_feature(feature)[0])
		for distance in [4999.999, 5000.0, 5000.001]:
			actor.global_position = wreck.global_position + Vector2(distance, 0)
			for battery in [100.0, 4.0, 0.0]:
				_check(state.from_dict({"scanned_wrecks": []}), "Radio boundary fixture clears only prior discoveries")
				scan_events.clear()
				messages.clear()
				radio.durability = battery
				var expected_count := 0
				var expected_blocks: Array[Vector2i] = []
				for site in world.event_sites:
					if site.scene_file_path in ["res://environment/objects/heli_crash.tscn", "res://environment/objects/hammer_crash_h.tscn", "res://environment/objects/hammer_crash_v.tscn"] and site.global_position.distance_to(actor.global_position) <= 5000.0:
						expected_count += 1
						expected_blocks.append(Vector2i(int(site.get_parent().name.get_slice("_", 1)), int(site.get_parent().name.get_slice("_", 2))))
				_radio_option(actor, radio).action.call()
				_check(radio.durability == maxf(0.0, battery - 10.0), "Each wreck boundary uses the independently fixed ten-point battery cost")
				_check(messages.size() == 1, "Every radio use reports exactly one result to its owner")
				if battery > 0.0:
					_check(scan_events == [{"actor": actor, "count": expected_count}], "Radio callback identifies the owner and every inclusive-radius signal")
					_check(messages[0].text == tr("Wreck locations added to the map.") if expected_count > 0 else messages[0].text == tr("No signals nearby."), "Radio reports the independently derived signal result")
					_check(state._scanned.size() == expected_blocks.size(), "Both wreck kinds discover the complete independent radius set")
					for block in expected_blocks:
						_check(state._scanned.has(block), "Every wreck within the scan radius has its own discovery identity")
				else:
					_check(scan_events.is_empty() and state.to_dict() == {"scanned_wrecks": []} and messages[0] == {"text": tr("The radio battery is empty."), "tone": &"failure"}, "Empty radio reports failure without invoking scan or adding markers")
				var full_record := state.to_dict()
				_check(state.from_dict(JSON.parse_string(JSON.stringify(full_record))) and state.to_dict() == full_record, "Every complete discovery set survives its JSON round trip")

func _minimap_lifecycle() -> void:
	var world := await _visit_world(1)
	var map := world.minimap
	var first := world.player
	var radio := RadioScanProvider.RADIO.create_instance() as DurabilityItem
	(first.inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear).slots[0] = radio
	var old_option := _radio_option(first, radio)
	var event := InputEventAction.new()
	event.action = &"toggle_map"
	event.pressed = true
	map._input(event)
	_check(map.is_open, "Map opens via its registered input action")
	var snapshot := map.frames.duplicate()
	var parent := world.get_parent()
	parent.remove_child(world)
	_check(first.locks.allows(ControlLocks.ALL) and not map.is_open, "World leaves tree without retaining a map lock")
	old_option.action.call()
	_check(radio.durability == 100.0, "Old radio menu is inert while world is outside the tree")
	parent.add_child(world)
	await _frames(4)
	_check(map.is_open and not first.locks.allows(ControlLocks.MOVE) and map.frames == snapshot, "World reentry restores visible map lock and keeps grid data")
	map.close()
	var second := _new_player(world.entities, first.position + Vector2(50, 0))
	world.bind_player(second)
	second.set_physics_process(false)
	old_option.action.call()
	_check(radio.durability == 100.0 and first.locks.allows(ControlLocks.ALL), "Replacing explicit player releases old locks and invalidates old radio actions")
	_check(world.minimap_state.scan(first) == -1, "Unbound second-player instance cannot control this map")
	map._input(event)
	_check(map.is_open and not second.locks.allows(ControlLocks.MOVE) and first.locks.allows(ControlLocks.ALL), "Map locks only the explicitly bound replacement player")
	world.bind_player(null)
	_check(not map.is_open and not map.visible and map.markers.size() == world.minimap_state.marker_snapshot().size() and second.locks.allows(ControlLocks.ALL), "Null binding closes map and releases its player lock")
	world.bind_player(second)
	second.set_physics_process(false)
	map.setup(null, null)
	_check(map.frames.is_empty() and map.markers.is_empty() and not map.player_marker.visible, "Clearing map state clears every display binding")
	map.setup(world.minimap_state, second)
	var other := await _visit_world(1, 2)
	_check(other.minimap.player != second and other.minimap_state.scan(second) == -1, "Separate world has its own actor and rejects foreign radio scans")
	map._input(event)
	_check(map.is_open and not other.minimap.is_open and other.player.locks.allows(ControlLocks.ALL), "Explicit map input leaves the other world's visibility and controls untouched")
	map.close()
	second.status.health = 0.0
	map._input(event)
	_check(not map.is_open and world.minimap_state.scan(second) == -1, "Dead player cannot reopen map or scan")
	var last := _new_player(world.entities, first.position + Vector2(20, 0))
	var last_radio := RadioScanProvider.RADIO.create_instance() as DurabilityItem
	(last.inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear).slots[0] = last_radio
	world.bind_player(last)
	last.set_physics_process(false)
	var last_option := _radio_option(last, last_radio)
	map.toggle()
	last.queue_free()
	await _frames(3)
	last_option.action.call()
	_check(not map.is_open and map.player == null and last_radio.durability == 100.0, "Released bound player closes map and invalidates captured radio action")
	world.bind_player(first)
	first.set_physics_process(false)
	_check(map.player == first and _radio_option(first, radio) != null, "Live player can be rebound after releasing the previous actor")
