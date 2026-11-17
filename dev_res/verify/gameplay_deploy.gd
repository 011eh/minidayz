extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const STRUCTURES := {
	"barricade_h": "res://environment/objects/barricade_h.tscn",
	"barricade_v": "res://environment/objects/barricade_v.tscn",
	"fence_h": "res://deploy/fence_h.tscn",
	"fence_v": "res://deploy/fence_v.tscn",
}
const CREATURE_CONTACT_DAMAGE := {
	"zed_normal": 2.0, "zed_fast": 2.0, "zed_army": 3.0, "wolf": 2.0,
	"zed_tank": 10.0, "zed_buried": 0.0, "zed_shooter": 0.0,
	"zed_shooter_puncher": 0.0, "zed_screamer": 0.0, "deer": 0.0,
	"rabbit": 0.0, "crow": 0.0,
}

var _cases: Array[Dictionary] = []
var _host: Node2D
var _case_failed := false
var _case_name := ""

class WorldObstacle:
	extends StaticBody2D
	var hit_count := 0
	func take_damage(_info: DamageInfo) -> void:
		hit_count += 1

class TrapNpc:
	extends CharacterBody2D
	var infos: Array[DamageInfo] = []
	var health := 10000.0
	var susceptible := true
	func bear_trap_damage() -> float:
		return 200.0 if susceptible else 0.0
	func take_damage(info: DamageInfo) -> void:
		infos.append(info)
		health -= info.amount

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	_register()
	var count := 0
	var failed := 0
	for entry in _cases:
		if args.has("--case") and not args["--case"] in entry.name:
			continue
		count += 1
		_case_name = entry.name
		_case_failed = false
		_host = Node2D.new()
		add_child(_host)
		await entry.callback.call()
		if is_instance_valid(_host):
			_host.queue_free()
		await _frames(3)
		for event in engine_log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "ENGINE " + event.message)
		failed += int(_case_failed)
		print("CASE=%s RESULT=%s" % [_case_name, "FAIL" if _case_failed else "PASS"])
	return {"cases": count, "failed": failed + int(count == 0)}

func _register() -> void:
	var contracts := preload("res://dev_res/verify/gameplay_deployment_contracts.gd").new()
	add_child(contracts)
	contracts.register(self)
	var projectile_contracts := preload("res://dev_res/verify/gameplay_projectile_contracts.gd").new()
	add_child(projectile_contracts)
	projectile_contracts.register(self)
	_register_planting()
	_register_campfires()
	_register_tents()
	_register_traps()
	_register_barbed_wire()
	for variant in range(2):
		for reverse in [false, true]:
			for outcome in ["complete", "cancel", "hit"]:
				_add("fence_build_%s_%s_%s" % [variant, reverse, outcome], _fence_build.bind(variant, reverse, outcome))
		for distance in [99.0, 100.0, 101.0]:
			_add("placement_distance_%s_%s" % [variant, distance], _placement_distance.bind(variant, distance))
		for blocker in ["world", "player", "warm", "inactive_heat", "custom_heat", "sensor", "own_body"]:
			_add("placement_overlap_%s_%s" % [variant, blocker], _placement_overlap.bind(variant, blocker))
		for condition in ["changed_material", "replaced_data", "actor_parent", "foreign_entities", "queued_entities", "late_obstacle", "other_lock", "surface_rebound", "catalog_changed"]:
			_add("deployment_source_%s_%s" % [variant, condition], _deployment_source.bind(variant, condition))
	_add("deployment_pair_menu_stale_context_and_foreign_player", _deployment_menu_scope)
	_add("deployment_preview_cancel_preserves_other_locks", _deployment_cancel_locks)
	_add("deployment_world_published_before_inventory_notifications", _deployment_publication)
	_add("deployment_preview_clamping_rotation_and_colors", _deployment_preview)
	_add("deployment_ui_close_reopen_and_rebind", _deployment_ui)
	_add("deployment_surface_and_restriction_queries", _deployment_queries)
	for surface in ["grass", "sand", "water", "missing", "footprint_crosses_edge"]:
		_add("deployment_ground_surface_" + surface, _deployment_ground.bind(surface))
	for variant in range(2):
		for heat in [0.0, 4.0]:
			_add("placement_building_%s_heat_%s" % [variant, heat], _placement_building.bind(variant, heat))
	for key in STRUCTURES:
		_add("structure_health_%s" % key, _structure_health.bind(STRUCTURES[key]))
		_add("structure_destruction_%s" % key, _structure_destruction.bind(STRUCTURES[key]))
		_add("structure_source_scope_%s" % key, _structure_source_scope.bind(STRUCTURES[key]))
		for player_shooter in [false, true]:
			_add("structure_bullet_%s_%s" % [key, "player" if player_shooter else "creature"],
				_structure_bullet.bind(STRUCTURES[key], player_shooter))
		for creature_id in CREATURE_CONTACT_DAMAGE:
			_add("structure_contact_%s_%s" % [key, creature_id],
				_structure_contact.bind(STRUCTURES[key], creature_id, CREATURE_CONTACT_DAMAGE[creature_id]))
		_add("structure_charge_%s" % key, _structure_charge.bind(STRUCTURES[key]))
	_add("structure_world_obstacle_stops_without_damage", _world_obstacle)
	_add("structure_health_restore_before_tree_and_reentry", _health_restore)
	_add("structure_queued_ancestor_rejects_damage", _queued_ancestor)

func _add(name: String, callback: Callable) -> void:
	_cases.append({"name": "deploy/" + name, "callback": callback})

func _register_barbed_wire() -> void:
	for variant in range(2):
		for outcome in ["complete", "cancel_preview", "cancel_build", "hit"]:
			_add("barbed_wire_deploy_%s_%s" % [variant, outcome], _wire_deploy.bind(variant, outcome))
		for condition in ["changed_item", "replaced_data", "actor_parent", "foreign_entities", "late_obstacle", "other_lock"]:
			_add("barbed_wire_source_%s_%s" % [variant, condition], _wire_source.bind(variant, condition))
		for blocker in ["world", "player", "warm", "water", "edge", "restricted"]:
			_add("barbed_wire_placement_%s_%s" % [variant, blocker], _wire_placement.bind(variant, blocker))
		for id in CREATURE_CONTACT_DAMAGE:
			_add("barbed_wire_contact_%s_%s" % [variant, id], _wire_creature.bind(variant, id))
		_add("barbed_wire_player_contact_%s" % variant, _wire_player.bind(variant))
		_add("barbed_wire_geometry_and_frames_%s" % variant, _wire_geometry.bind(variant))
		_add("barbed_wire_restore_and_last_contact_%s" % variant, _wire_restore.bind(variant))
		_add("barbed_wire_contact_scope_%s" % variant, _wire_scope.bind(variant))
	_add("barbed_wire_two_sources_and_current_player_speed", _wire_speed_sources)
	_add("barbed_wire_two_players_and_world_rebinding", _wire_two_players)
	_add("barbed_wire_creature_movement_and_charge_speed", _wire_movement)
	_add("barbed_wire_completion_publication_and_reentry", _wire_publication)
	_add("barbed_wire_actual_runner_and_energy_drink", _wire_progression)
	_add("barbed_wire_two_players_same_contact_area", _wire_shared_contact)
	_add("barbed_wire_contact_notification_reentry", _wire_contact_reentry)
	_add("barbed_wire_player_movement_steps_duration", _wire_player_step)

func _wire(variant: int, at := Vector2(100, 0), health := 50.0) -> BarbedWire:
	var wire := load("res://deploy/barbed_wire_%s.tscn" % ("h" if variant == 0 else "v")).instantiate() as BarbedWire
	_check(wire.from_dict({"health": {"health": health}}), "restore contact durability before tree entry")
	wire.position = at
	_host.add_child(wire)
	return wire

func _wire_item(actor: Player) -> NumberItem:
	return _trap_item(actor, &"barbed_wire")

func _wire_deploy(variant: int, outcome: String) -> void:
	var actor := _deployment_player()
	var item := _wire_item(actor)
	var controller := actor.deploy_controller as DeployController
	var built: Array[Node2D] = []
	controller.deployed.connect(func(node): built.append(node))
	var choice := _menu_choice(actor, item, &"Deploy")
	_check(choice != null, "Barbed Wire offers a deployment action")
	if choice == null: return
	choice.action.call()
	if variant == 1: _check(controller.rotate(), "rotate to vertical wire")
	controller.set_preview_position(Vector2(75, 0))
	_check(item.number == 2 and controller.variant_index == variant, "preview retains both wire kits and selected orientation")
	if outcome == "cancel_preview": controller.cancel()
	else:
		_check(controller.confirm() and actor.status.to_dict().action.duration == 3.0, "wire starts a three second action")
		actor.status.tick(2.9)
		_check(built.is_empty() and item.number == 2, "no wire or cost before completion")
		if outcome == "cancel_build": actor.cancel_current_action()
		elif outcome == "hit":
			actor.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ZOMBIE))
			_check(actor.status.action_runner.active, "hit does not interrupt construction")
		actor.status.tick(0.2)
	var complete := outcome in ["complete", "hit"]
	_check(built.size() == int(complete) and item.number == (1 if complete else 2), "completion alone publishes and charges one kit")
	if complete:
		_check(built[0] is BarbedWire and built[0].global_position == Vector2(75, 0)
			and built[0].scene_file_path.ends_with("_%s.tscn" % ("h" if variant == 0 else "v")), "correct wire variant appears under entities")
	_check(controller.state == DeployController.State.IDLE and actor.locks.allows(ControlLocks.ALL), "wire releases only its locks")

func _wire_source(variant: int, condition: String) -> void:
	var actor := _deployment_player()
	var item := _wire_item(actor)
	var controller := actor.deploy_controller as DeployController
	var built: Array[Node2D] = []
	controller.deployed.connect(func(node): built.append(node))
	_check(controller.start(controller.catalog.for_key(&"barbed_wire"), [item]), "start wire preview")
	if variant == 1: controller.rotate()
	controller.set_preview_position(Vector2(75, 0))
	_check(controller.confirm(), "confirm wire before invalidation")
	var other := Node2D.new()
	_host.add_child(other)
	match condition:
		"changed_item": item.number = 3
		"replaced_data": actor.inventory.replace_data(InventoryData.from_dict(actor.inventory.data.to_dict()))
		"actor_parent": actor.reparent(other)
		"foreign_entities": controller.entities_root = other
		"other_lock": actor.locks.set_locked(other, ControlLocks.ITEMS, true)
		"late_obstacle":
			var body := StaticBody2D.new()
			body.collision_layer = PhysicsLayers.WORLD
			body.position = Vector2(75, 0)
			var shape := CollisionShape2D.new()
			shape.shape = RectangleShape2D.new()
			body.add_child(shape)
			_host.add_child(body)
			await _frames(2)
	actor.status.tick(3.1)
	_check(built.is_empty() and item.number == (3 if condition == "changed_item" else 2), "stale source or blocked site cancels without kit cost")
	if condition == "other_lock": _check(not actor.locks.allows(ControlLocks.ITEMS), "other source lock stays active")

func _wire_placement(variant: int, blocker: String) -> void:
	var actor := _deployment_player()
	var entry := (actor.deploy_controller as DeployController).catalog.for_key(&"barbed_wire")
	var at := Vector2(75, 0)
	var expected: StringName
	var surface := Callable()
	var restriction := Callable()
	if blocker in ["water", "edge"]:
		expected = &"water" if blocker == "water" else &"map_edge"
		surface = func(_shape, _transform): return expected
	elif blocker == "restricted":
		expected = &"restricted_location"
		restriction = func(_actor, _position): return true
	elif blocker == "warm":
		var heat := HeatSource.new()
		heat.is_warm_zone = true
		heat.position = at
		var collision := CollisionShape2D.new()
		collision.shape = RectangleShape2D.new()
		heat.add_child(collision)
		_host.add_child(heat)
		expected = &"warm_zone"
	elif blocker == "player":
		var second := _deployment_player()
		second.position = at
		expected = &"player_overlap"
	else:
		var body := StaticBody2D.new()
		body.collision_layer = PhysicsLayers.WORLD
		body.position = at
		var shape := CollisionShape2D.new()
		shape.shape = RectangleShape2D.new()
		body.add_child(shape)
		_host.add_child(body)
		expected = &"occupied"
	await _frames(2)
	_check(PlacementRules.check(actor, entry, variant, at, 0.0, surface, restriction) == expected, "wire placement enforces independent blocker rule")

func _wire_creature(variant: int, id: String) -> void:
	var target := _creature(id)
	target.position = Vector2(300, 0)
	var wire := _wire(variant)
	var health := target.status.health
	var speeds := Vector3(target.chase_speed, target.walk_speed, target.alert_speed)
	var susceptible := id in ["zed_normal", "zed_army", "zed_fast", "zed_tank"]
	await _frames(2)
	target.position = wire.position
	await _frames(3)
	_check(wire.structure_health.health == (49.0 if susceptible else 50.0), "only susceptible contact families wear wire")
	_check(target.speed_modifiers.slow_factor() == (0.25 if susceptible else 1.0)
		and target.status.health == health, "wire slows susceptible bodies without health damage")
	_check(Vector3(target.chase_speed, target.walk_speed, target.alert_speed) == speeds, "base state speeds remain intact")
	_check(not wire.try_contact(target), "standing overlap never charges a second contact")
	target.speed_modifiers.advance(1.9)
	_check(target.speed_modifiers.slow_factor() == (0.25 if susceptible else 1.0), "creature slowdown lasts beyond one second")
	target.speed_modifiers.advance(0.2)
	_check(target.speed_modifiers.slow_factor() == 1.0, "creature slowdown expires after two seconds")
	if susceptible:
		target.position = Vector2(300, 0)
		await _frames(4)
		target.position = wire.position
		await _frames(4)
		_check(wire.structure_health.health == 48.0 and target.speed_modifiers.slow_factor() == 0.25,
			"leaving and reentering starts a new contact health=%s factor=%s" % [wire.structure_health.health, target.speed_modifiers.slow_factor()])

func _wire_player(variant: int) -> void:
	var actor := _deployment_player()
	var wire := _wire(variant)
	var speed := actor.movement_speed()
	await _frames(2)
	actor.position = wire.position
	await _frames(4)
	_check(wire.structure_health.health == 49.0 and actor.movement_speed() == speed * 0.25
		and actor.status.health == 100.0, "actual player contact wears wire and slows without damage health=%s speed=%s base=%s" % [wire.structure_health.health, actor.movement_speed(), speed])
	actor.speed_modifiers.advance(0.9)
	_check(actor.movement_speed() == speed * 0.25, "player slowdown stays active before one second")
	actor.speed_modifiers.advance(0.2)
	_check(actor.movement_speed() == speed, "player slowdown restores current speed after one second")
	_check(not wire.is_in_group(&"structure") and wire.collision_layer == 0
		and not wire.is_in_group(&"deployment_footprint"), "wire is nonblocking and has no projectile damage target layer")

func _wire_geometry(variant: int) -> void:
	var actor := _deployment_player()
	var controller := actor.deploy_controller as DeployController
	var item := _wire_item(actor)
	var entry := controller.catalog.for_key(&"barbed_wire")
	_check(controller.start(entry, [item]), "wire preview starts")
	if variant == 1: controller.rotate()
	controller.set_preview_position(Vector2(75, 0))
	_check(controller.refresh() == &"" and controller.ghost.modulate == Color(0, 1, 0, 1), "valid wire preview is opaque green")
	var atlas := controller.ghost.texture as AtlasTexture
	_check(atlas.region == (Rect2(1, 97, 65, 11) if variant == 0 else Rect2(83, 52, 14, 57))
		and controller.ghost.offset == (Vector2(-34, -6) if variant == 0 else Vector2(-7, -30))
		and not controller.ghost.centered and controller.ghost.hframes == 1 and controller.ghost.vframes == 1, "ghost uses full display frame and its distinct origin")
	controller.set_preview_position(Vector2(101, 0))
	_check(controller.refresh() == &"too_far" and controller.ghost.modulate == Color(1, 0, 0, 0.5), "wire beyond one hundred pixels is half red")
	_check(controller.rotate() and controller.variant_index == 1 - variant, "both orientations can rotate to the other")
	controller.cancel()
	var wire := _wire(variant)
	var sprite := wire.get_node(^"Sprite") as Sprite2D
	_check((sprite.texture as AtlasTexture).region == (Rect2(17, 1, 65, 11) if variant == 0 else Rect2(1, 1, 14, 57))
		and sprite.offset == (Vector2(-33, -6) if variant == 0 else Vector2(-7, -31)), "deployed image has its own display frame and origin")
	_check(wire.contact_shape.shape.get_rect().size == (Vector2(65, 11) if variant == 0 else Vector2(14, 57)), "contact covers the complete wire rectangle")

func _wire_restore(variant: int) -> void:
	var actor := _deployment_player()
	var wire := _wire(variant, Vector2(100, 0), 1.0)
	var saved := wire.to_dict()
	_check(JSON.parse_string(JSON.stringify(saved)) is Dictionary and saved.health.health == 1.0, "wire state records JSON scene position rotation and remaining durability")
	var copy := load(wire.scene_file_path).instantiate() as BarbedWire
	_check(copy.from_dict(saved) and not copy.from_dict({"health": {"health": 51.0}})
		and copy.to_dict().health.health == 1.0, "restore rejects bad health atomically")
	copy.free()
	await _frames(2)
	actor.position = wire.position
	await _frames(3)
	_check(is_instance_valid(wire) and wire.structure_health.is_destroyed() and actor.speed_modifiers.slow_factor() == 0.25, "last contact exhausts wire while its contact wait continues")
	actor.speed_modifiers.advance(1.1)
	wire.advance(1.1)
	await _frames(2)
	_check(not is_instance_valid(wire), "exhausted wire disappears after the contact wait")
	_check(actor.speed_modifiers.slow_factor() == 1.0, "consumed source leaves no permanent slowdown")

func _wire_scope(variant: int) -> void:
	var actor := _deployment_player()
	var foreign := Node2D.new()
	_host.add_child(foreign)
	var wire := load("res://deploy/barbed_wire_%s.tscn" % ("h" if variant == 0 else "v")).instantiate() as BarbedWire
	foreign.add_child(wire)
	_check(not wire.try_contact(actor) and wire.structure_health.health == 50.0, "wire rejects physically overlapping actors from another world owner")
	foreign.queue_free()
	_check(not wire.try_contact(actor), "queued source ancestor rejects contact immediately")
	var local := _wire(variant, Vector2.ZERO)
	actor.status.health = 0.0
	_check(not local.try_contact(actor) and local.structure_health.health == 50.0, "dead player neither slows nor wears wire")

func _wire_speed_sources() -> void:
	var actor := _deployment_player()
	var first := Node2D.new()
	var second := Node2D.new()
	_host.add_child(first)
	_host.add_child(second)
	var base := actor.status.speed
	actor.set_speed_modifier(first, 20.0)
	_check(actor.apply_slow(first, 0.25, 1.0) and actor.apply_slow(second, 0.5, 2.0), "two independently timed source slowdowns")
	_check(actor.movement_speed() == (base + 20.0) * 0.125, "independent slowdowns multiply after additive speed")
	actor.status.speed = base + 40
	actor.set_speed_modifier(first, 35.0)
	_check(actor.movement_speed() == (base + 75.0) * 0.125, "changes in base and additive speed remain proportional")
	actor.speed_modifiers.advance(1.1)
	_check(actor.movement_speed() == (base + 75.0) * 0.5, "one expiration retains another source")
	second.queue_free()
	actor.speed_modifiers.advance(1.0)
	_check(actor.movement_speed() == base + 75.0, "all timers expire without rewriting speed")
	for args in [[0.0, 1.0], [1.0, 1.0], [-1.0, 1.0], [NAN, 1.0], [0.25, 0.0], [0.25, INF]]:
		_check(not actor.apply_slow(first, args[0], args[1]), "invalid factor or duration is rejected")
	_check(actor.apply_slow(first, 0.25, 1.0), "valid source applies")
	actor.speed_modifiers.advance(0.9)
	_check(actor.apply_slow(first, 0.25, 1.0), "same source creates another independently timed contact")
	_check(actor.speed_modifiers.slow_factor() == 0.0625, "same source compounds unexpired contacts")
	actor.speed_modifiers.advance(0.2)
	_check(actor.speed_modifiers.slow_factor() == 0.25, "refresh survives original deadline")
	actor.speed_modifiers.advance(NAN)
	actor.speed_modifiers.advance(-1.0)
	_check(actor.speed_modifiers.slow_factor() == 0.25, "invalid step does not expire or extend effects")

func _wire_two_players() -> void:
	var first := _deployment_player()
	var second := _deployment_player()
	var source := Node2D.new()
	_host.add_child(source)
	_check(first.apply_slow(source, 0.25, 1.0) and second.apply_slow(source, 0.25, 2.0), "same source affects two actors independently")
	first.speed_modifiers.advance(1.1)
	_check(first.speed_modifiers.slow_factor() == 1.0 and second.speed_modifiers.slow_factor() == 0.25, "one actor deadline does not alter another")
	var other := Node2D.new()
	_host.add_child(other)
	second.reparent(other)
	_check(second.speed_modifiers.slow_factor() == 1.0 and not second.apply_slow(source, 0.25, 1.0), "rebinding actor removes old effects and rejects old world source")

func _wire_movement() -> void:
	var target := _creature("zed_tank")
	var source := Node2D.new()
	_host.add_child(source)
	_check(target.apply_slow(source, 0.25, 2.0), "tank receives temporary multiplier")
	target.move_along(Vector2.RIGHT, 120.0, 0.1)
	_check(target.velocity == Vector2(30, 0), "ordinary move uses quarter speed")
	target.move_along(Vector2.RIGHT, target.resource.charge_speed, 0.1)
	_check(target.velocity == Vector2(target.resource.charge_speed * 0.25, 0), "charge passes through same multiplier")
	target.speed_modifiers.advance(2.1)
	target.move_along(Vector2.RIGHT, 120.0, 0.1)
	_check(target.velocity == Vector2(120, 0), "move returns to supplied speed without modifying resource")

func _wire_publication() -> void:
	var actor := _deployment_player()
	var item := _wire_item(actor)
	var controller := actor.deploy_controller as DeployController
	var seen := []
	var built: Array[Node2D] = []
	controller.deployed.connect(func(node): built.append(node))
	var on_change := func():
		seen.append(_host.get_children().any(func(node): return node is BarbedWire and node.global_position == Vector2(75, 0))
			and item.number == 1 and actor.inventory.commit_action([{"item": item, "amount": 1}]).is_empty())
	item.changed.connect(on_change)
	controller.start(controller.catalog.for_key(&"barbed_wire"), [item])
	controller.set_preview_position(Vector2(75, 0))
	controller.confirm()
	actor.status.tick(3.1)
	_check(not seen.is_empty() and seen.all(func(value): return value), "inventory notification sees complete wire and cost while reentrant write is rejected")
	item.changed.disconnect(on_change)

func _wire_progression() -> void:
	var actor := _deployment_player()
	var source := Node2D.new()
	_host.add_child(source)
	_check(actor.progression.grant_perk(&"runner"), "learn actual runner perk")
	actor.velocity = Vector2(110, 0)
	_check(actor.apply_slow(source, 0.25, 20.0) and actor.movement_speed() == 27.5
		and actor.velocity == Vector2(27.5, 0), "runner speed and current velocity reduce proportionally")
	var drink := ItemCreator.get_resource(PlayerProgression.ENERGY_DRINK_PROJECT_ID) as NumberItemResource
	actor.status.begin_item_use(drink, PlayerStatus.ItemUseKind.CONSUME)
	actor.status.tick(2.0)
	_check(actor.movement_speed() == 33.75, "completed Energy Drink bonus is included before slowdown")
	actor.status.tick(10.0)
	_check(actor.movement_speed() == 27.5, "drink expiry keeps active wire slowdown and runner")
	actor.progression.reset()
	_check(actor.movement_speed() == 25.0, "progression reset leaves independent wire source intact")
	actor.speed_modifiers.advance(20.0)
	_check(actor.movement_speed() == 100.0, "wire expiry uses current reset speed")

func _wire_shared_contact() -> void:
	var first := _deployment_player()
	var second := _deployment_player()
	second.position = Vector2(300, 0)
	var wire := _wire(0)
	await _frames(2)
	first.position = wire.position
	second.position = wire.position
	await _frames(4)
	_check(wire.structure_health.health == 48.0 and first.movement_speed() == 25.0 and second.movement_speed() == 25.0,
		"two players sharing wire create two independently charged contacts")
	first.speed_modifiers.advance(1.1)
	_check(first.movement_speed() == 100.0 and second.movement_speed() == 25.0, "shared contact source does not share actor timers")

func _wire_contact_reentry() -> void:
	var actor := _deployment_player()
	var wire := _wire(0, Vector2.ZERO)
	var seen := []
	var observe := func(remaining):
		wire.release_contact(actor)
		seen.append(remaining == 49.0 and actor.movement_speed() == 25.0 and not wire.try_contact(actor))
	wire.structure_health.health_changed.connect(observe)
	_check(wire.try_contact(actor) and wire.structure_health.health == 49.0
		and seen.size() == 1 and seen[0], "health notification sees applied slowdown and rejects reentrant contact")
	wire.structure_health.health_changed.disconnect(observe)
	_check(not wire.try_contact(actor) and wire.structure_health.health == 49.0, "notification cannot clear standing contact and enable another charge")

func _wire_player_step() -> void:
	var actor := _deployment_player()
	var source := Node2D.new()
	_host.add_child(source)
	actor.velocity = Vector2(100, 0)
	_check(actor.apply_slow(source, 0.25, 1.0) and actor.velocity.length() <= 25.0, "application caps existing velocity")
	actor._physics_process(0.9)
	_check(actor.movement_speed() == 25.0, "actual player physics step advances remaining duration")
	actor.locks.set_locked(source, ControlLocks.MOVE, true)
	actor._physics_process(0.2)
	_check(actor.movement_speed() == 100.0 and actor.velocity == Vector2.ZERO, "movement lock does not freeze duration or retain velocity")

func _register_campfires() -> void:
	for outcome in ["complete", "cancel", "hit"]:
		_add("campfire_deploy_" + outcome, _campfire_deploy.bind(outcome))
		_add("campfire_light_" + outcome, _campfire_light.bind(outcome))
	for condition in ["no_fire", "far", "burning", "changed_matches", "replaced_data", "actor_parent",
		"target_parent", "queued_target", "queued_ancestor", "other_player_lit", "light_cycle", "removed_provider", "other_lock", "disabled", "death"]:
		_add("campfire_light_source_" + condition, _campfire_light_source.bind(condition))
	for index in range(6):
		for outcome in ["complete", "cancel", "extinguished", "far"]:
			_add("campfire_cooking_%s_%s" % [index, outcome], _campfire_cooking.bind(index, outcome))
	_add("campfire_three_burns_heat_animation_light_and_sound", _campfire_cycles)
	_add("campfire_temperature_and_light_probe", _campfire_temperature)
	_add("campfire_two_players_compete_for_one_unlit_target", _campfire_two_players)
	_add("campfire_query_world_scope_and_rebind", _campfire_world_scope)
	_add("campfire_snapshot_restore_and_atomic_rejection", _campfire_restore)
	_add("campfire_completion_notifications_reject_reentry", _campfire_publication)
	_add("campfire_deploy_restricted_location_and_source", _campfire_placement)

func _register_tents() -> void:
	for outcome in ["complete", "cancel_preview", "cancel_build", "hit"]:
		_add("tent_deploy_" + outcome, _tent_deploy.bind(outcome))
	for condition in ["changed_item", "replaced_data", "late_warm_zone", "actor_parent", "foreign_entities", "other_lock"]:
		_add("tent_deploy_source_" + condition, _tent_deploy_source.bind(condition))
	for source in [DamageInfo.Source.BULLET, DamageInfo.Source.ZOMBIE, DamageInfo.Source.TRAP, DamageInfo.Source.COLLISION]:
		_add("tent_damage_source_%s" % source, _tent_damage.bind(source))
	for player_shooter in [true, false]:
		_add("tent_actual_bullet_%s" % player_shooter, _tent_bullet.bind(player_shooter))
	var contact_damage := {"zed_normal": 2.0, "zed_fast": 2.0, "zed_army": 3.0, "wolf": 2.0,
		"zed_tank": 0.0, "zed_buried": 0.0, "zed_shooter": 0.0, "zed_shooter_puncher": 0.0,
		"zed_screamer": 0.0, "deer": 0.0, "rabbit": 0.0, "crow": 0.0}
	for id in contact_damage:
		_add("tent_actual_contact_" + id, _tent_contact.bind(id, contact_damage[id]))
	_add("tent_tank_charge_collides_without_damage", _tent_tank_charge)
	_add("tent_equipped_menu_stale_context_and_other_player", _tent_menu)
	_add("tent_temperature_sweethome_and_rain_shelter", _tent_temperature)
	_add("tent_two_player_roof_opacity_and_world_scope", _tent_occupants)
	for distance in [299.0, 300.0, 301.0]:
		_add("tent_noise_distance_%s" % distance, _tent_noise.bind(distance))
	_add("tent_noise_two_players_world_rebind_and_reentry", _tent_noise_scope)
	_add("tent_geometry_ghost_frames_and_placement", _tent_geometry)
	_add("tent_snapshot_restore_before_tree_and_terminal_ruins", _tent_restore)
	_add("tent_damage_scope_and_queued_parent", _tent_damage_scope)
	_add("tent_world_published_before_equipment_notification", _tent_publication)

func _tent(position := Vector2(100, 0), parent: Node = null) -> Tent:
	var tent := load("res://deploy/tent.tscn").instantiate() as Tent
	tent.position = position
	(parent if parent != null else _host).add_child(tent)
	tent.set_physics_process(false)
	return tent

func _equipped_tent(actor: Player) -> Gear:
	var item := ItemCreator.create_from_resource(load("res://item/res/gear/civilian_tent.tres")) as Gear
	item.durability = 73.0
	_check(actor.inventory.put_to_inventory(item), "equip Civilian Tent")
	_check(actor.inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] == item and item.slots.is_empty(),
		"Civilian Tent is equipped in backpack slot with no container capacity")
	return item

func _tent_deploy(outcome: String) -> void:
	var actor := _deployment_player()
	var item := _equipped_tent(actor)
	var controller := actor.deploy_controller as DeployController
	var built: Array[Node2D] = []
	controller.deployed.connect(func(node): built.append(node))
	var choice := _menu_choice(actor, item, &"Deploy")
	_check(choice != null, "equipped Civilian Tent offers Deploy")
	if choice == null: return
	choice.action.call()
	_check(controller.state == DeployController.State.PREVIEW and not item.consumed
		and actor.inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] == item,
		"preview retains equipped tent and original durability until completion")
	_check(not controller.rotate() and controller.variant_index == 0 and controller.placement_angle == 0.0,
		"tent has one fixed orientation")
	if outcome == "cancel_preview":
		controller.cancel()
	else:
		controller.set_preview_position(Vector2(50, 0))
		_check(controller.confirm() and actor.status.to_dict().action.duration == 5.0, "tent starts five second action")
		actor.status.tick(4.9)
		_check(built.is_empty() and not item.consumed and item.durability == 73.0, "no tent or cost before deadline")
		if outcome == "cancel_build": actor.cancel_current_action()
		elif outcome == "hit":
			actor.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ZOMBIE))
			_check(actor.status.action_runner.active, "damage does not interrupt tent construction")
		actor.status.tick(0.2)
	var complete := outcome in ["complete", "hit"]
	_check(built.size() == int(complete) and item.consumed == complete, "only completion publishes one tent and consumes gear")
	_check(actor.inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] == (null if complete else item)
		and item.durability == 73.0, "cancel preserves exact instance and durability; completion frees equipment slot")
	if complete:
		_check(built[0] is Tent and built[0].get_parent() == _host and built[0].global_position == Vector2(50, 0),
			"real tent appears under entities at confirmed location")
	actor.status.tick(10.0)
	_check(built.size() == int(complete) and controller.state == DeployController.State.IDLE
		and actor.locks.allows(ControlLocks.ALL), "completion is idempotent and releases own locks")

func _tent_deploy_source(condition: String) -> void:
	var actor := _deployment_player()
	var item := _equipped_tent(actor)
	var controller := actor.deploy_controller as DeployController
	var built: Array[Node2D] = []
	controller.deployed.connect(func(node): built.append(node))
	_check(controller.start(controller.catalog.for_key(&"tent"), [item]), "start valid equipped tent preview")
	controller.set_preview_position(Vector2(50, 0))
	_check(controller.confirm(), "confirm before context changes")
	var other := Node2D.new()
	_host.add_child(other)
	match condition:
		"changed_item": item.durability = 0.0
		"replaced_data": actor.inventory.replace_data(InventoryData.from_dict(actor.inventory.data.to_dict()))
		"late_warm_zone": _tent(Vector2(50, 0))
		"actor_parent": actor.reparent(other)
		"foreign_entities": controller.entities_root = other
		"other_lock": actor.locks.set_locked(other, ControlLocks.ITEMS, true)
	actor.status.tick(5.1)
	_check(built.is_empty() and not item.consumed, "stale source or changed location cancels tent without consumption")
	if condition == "other_lock": _check(not actor.locks.allows(ControlLocks.ITEMS), "preserve other source lock")

func _tent_damage(source: DamageInfo.Source) -> void:
	var tent := _tent()
	_check(tent.structure_health.health == 300.0, "tent starts with three hundred health")
	tent.take_damage(DamageInfo.new(150.0, source))
	_check(tent.structure_health.health == 150.0 and tent.roof.frame == 0, "exactly half health retains intact roof")
	tent.take_damage(DamageInfo.new(1.0, source))
	_check(tent.structure_health.health == 149.0 and tent.roof.frame == 1 and tent.heat_source.active,
		"below half health changes roof but retains warmth")
	var observed := []
	var on_change := func(remaining):
		if remaining == 0.0:
			observed.append(not tent.heat_source.active and not tent.shelter.is_in_group(&"loot_cull_shelter")
				and tent.ruins.visible and not tent.roof.visible)
	tent.structure_health.health_changed.connect(on_change)
	tent.take_damage(DamageInfo.new(149.0, source))
	tent.take_damage(DamageInfo.new(100.0, source))
	_check(observed == [true], "lethal health notification sees synchronized inactive warmth shelter and ruins once")
	tent.structure_health.health_changed.disconnect(on_change)
	await _frames(2)
	_check(tent.collision_layer == 0 and tent.collision_mask == 0 and not tent.is_in_group(&"structure")
		and not tent.shelter.monitoring and not tent.roof_area.monitoring, "ruins do not collide protect loot or detect occupants")
	tent.advance(4000.0)
	_check(WorldActionContext.is_live(tent) and tent.ruins.visible, "terminal ruins persist without noise or timed cleanup")

func _tent_bullet(player_shooter: bool) -> void:
	var tent := _tent()
	var firer := _firer(player_shooter)
	await _frames(2)
	_check(firer.fire_fixed(Vector2.RIGHT, 20.0, 0.0) == 1 and tent.structure_health.health == 280.0,
		"actual player and creature bullets hit tent walls for full damage")
	_check(firer.tracer.points[-1].x <= 76.0, "tent wall stops shot")

func _tent_contact(id: String, damage: float) -> void:
	var tent := _tent()
	var creature := _creature(id)
	await _move(creature, Vector2.RIGHT, 15)
	_check(creature.global_position.x < 75.0, "tent wall blocks approaching creature")
	_check(tent.structure_health.health == 300.0 - damage, "independent per-creature tent contact damage")
	await _move(creature, Vector2.RIGHT, 6)
	_check(tent.structure_health.health == 300.0 - damage, "continuous wall contact does not repeat damage")
	await _move(creature, Vector2.LEFT, 3)
	await _move(creature, Vector2.RIGHT, 6)
	_check(tent.structure_health.health == 300.0 - 2.0 * damage, "second separate contact applies damage once")

func _tent_tank_charge() -> void:
	var tent := _tent()
	var tank := _creature("zed_tank")
	var target := Node2D.new()
	target.position = Vector2(200, 0)
	_host.add_child(target)
	tank.target = target
	tank.state_machine.set_state(&"Charge")
	await _move(tank, Vector2.RIGHT, 15)
	_check(tent.structure_health.health == 300.0 and not tent.structure_health.is_destroyed(),
		"tank charge has no tent contact damage event")

func _tent_menu() -> void:
	var actor := _deployment_player()
	var item := ItemCreator.create_from_resource(load("res://item/res/gear/civilian_tent.tres")) as Gear
	_check(actor.inventory.put_to_slot(item) and _menu_choice(actor, item, &"Deploy") == null,
		"unequipped tent has no deployment choice")
	_check(actor.inventory.equip(ItemSlotRef.in_gear(actor.inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT], 0), item), "equip stored tent")
	var old := _menu_choice(actor, item, &"Deploy")
	_check(old != null, "equipped tent menu available")
	var other := _deployment_player()
	_check(_menu_choice(other, item, &"Deploy") == null, "foreign player cannot deploy owned tent")
	actor.inventory.replace_data(InventoryData.from_dict(actor.inventory.data.to_dict()))
	if old != null: old.action.call()
	_check((actor.deploy_controller as DeployController).state == DeployController.State.IDLE and not item.consumed,
		"stale menu cannot deploy replaced equipment")

func _tent_temperature() -> void:
	var actor := _deployment_player()
	actor.position = Vector2(-8, 7)
	var tent := _tent(Vector2.ZERO)
	var clock := GameClock.new()
	var weather := GameWeather.new()
	_host.add_child(clock)
	_host.add_child(weather)
	clock.set_physics_process(false)
	weather.set_physics_process(false)
	await _frames(2)
	var warm := TemperatureModel.query(actor.inventory, clock, weather, actor.status.heat_probe, GameConfig.profile, Callable())
	var perk := TemperatureModel.query(actor.inventory, clock, weather, actor.status.heat_probe, GameConfig.profile,
		func(key): return key == &"sweethome")
	_check(is_equal_approx(perk - warm, 2.0) and actor.status.heat_probe.is_under_eave(),
		"real tent adds four heat; sweethome adds two and eave is active")
	weather.is_raining = true
	_check(is_equal_approx(TemperatureModel.query(actor.inventory, clock, weather, actor.status.heat_probe, GameConfig.profile, Callable()), warm),
		"tent roof excludes rain cold")
	weather.is_raining = false
	tent.take_damage(DamageInfo.new(300.0, DamageInfo.Source.BULLET))
	var cold := TemperatureModel.query(actor.inventory, clock, weather, actor.status.heat_probe, GameConfig.profile, Callable())
	_check(is_equal_approx(warm - cold, 4.0) and not actor.status.heat_probe.is_under_eave(),
		"destruction immediately removes four heat and eave")
	weather.is_raining = true
	_check(is_equal_approx(cold - TemperatureModel.query(actor.inventory, clock, weather, actor.status.heat_probe, GameConfig.profile, Callable()), GameConfig.profile.rain_cold),
		"destroyed roof exposes player to rain cold")

func _tent_occupants() -> void:
	var first := _deployment_player()
	var second := _deployment_player()
	first.position = Vector2(-8, 7)
	second.position = Vector2(-8, 7)
	var tent := _tent(Vector2.ZERO)
	await _frames(2)
	tent.refresh_occupants()
	_check(tent.roof.modulate.a == 0.25 and tent.base.modulate.a == 1.0, "only occupied roof becomes one-quarter opacity")
	first.position = Vector2(200, 0)
	await _frames(2)
	tent.refresh_occupants()
	_check(tent.roof.modulate.a == 0.25, "second occupant keeps roof transparent when first leaves")
	second.position = Vector2(200, 0)
	await _frames(2)
	tent.refresh_occupants()
	_check(tent.roof.modulate.a == 1.0, "last occupant leaving restores roof")
	var other := Node2D.new()
	_host.add_child(other)
	second.reparent(other)
	second.global_position = Vector2(-8, 7)
	await _frames(2)
	tent.refresh_occupants()
	_check(tent.roof.modulate.a == 1.0, "foreign world overlapping body is not a tent occupant")
	second.reparent(_host)
	await _frames(2)
	tent.refresh_occupants()
	_check(tent.roof.modulate.a == 0.25, "rebound player is discovered without retained player binding")
	second.queue_free()
	tent.refresh_occupants()
	_check(tent.roof.modulate.a == 1.0, "queued occupant is immediately ignored")

func _tent_noise(distance: float) -> void:
	var actor := _deployment_player()
	actor.position = Vector2(distance, 0)
	var bus := NoiseBus.new()
	_host.add_child(bus)
	var events := []
	bus.noise_emitted.connect(func(at, radius): events.append([at, radius]))
	var tent := _tent(Vector2.ZERO)
	tent.advance(4.9)
	_check(events.is_empty(), "tent has no noise before five seconds")
	tent.advance(0.1)
	_check(events.size() == int(distance < 300.0), "noise requires player strictly within three hundred pixels")
	if not events.is_empty(): _check(events[0] == [Vector2.ZERO, 1000.0], "noise is emitted at tent with one thousand radius")
	tent.advance(5.0)
	_check(events.size() == 2 * int(distance < 300.0), "noise repeats every five seconds")
	tent.take_damage(DamageInfo.new(300.0, DamageInfo.Source.BULLET))
	tent.advance(5.0)
	_check(events.size() == 2 * int(distance < 300.0), "ruins do not emit noise")

func _tent_noise_scope() -> void:
	var bus := NoiseBus.new()
	_host.add_child(bus)
	var events := []
	bus.noise_emitted.connect(func(at, radius): events.append([at, radius]))
	var first := _deployment_player()
	var second := _deployment_player()
	var tent := _tent(Vector2(50, 0))
	var reentry := func(_at, _radius): tent.advance(5.0)
	bus.noise_emitted.connect(reentry)
	tent.advance(5.0)
	_check(events.size() == 1 and tent.noise_remaining == 5.0, "two players and signal reentry emit one pulse")
	bus.noise_emitted.disconnect(reentry)
	var other := Node2D.new()
	_host.add_child(other)
	first.reparent(other)
	second.reparent(other)
	tent.advance(5.0)
	_check(events.size() == 1, "nearby foreign world players do not emit local tent noise")
	second.reparent(_host)
	tent.advance(5.0)
	_check(events.size() == 2, "same-world rebind restores discovery without player cache")
	for seconds in [0.0, -1.0, INF, NAN]: tent.advance(seconds)
	_check(events.size() == 2 and tent.noise_remaining == 5.0, "invalid ticks leave noise timer intact")

func _tent_geometry() -> void:
	var actor := _deployment_player()
	var tent := _tent()
	var entry := (actor.deploy_controller as DeployController).catalog.for_key(&"tent")
	var variant := entry.variants[0]
	_check(variant.ghost_texture.region == Rect2(1, 1, 49, 65) and variant.ghost_offset == Vector2(-25, -34)
		and not variant.ghost_centered and variant.footprint.size == Vector2(34, 41)
		and variant.footprint_transform.origin == Vector2(-8, 10.5), "complete tent ghost and occupied placement rectangle")
	_check(tent.roof.texture.region == Rect2(1, 1, 102, 65) and tent.roof.hframes == 2
		and tent.roof.offset == Vector2(-25, -33), "roof frames retain atlas step and common frame origin")
	_check(tent.heat_source.get_node(^"Shape").shape.size == Vector2(26, 40)
		and tent.heat_source.position == Vector2(-8, 7), "warm region uses base markers")
	_check(tent.shelter.collision_mask & 1 and tent.shelter.get_node(^"Shape").shape.size == Vector2(37, 65),
		"loot protection matches roof collision region and ground item layer")
	var query := PhysicsPointQueryParameters2D.new()
	query.collision_mask = PhysicsLayers.WORLD
	await _frames(2)
	query.position = tent.global_position + Vector2(-8, 15)
	_check(actor.get_world_2d().direct_space_state.intersect_point(query).is_empty(), "south entrance and interior are passable")
	query.position = tent.global_position + Vector2(-23, 15)
	_check(not actor.get_world_2d().direct_space_state.intersect_point(query).is_empty(), "side wall remains solid")
	_check(PlacementRules.check(actor, entry, 0, Vector2(50, 0)) == &"", "available terrain accepts tent")
	_check(PlacementRules.check(actor, entry, 0, Vector2(100, 7)) == &"too_far", "tent checks placement radius")
	actor.position = Vector2(50, 0)
	tent.collision_layer = 0
	await _frames(2)
	_check(PlacementRules.check(actor, entry, 0, Vector2(92, 7)) == &"warm_zone", "tent cannot overlap existing real tent warm zone")

func _tent_restore() -> void:
	var tent := load("res://deploy/tent.tscn").instantiate() as Tent
	_check(tent.get_node(^"StructureHealth").from_dict({"health": 149.0}), "restore damaged health before entering tree")
	_host.add_child(tent)
	tent.set_physics_process(false)
	_check(tent.roof.frame == 1 and tent.heat_source.active, "restored damaged tent has broken roof and warmth")
	tent.advance(2.0)
	var record := tent.to_dict()
	_check(record.scene == "res://deploy/tent.tscn" and record.health == {"health": 149.0}
		and record.position == [0.0, 0.0] and record.noise_remaining == 3.0 and not record.destroyed,
		"snapshot exposes scene position durability and next noise time")
	var destroyed := load("res://deploy/tent.tscn").instantiate() as Tent
	_check(destroyed.get_node(^"StructureHealth").from_dict({"health": 0.0}), "restore zero health before tree")
	_host.add_child(destroyed)
	_check(destroyed.ruins.visible and not destroyed.heat_source.active
		and not destroyed.shelter.is_in_group(&"loot_cull_shelter"), "restored terminal tent has no warmth or protection")
	var parent := Node2D.new()
	_host.add_child(parent)
	destroyed.reparent(parent)
	_check(not destroyed.is_in_group(&"structure"), "reparented ruins never rejoin damage targets")

func _tent_damage_scope() -> void:
	var tent := _tent()
	var other := Node2D.new()
	_host.add_child(other)
	var attacker := Node2D.new()
	other.add_child(attacker)
	tent.take_damage(DamageInfo.new(20.0, DamageInfo.Source.BULLET, attacker))
	tent.take_creature_contact(2.0, attacker)
	_check(tent.structure_health.health == 300.0, "foreign attacker cannot damage tent")
	attacker.reparent(_host)
	tent.take_damage(DamageInfo.new(20.0, DamageInfo.Source.BULLET, attacker))
	_check(tent.structure_health.health == 280.0, "same-world attacker damages tent at full amount")
	tent.reparent(other)
	other.queue_free()
	tent.take_damage(DamageInfo.new(20.0, DamageInfo.Source.BULLET))
	_check(tent.structure_health.health == 280.0, "queued ancestor prevents tent damage")

func _tent_publication() -> void:
	var actor := _deployment_player()
	var item := _equipped_tent(actor)
	var controller := actor.deploy_controller as DeployController
	var observed := []
	var on_slot := func(slot, value):
		if slot == PlayerInventory.EquipmentType.BACKPACK and value == null:
			var tents := _host.get_children().filter(func(node): return node is Tent)
			observed.append(tents.size() == 1 and tents[0].heat_source.active and item.consumed
				and not actor.inventory.equip(ItemSlotRef.in_gear(actor.inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT], 0), item))
	actor.inventory.slot_item_changed.connect(on_slot)
	_check(controller.start(controller.catalog.for_key(&"tent"), [item]), "start equipped tent")
	controller.set_preview_position(Vector2(50, 0))
	_check(controller.confirm(), "confirm tent")
	actor.status.tick(5.1)
	_check(observed == [true], "first equipment notification sees live warmed tent and rejects nested inventory write")
	actor.inventory.slot_item_changed.disconnect(on_slot)

func _campfire(position := Vector2(0, 10), parent: Node = null) -> Campfire:
	var fire := load("res://deploy/campfire.tscn").instantiate() as Campfire
	fire.position = position
	(parent if parent != null else _host).add_child(fire)
	fire.set_physics_process(false)
	return fire

func _owned_number(actor: Player, resource: NumberItemResource, quantity := 1) -> NumberItem:
	var item := ItemCreator.create_from_resource(resource) as NumberItem
	item.number = quantity
	_check(actor.inventory.store_item(item), "store the named owned item")
	return item

func _menu_choice(actor: Player, item: Item, title: StringName) -> ItemActions.ItemAction:
	for choice in actor.inventory.item_actions.create_options(item):
		if choice.name == title:
			return choice
	return null

func _campfire_deploy(outcome: String) -> void:
	var actor := _deployment_player()
	actor.position = Vector2(100, 40)
	var kit := _owned_number(actor, load("res://item/res/number_item/campfire_kit.tres"))
	var controller := actor.deploy_controller as DeployController
	var built: Array[Node2D] = []
	controller.deployed.connect(func(node): built.append(node))
	var option := _menu_choice(actor, kit, &"Deploy")
	_check(option != null, "Campfire Kit has Deploy menu action")
	if option == null:
		return
	option.action.call()
	_check(controller.state == DeployController.State.BUILDING and kit.number == 1,
		"foot placement immediately starts a zero-cost timed action")
	_check(actor.status.to_dict().action.duration == 3.0 and not actor.locks.allows(ControlLocks.ALL),
		"three seconds of shared action lock")
	actor.status.tick(2.9)
	_check(built.is_empty() and kit.number == 1, "kit intact before deadline")
	if outcome == "cancel":
		actor.cancel_current_action()
	else:
		if outcome == "hit":
			actor.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ZOMBIE))
			_check(actor.status.action_runner.active, "hit does not interrupt placement")
	actor.status.tick(0.2)
	_check(built.size() == (0 if outcome == "cancel" else 1), "exactly one completed campfire or none on cancel")
	_check(kit.number == (1 if outcome == "cancel" else 0), "completion costs exactly one Campfire Kit")
	if not built.is_empty():
		var fire := built[0] as Campfire
		_check(fire != null and fire.global_position == Vector2(100, 50) and fire.get_parent() == _host,
			"real campfire appears ten pixels below feet in Entities")
		_check(fire.charges == 3 and fire.is_available(false), "new campfire has three unlit charges")
	_check(controller.state == DeployController.State.IDLE and actor.locks.allows(ControlLocks.ALL), "release placement locks")

func _campfire_light(outcome: String) -> void:
	var actor := _deployment_player()
	var fire := _campfire()
	var matches := _owned_number(actor, CampfireProvider.MATCHES, 2)
	await _frames(2)
	var choice := _menu_choice(actor, matches, &"Light")
	_check(choice != null, "Matches expose Light on overlapping unlit campfire")
	if choice == null:
		return
	choice.action.call()
	_check(actor.status.action_runner.active and actor.status.to_dict().action.duration == 3.0,
		"lighting uses three second shared clock")
	_check(not fire.heat_source.active and matches.number == 2, "beginning neither ignites nor consumes a match")
	actor.status.tick(2.9)
	_check(fire.burn_remaining == 0.0 and matches.number == 2, "no cost or flame before deadline")
	if outcome == "cancel":
		actor.cancel_current_action()
	elif outcome == "hit":
		actor.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ZOMBIE))
		_check(actor.status.action_runner.active, "hit preserves lighting action")
	actor.status.tick(0.2)
	_check(matches.number == (2 if outcome == "cancel" else 1), "only successful completion consumes one match")
	_check(fire.burn_remaining == (0.0 if outcome == "cancel" else 180.0) and fire.charges == 3,
		"successful light starts 180 seconds without prematurely charging a burn")
	actor.status.tick(4.0)
	_check(matches.number == (2 if outcome == "cancel" else 1), "cannot charge completion twice")
	_check(actor.locks.allows(ControlLocks.ALL), "lighting releases only own action locks")

func _campfire_light_source(condition: String) -> void:
	var actor := _deployment_player()
	var fire := _campfire()
	var matches := _owned_number(actor, CampfireProvider.MATCHES, 2)
	await _frames(2)
	if condition in ["no_fire", "far", "burning"]:
		if condition == "no_fire": fire.queue_free()
		elif condition == "far": fire.position.x = 100
		else: fire.ignite()
		await _frames(2)
		_check(_menu_choice(actor, matches, &"Light") == null, "Light menu requires overlapping unlit live fire")
		_check(matches.number == 2 and not actor.status.action_runner.active, "unavailable query has zero side effects")
		return
	var choice := _menu_choice(actor, matches, &"Light")
	_check(choice != null, "initial lighting context valid")
	if choice == null: return
	choice.action.call()
	var other_parent := Node2D.new()
	_host.add_child(other_parent)
	match condition:
		"changed_matches": matches.number = 3
		"replaced_data": actor.inventory.replace_data(InventoryData.from_dict(actor.inventory.data.to_dict()))
		"actor_parent": actor.reparent(other_parent)
		"target_parent": fire.reparent(other_parent)
		"queued_target": fire.queue_free()
		"queued_ancestor":
			fire.reparent(other_parent)
			other_parent.queue_free()
		"other_player_lit": fire.ignite()
		"light_cycle":
			fire.ignite()
			fire.advance(180.0)
		"removed_provider": actor.inventory.item_actions.unregister_provider(&"campfire_lighting")
		"other_lock": actor.locks.set_locked(other_parent, ControlLocks.ITEMS, true)
		"disabled": actor.set_input_enabled(false)
		"death": actor.take_damage(DamageInfo.new(1000.0, DamageInfo.Source.ZOMBIE))
	actor.status.tick(3.1)
	_check(matches.number == (3 if condition == "changed_matches" else 2), "stale lighting consumes no match")
	if WorldActionContext.is_live(fire) and condition != "other_player_lit":
		_check(fire.burn_remaining == 0.0, "stale lighting cannot ignite target")
	if condition == "other_lock":
		_check(not actor.locks.allows(ControlLocks.ITEMS), "lighting does not remove another lock")

func _campfire_cooking(index: int, outcome: String) -> void:
	var raw_ids := [ItemTestIds.PROJECT_RABBIT_MEAT, ItemTestIds.PROJECT_RAW_STEAK, ItemTestIds.PROJECT_HERRING,
		ItemTestIds.PROJECT_PERCH, ItemTestIds.PROJECT_RUFFE, ItemTestIds.PROJECT_SALMON]
	var cooked_ids := [ItemTestIds.PROJECT_COOKED_RABBIT_MEAT, ItemTestIds.PROJECT_COOKED_STEAK,
		ItemTestIds.PROJECT_SMALL_FISH_FILLET, ItemTestIds.PROJECT_BIG_FISH_FILLET,
		ItemTestIds.PROJECT_SMALL_FISH_FILLET, ItemTestIds.PROJECT_BIG_FISH_FILLET]
	var actor := _deployment_player()
	var raw := ItemCreator.create_item_from_id(raw_ids[index]) as NumberItem
	_check(actor.inventory.store_item(raw), "store named project raw food")
	var fire := _campfire()
	_check(fire.ignite(), "ignite real cooking target")
	await _frames(2)
	_check(Campfire.find_burning(actor) == fire, "production query returns real overlapping campfire")
	var choice := _menu_choice(actor, raw, &"Cook")
	_check(choice != null, "all six raw foods offer Cook")
	if choice == null: return
	choice.action.call()
	_check(actor.status.action_runner.active and actor.status.to_dict().action.duration == 5.0,
		"real campfire starts five second cooking action")
	actor.status.tick(4.9)
	_check(raw.number == 1, "raw ingredient intact before cooking deadline")
	if outcome == "cancel": actor.cancel_current_action()
	elif outcome == "extinguished": fire.advance(180.0)
	elif outcome == "far": fire.position.x = 100
	actor.status.tick(0.2)
	_check(raw.number == (0 if outcome == "complete" else 1), "cook consumes only on valid completion")
	var result_count := actor.inventory.count_item(cooked_ids[index])
	_check(result_count == (1 if outcome == "complete" else 0), "independent cooked item mapping and quantity")

func _campfire_cycles() -> void:
	var fire := _campfire()
	_check(fire.charges == 3 and not fire.heat_source.active and not fire.light.enabled and not fire.sound.playing,
		"default unlit state has no heat light or sound")
	_check(fire.flame.sprite_frames.get_frame_count(&"on") == 4 and fire.flame.sprite_frames.get_animation_speed(&"on") == 15.0,
		"four flame frames animate at fifteen per second")
	for burn in range(3):
		_check(fire.ignite() and not fire.ignite(), "can ignite unlit fire once")
		_check(fire.heat_source.active and fire.heat_source.heat_value == 15.0 and fire.light.enabled
			and fire.sound.playing and fire.flame.animation == &"on", "burning heat light sprite and loop are synchronized")
		fire.advance(169.0)
		_check(fire.light.energy == 1.0 and fire.burn_remaining == 11.0, "full intensity during first 170 seconds")
		fire.advance(6.0)
		_check(fire.light.energy == 0.5 and fire.heat_source.active, "final ten seconds fade light while heat remains full")
		fire.advance(5.0)
		_check(fire.charges == 2 - burn and not fire.heat_source.active and not fire.light.enabled
			and not fire.sound.playing and fire.flame.animation == &"off", "end burn costs one charge and disables all effects")
	_check(fire.is_queued_for_deletion() and not fire.ignite(), "third completed burn removes fire")

func _campfire_temperature() -> void:
	var actor := _deployment_player()
	var fire := _campfire()
	var clock := GameClock.new()
	var weather := GameWeather.new()
	_host.add_child(clock)
	_host.add_child(weather)
	clock.set_physics_process(false)
	weather.set_physics_process(false)
	await _frames(2)
	var before := TemperatureModel.query(actor.inventory, clock, weather, actor.status.heat_probe, GameConfig.profile, Callable())
	fire.ignite()
	var after := TemperatureModel.query(actor.inventory, clock, weather, actor.status.heat_probe, GameConfig.profile, Callable())
	_check(is_equal_approx(after - before, 15.0) and actor.status.heat_probe.is_illuminated(), "real fire adds fifteen and illuminates overlapping player")
	var second := _campfire(Vector2(10, 10))
	second.ignite()
	await _frames(2)
	_check(is_equal_approx(TemperatureModel.query(actor.inventory, clock, weather, actor.status.heat_probe, GameConfig.profile, Callable()), after),
		"overlapping campfires heat once per source kind")
	fire.advance(180.0)
	second.advance(180.0)
	_check(is_equal_approx(TemperatureModel.query(actor.inventory, clock, weather, actor.status.heat_probe, GameConfig.profile, Callable()), before)
		and not actor.status.heat_probe.is_illuminated(), "extinguishing restores base temperature and illumination")

func _campfire_two_players() -> void:
	var first := _deployment_player()
	var second := _deployment_player()
	var fire := _campfire()
	var first_matches := _owned_number(first, CampfireProvider.MATCHES, 2)
	var second_matches := _owned_number(second, CampfireProvider.MATCHES, 2)
	await _frames(2)
	var choice1 := _menu_choice(first, first_matches, &"Light")
	var choice2 := _menu_choice(second, second_matches, &"Light")
	_check(choice1 != null and choice2 != null, "both players can query unlit fire independently")
	if choice1 == null or choice2 == null: return
	choice1.action.call()
	choice2.action.call()
	first.status.tick(3.1)
	second.status.tick(3.1)
	_check(first_matches.number == 1 and second_matches.number == 2 and fire.burn_remaining == 180.0,
		"first completion ignites once and competing completion has zero cost")

func _campfire_world_scope() -> void:
	var actor := _deployment_player()
	var outer_service := LootService.new()
	_host.add_child(outer_service)
	outer_service.bind_world(_host, _host, [actor], 104729)
	var parent := Node2D.new()
	_host.add_child(parent)
	var inner_service := LootService.new()
	parent.add_child(inner_service)
	inner_service.bind_world(parent, parent, [], 104729)
	var fire := _campfire(Vector2(0, 10), parent)
	var foreign := load("res://character/player/player.tscn").instantiate() as Player
	parent.add_child(foreign)
	inner_service.bind_world(parent, parent, [foreign], 104729)
	foreign.set_physics_process(false)
	foreign.status.set_physics_process(false)
	await _frames(2)
	_check(Campfire.find_for(actor, false) == null and Campfire.find_for(foreign, false) == fire,
		"physical overlap alone cannot cross explicit world roots")
	actor.reparent(parent)
	_check(Campfire.find_for(actor, false) == fire, "query follows current player world after rebinding")
	parent.queue_free()
	_check(Campfire.find_for(actor, false) == null, "queued world ancestor is immediately unavailable")

func _campfire_restore() -> void:
	var fire := load("res://deploy/campfire.tscn").instantiate() as Campfire
	_check(fire.from_dict({"charges": 2, "burn_remaining": 5.0}), "restore remaining burn before adding to scene")
	_host.add_child(fire)
	fire.set_physics_process(false)
	_check(fire.charges == 2 and fire.burn_remaining == 5.0 and fire.light.energy == 0.5 and fire.sound.playing,
		"ready preserves restored fuel and resumes effects")
	var snapshot := fire.to_dict()
	for invalid in [{"charges": -1, "burn_remaining": 0.0}, {"charges": 4, "burn_remaining": 0.0},
		{"charges": 1.5, "burn_remaining": 0.0}, {"charges": 0, "burn_remaining": 1.0},
		{"charges": 2, "burn_remaining": INF}, {"charges": 2, "burn_remaining": 181.0}]:
		_check(not fire.from_dict(invalid) and fire.to_dict() == snapshot, "reject invalid persistence atomically")
	fire.advance(NAN)
	fire.advance(-1.0)
	_check(fire.to_dict() == snapshot, "invalid time steps preserve state")
	fire.advance(5.0)
	_check(fire.charges == 1 and fire.burn_remaining == 0.0, "restored burn only uses remaining five seconds")

func _campfire_publication() -> void:
	var actor := _deployment_player()
	var fire := _campfire()
	var matches := _owned_number(actor, CampfireProvider.MATCHES, 2)
	await _frames(2)
	var seen := {"count": 0, "complete": false, "reentry": false}
	var observe := func():
		seen.count += 1
		seen.complete = matches.number == 1 and fire.heat_source.active and fire.burn_remaining == 180.0
		seen.reentry = actor.inventory.commit_action([{"item": matches, "amount": 1}]).is_empty()
	matches.changed.connect(observe)
	fire.state_changed.connect(func(): _check(not fire.from_dict({"charges": 3, "burn_remaining": 0.0}) and not fire.ignite(),
		"fire mutation rejected while state notification is in progress"))
	var choice := _menu_choice(actor, matches, &"Light")
	_check(choice != null, "lighting option available")
	if choice == null: return
	choice.action.call()
	actor.status.tick(3.1)
	_check(seen.count == 1 and seen.complete and seen.reentry, "first inventory notification sees complete flame and one cost under command gate")
	matches.changed.disconnect(observe)

func _campfire_placement() -> void:
	var actor := _deployment_player()
	var kit := _owned_number(actor, load("res://item/res/number_item/campfire_kit.tres"))
	var controller := actor.deploy_controller as DeployController
	controller.restricted_query = func(_actor, _position): return true
	var choice := _menu_choice(actor, kit, &"Deploy")
	_check(choice != null, "kit entry can be queried before placement validation")
	if choice == null: return
	choice.action.call()
	_check(not actor.status.action_runner.active and kit.number == 1 and controller.reason == &"restricted_location"
		and controller.state == DeployController.State.IDLE and actor.locks.allows(ControlLocks.ALL),
		"restricted foot placement fails without cost")
	controller.cancel()
	controller.restricted_query = Callable()
	choice = _menu_choice(actor, kit, &"Deploy")
	choice.action.call()
	actor.inventory.replace_data(InventoryData.from_dict(actor.inventory.data.to_dict()))
	actor.status.tick(3.1)
	_check(kit.number == 1 and _host.get_children().filter(func(node): return node is Campfire).is_empty(),
		"inventory replacement invalidates foot placement before cost or publish")

func _check(value: bool, message: String) -> void:
	if not value:
		_case_failed = true
		print("FAIL %s %s" % [_case_name, message])

func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _structure(path: String) -> DestructibleStructure:
	var structure := load(path).instantiate() as DestructibleStructure
	structure.position = Vector2(100, 0)
	_host.add_child(structure)
	structure.set_physics_process(false)
	return structure

func _creature(id: String) -> CreatureBody:
	var data := load("res://creature/resources/%s.tres" % id) as CreatureResource
	var creature := data.scene.instantiate() as CreatureBody
	creature.setup(data, _seeded_rng())
	creature.can_wander = false
	creature.position = Vector2(50, 0)
	_host.add_child(creature)
	creature.set_physics_process(false)
	return creature

func _seeded_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 104729
	return rng

func _deployment_player() -> Player:
	var actor := load("res://character/player/player.tscn").instantiate() as Player
	_host.add_child(actor)
	actor.set_physics_process(false)
	actor.status.set_physics_process(false)
	(actor.get_node(^"Camera2D") as Camera2D).enabled = false
	var controller := actor.deploy_controller as DeployController
	controller.follow_mouse = false
	controller.set_physics_process(false)
	controller.entities_root = _host
	controller.effect_rng = _seeded_rng()
	actor.plant_controller.set_physics_process(false)
	return actor

func _fence_materials(actor: Player) -> Array[Item]:
	var bag := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_BAG)
	_check(actor.inventory.put_to_inventory(bag), "equip a container with capacity for both materials")
	var sticks := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_WOOD_STICKS) as NumberItem
	var piles := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_WOOD_PILES) as NumberItem
	sticks.number = 5
	piles.number = 3
	_check(actor.inventory.store_item(sticks) and actor.inventory.store_item(piles), "store the two owned material stacks")
	return [sticks, piles]

func _fence_choice(actor: Player, materials: Array[Item]) -> ItemActions.ItemAction:
	for choice in actor.inventory.item_actions.create_crafting_options(materials[0], materials[1]):
		if choice.name == &"Build fence":
			return choice
	_check(false, "paired menu includes Build fence")
	return null

func _fence_build(variant: int, reverse: bool, outcome: String) -> void:
	var actor := _deployment_player()
	var materials := _fence_materials(actor)
	var choices := materials.duplicate()
	if reverse:
		choices.reverse()
	var controller := actor.deploy_controller as DeployController
	var built: Array[Node2D] = []
	controller.deployed.connect(func(node): built.append(node))
	var choice := _fence_choice(actor, choices)
	if choice == null:
		return
	choice.action.call()
	_check(controller.state == DeployController.State.PREVIEW and actor.locks.allows(ControlLocks.MOVE)
		and not actor.locks.allows(ControlLocks.COMBAT | ControlLocks.ITEMS | ControlLocks.INTERACT), "preview permits movement and locks competing commands")
	if variant == 1:
		_check(controller.rotate(), "select vertical orientation")
	controller.set_preview_position(Vector2(50, 0))
	_check(controller.confirm(), "confirm available location")
	_check(actor.status.to_dict().action.duration == 3.0 and not actor.status.action_runner.interrupt_on_hit,
		"fence construction takes three seconds and continues on hit")
	_check(materials[0].number == 5 and materials[1].number == 3 and built.is_empty(), "starting leaves material stacks intact")
	actor.status.tick(2.9)
	_check(built.is_empty() and actor.status.action_runner.active, "no structure before deadline")
	if outcome == "cancel":
		_check(actor.cancel_current_action(), "shared cancel input can stop construction")
		actor.status.tick(0.2)
		_check(built.is_empty() and materials[0].number == 5 and materials[1].number == 3,
			"cancellation costs no materials")
	else:
		if outcome == "hit":
			actor.take_damage(DamageInfo.new(1.0, DamageInfo.Source.ZOMBIE))
			_check(actor.status.action_runner.active, "damage preserves ongoing construction")
		actor.status.tick(0.2)
		_check(built.size() == 1, "one structure appears at completion")
		if built.size() == 1:
			_check(built[0].get_parent() == _host and built[0].global_position == Vector2(50, 0)
				and built[0].scene_file_path == STRUCTURES["fence_h" if variant == 0 else "fence_v"], "correct scene orientation parent and position")
		_check(materials[0].number == 0 and materials[1].number == 2, "consume five sticks and one wood pile only")
		actor.status.tick(10.0)
		_check(built.size() == 1 and materials[1].number == 2, "completed action cannot charge twice")
	_check(controller.state == DeployController.State.IDLE and actor.locks.allows(ControlLocks.ALL), "release own construction state and locks")

func _placement_distance(variant: int, distance: float) -> void:
	var actor := _deployment_player()
	var entry := (actor.deploy_controller as DeployController).catalog.for_key(&"fence")
	var reason := PlacementRules.check(actor, entry, variant, Vector2(distance, 0))
	_check(reason == (&"too_far" if distance > 100.0 else &""), "inclusive one hundred pixel placement radius")

func _placement_overlap(variant: int, blocker: String) -> void:
	var actor := _deployment_player()
	var entry := (actor.deploy_controller as DeployController).catalog.for_key(&"fence")
	var expected: StringName = &""
	var position := Vector2(50, 0)
	if blocker == "own_body":
		position = Vector2.ZERO
		expected = &"player_overlap"
	else:
		var object: CollisionObject2D
		match blocker:
			"world":
				object = StaticBody2D.new()
				object.collision_layer = PhysicsLayers.WORLD
				expected = &"occupied"
			"player":
				object = CharacterBody2D.new()
				object.collision_layer = PhysicsLayers.PLAYER
				expected = &"player_overlap"
			"warm", "inactive_heat", "custom_heat":
				var heat := HeatSource.new()
				heat.is_warm_zone = blocker != "custom_heat"
				heat.active = blocker != "inactive_heat"
				object = heat
				if blocker == "warm":
					expected = &"warm_zone"
			_:
				object = Area2D.new()
				object.collision_layer = PhysicsLayers.ENVIRONMENT
		var shape := CollisionShape2D.new()
		var rectangle := RectangleShape2D.new()
		rectangle.size = Vector2(30, 30)
		shape.shape = rectangle
		object.add_child(shape)
		object.position = position
		_host.add_child(object)
	await _frames(2)
	_check(PlacementRules.check(actor, entry, variant, position) == expected, "specific world player or heat overlap policy")

func _deployment_source(variant: int, condition: String) -> void:
	var actor := _deployment_player()
	var materials := _fence_materials(actor)
	var controller := actor.deploy_controller as DeployController
	var built: Array[Node2D] = []
	var original_seconds := controller.catalog.for_key(&"fence").build_seconds
	controller.deployed.connect(func(node): built.append(node))
	_check(controller.start(controller.catalog.for_key(&"fence"), materials), "start placement with owned materials")
	if variant == 1:
		controller.rotate()
	controller.set_preview_position(Vector2(50, 0))
	_check(controller.confirm(), "start timed construction")
	match condition:
		"changed_material":
			materials[1].number = 2
		"replaced_data":
			_check(actor.inventory.replace_data(InventoryData.from_dict(actor.inventory.data.to_dict())), "replace with a distinct inventory tree")
		"actor_parent":
			var other := Node2D.new()
			_host.add_child(other)
			actor.reparent(other)
		"foreign_entities":
			var other := Node2D.new()
			add_child(other)
			controller.entities_root = other
			other.queue_free()
		"queued_entities":
			var target := Node2D.new()
			_host.add_child(target)
			controller.entities_root = target
			target.queue_free()
		"late_obstacle":
			var body := StaticBody2D.new()
			body.collision_layer = PhysicsLayers.WORLD
			body.position = Vector2(50, 0)
			var shape := CollisionShape2D.new()
			var rectangle := RectangleShape2D.new()
			rectangle.size = Vector2(50, 50)
			shape.shape = rectangle
			body.add_child(shape)
			_host.add_child(body)
			await _frames(2)
		"other_lock":
			actor.locks.set_locked(self, ControlLocks.ITEMS, true)
		"surface_rebound":
			controller.surface_query = func(_shape, _transform): return &""
		"catalog_changed":
			controller.catalog.for_key(&"fence").build_seconds = 1.0
	actor.status.tick(3.1)
	_check(built.is_empty() and materials[0].number == 5, "invalidated source context or completion position cannot spend materials")
	_check(materials[1].number == (2 if condition == "changed_material" else 3), "other material is preserved")
	if condition == "other_lock":
		_check(not actor.locks.allows(ControlLocks.ITEMS), "completion preserves an independent lock")
		actor.locks.remove_lock(self)
	_check(controller.state == DeployController.State.IDLE, "invalid completion ends controller state")
	controller.catalog.for_key(&"fence").build_seconds = original_seconds

func _deployment_menu_scope() -> void:
	var actor := _deployment_player()
	var other := _deployment_player()
	other.position = Vector2(300, 0)
	var materials := _fence_materials(actor)
	var foreign := _fence_materials(other)
	_check(other.inventory.item_actions.create_crafting_options(materials[0], foreign[1]).is_empty(), "paired menus reject foreign material even at matching slots")
	var context := actor.inventory.item_actions.create_context(_host)
	var stale: ItemActions.ItemAction
	for option in context.create_crafting_options(materials[0], materials[1]):
		if option.name == &"Build fence":
			stale = option
	context.release()
	if stale != null:
		stale.action.call()
	_check((actor.deploy_controller as DeployController).state == DeployController.State.IDLE, "released UI context rejects saved pair action")
	var choice := _fence_choice(actor, materials)
	actor.inventory.replace_data(InventoryData.from_dict(actor.inventory.data.to_dict()))
	if choice != null:
		choice.action.call()
	_check((actor.deploy_controller as DeployController).state == DeployController.State.IDLE, "old inventory generation rejects saved pair action")

func _deployment_cancel_locks() -> void:
	var actor := _deployment_player()
	var materials := _fence_materials(actor)
	var controller := actor.deploy_controller as DeployController
	_check(controller.start(controller.catalog.for_key(&"fence"), materials), "start preview")
	actor.locks.set_locked(self, ControlLocks.COMBAT, true)
	_check(controller.cancel(), "cancel preview")
	_check(not actor.locks.allows(ControlLocks.COMBAT) and actor.locks.allows(ControlLocks.MOVE | ControlLocks.ITEMS), "cancel releases only controller's flags")
	_check(materials[0].number == 5 and materials[1].number == 3, "preview cancellation has zero cost")
	actor.locks.remove_lock(self)

func _deployment_publication() -> void:
	var actor := _deployment_player()
	var materials := _fence_materials(actor)
	var controller := actor.deploy_controller as DeployController
	var notifications := [0]
	var entry := controller.catalog.for_key(&"fence")
	controller.start(entry, materials)
	controller.set_preview_position(Vector2(50, 0))
	_check(controller.confirm(), "start construction")
	materials[1].changed.connect(func():
		notifications[0] += 1
		_check(_host.get_children().any(func(node): return node is DestructibleStructure and node.global_position == Vector2(50, 0)), "inventory listener sees already published structure")
		_check(materials[0].number == 0 and materials[1].number == 2, "listener sees both committed costs")
		_check(not actor.inventory.consume_item(materials[1]), "notification cannot mutate inventory reentrantly")
		_check(not controller.start(entry, materials), "notification cannot start another placement"))
	actor.status.tick(3.1)
	_check(notifications[0] == 1, "one committed stack notification")

func _deployment_preview() -> void:
	var actor := _deployment_player()
	var materials := _fence_materials(actor)
	var controller := actor.deploy_controller as DeployController
	controller.start(controller.catalog.for_key(&"fence"), materials)
	controller.set_preview_position(Vector2(1000, 0), true)
	_check(controller.preview_position == Vector2(100, 0), "mouse position clamps to placement radius")
	_check(controller.refresh() == &"" and controller.ghost.modulate == Color(0, 1, 0, 1), "valid ghost is opaque green")
	for variant in range(2):
		var data := controller.catalog.for_key(&"fence").variants[variant]
		_check(not controller.ghost.centered and controller.ghost.offset == [Vector2(-28, -13), Vector2(-15, -35)][variant]
			and controller.ghost.hframes == 1 and controller.ghost.vframes == 1
			and controller.ghost.texture.get_size() == [Vector2(56, 25), Vector2(29, 67)][variant],
			"ghost uses the selected direction's display frame and origin")
		_check(data.footprint.get_rect().size == [Vector2(50, 10), Vector2(11, 51)][variant]
			and data.footprint_transform.origin == [Vector2(1, 5), Vector2(-3.5, 5.5)][variant], "occupancy uses the selected placement rectangle")
		controller.rotate()
	controller.set_preview_position(Vector2(101, 0))
	_check(controller.refresh() == &"too_far" and controller.ghost.modulate == Color(1, 0, 0, 0.5), "invalid ghost is half opaque red")
	_check(not controller.confirm() and materials[0].number == 5, "invalid placement does not start or charge")
	controller.cancel()

func _deployment_ui() -> void:
	var actor := _deployment_player()
	var other := _deployment_player()
	other.position = Vector2(300, 0)
	var materials := _fence_materials(actor)
	var foreign := _fence_materials(other)
	var ui := load("res://gui/inventory_ui.tscn").instantiate() as InventoryUI
	_host.add_child(ui)
	ui.setup(actor)
	ui.open_inventory()
	var controller := actor.deploy_controller as DeployController
	_check(controller.start(controller.catalog.for_key(&"fence"), materials) and not ui.is_open, "starting preview closes bound inventory")
	ui.visible = true
	_check(controller.state == DeployController.State.IDLE, "inventory reopen cancels preview")
	ui.setup(other)
	ui.open_inventory()
	_check(controller.start(controller.catalog.for_key(&"fence"), materials) and ui.is_open, "former player cannot close rebound inventory")
	controller.cancel()
	var current := other.deploy_controller as DeployController
	_check(current.start(current.catalog.for_key(&"fence"), foreign) and not ui.is_open, "new player's preview closes current inventory")
	current.cancel()
	ui.queue_free()

func _deployment_queries() -> void:
	var actor := _deployment_player()
	var controller := actor.deploy_controller as DeployController
	var entry := controller.catalog.for_key(&"fence")
	for reason in [&"map_edge", &"water"]:
		var query := func(_shape, _transform): return reason
		_check(PlacementRules.check(actor, entry, 0, Vector2(50, 0), 0.0, query) == reason, "surface query supplies a specific refusal")
	var restricted := func(_actor, _position): return true
	_check(PlacementRules.check(actor, entry, 0, Vector2(50, 0), 0.0, Callable(), restricted) == &"restricted_location", "special location can reject through explicit query")
	for invalid in [Vector2(INF, 0), Vector2(NAN, 0)]:
		_check(PlacementRules.check(actor, entry, 0, invalid) == &"invalid_context", "nonfinite target is rejected")

func _deployment_ground(surface: String) -> void:
	var ground := Ground.new()
	var layer := TileMapLayer.new()
	var water := TileMapLayer.new()
	layer.tile_set = load("res://environment/ground_terrain.tres")
	water.tile_set = layer.tile_set
	layer.position = Vector2(200, 100)
	layer.scale = Vector2(2, 2)
	water.transform = layer.transform
	_host.add_child(layer)
	_host.add_child(water)
	ground.ground_layer = layer
	ground.water_layer = water
	if surface != "missing":
		var tile := Vector2i(11, 6) if surface == "sand" else Vector2i(1, 1)
		layer.set_cell(Vector2i.ZERO, Ground.GROUND_SOURCE_ID, tile)
	if surface == "water":
		water.set_cell(Vector2i.ZERO, Ground.GROUND_SOURCE_ID, Vector2i(1, 1))
	var shape := RectangleShape2D.new()
	shape.size = Vector2(30, 30)
	var target := layer.to_global(Vector2(55, 30) if surface == "footprint_crosses_edge" else Vector2(30, 30))
	var expected: StringName = &"" if surface == "grass" else (&"water" if surface == "water" else &"map_edge")
	_check(ground.placement_surface_reason(shape, Transform2D(0.0, target)) == expected,
		"actual tile data respects transformed layers sand water missing cells and whole footprint")
	ground.free()

func _placement_building(variant: int, heat: float) -> void:
	var actor := _deployment_player()
	var building := load("res://environment/building/village_brown.tscn").instantiate() as Building
	building.indoor_heat = heat
	building.position = Vector2(500, 500)
	_host.add_child(building)
	var floor := building.global_transform * building.footprint_rect()
	actor.global_position = floor.get_center() - Vector2(60, 0)
	var entry := (actor.deploy_controller as DeployController).catalog.for_key(&"fence")
	await _frames(2)
	_check(PlacementRules.check(actor, entry, variant, floor.get_center()) == &"building_interior", "floor blocks placement even in a building without warmth")
	var outside := floor.end + Vector2(60, 60)
	actor.global_position = outside - Vector2(60, 0)
	await _frames(2)
	_check(PlacementRules.check(actor, entry, variant, outside) == &"", "location outside building footprint remains available")

func _move(creature: CreatureBody, direction: Vector2, count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		creature.move_along(direction, 240.0, 1.0 / 60.0)
		await get_tree().process_frame

func _structure_health(path: String) -> void:
	var structure := _structure(path)
	var health := structure.structure_health
	_check(structure.is_in_group(&"structure") and structure.collision_layer == PhysicsLayers.WORLD,
		"structure group and world collision layer")
	_check(health.health == 100.0, "configured fence health")
	for source in DamageInfo.Source.values():
		_check(health.from_dict({"health": 100.0}), "reset wounded health fixture")
		var info := DamageInfo.new(10.0, source)
		info.headshot_bonus = 500.0
		structure.take_damage(info)
		var loss := 5.0 if source in [DamageInfo.Source.BULLET, DamageInfo.Source.TRAP] else 10.0
		_check(health.health == 100.0 - loss, "damage source multiplier ignores headshot bonus")
	var saved := health.to_dict()
	for value in [-1, 101, NAN, INF, "1", true, null]:
		_check(not health.from_dict({"health": value}) and health.to_dict() == saved,
			"malformed health restore leaves state unchanged")
	for value in [0.0, -1.0, NAN, INF]:
		structure.take_damage(DamageInfo.new(value, DamageInfo.Source.BULLET))
		_check(health.to_dict() == saved, "nonpositive or nonfinite damage leaves state unchanged")
	var reentry := [true, true]
	health.health_changed.connect(func(_value: float):
		reentry[0] = health.from_dict({"health": 100.0})
		reentry[1] = health.take_damage(DamageInfo.new(5.0, DamageInfo.Source.BULLET)))
	structure.take_damage(DamageInfo.new(2.0, DamageInfo.Source.BULLET))
	_check(reentry == [false, false] and health.health == float(saved.health) - 1.0,
		"health notification rejects nested writes")

func _structure_destruction(path: String) -> void:
	var structure := _structure(path)
	var signals := [0]
	structure.structure_health.destroyed.connect(func(): signals[0] += 1)
	structure.take_damage(DamageInfo.new(1000.0, DamageInfo.Source.BULLET))
	structure.take_damage(DamageInfo.new(1000.0, DamageInfo.Source.BULLET))
	_check(structure.structure_health.health == 0.0 and signals[0] == 1, "lethal hits destroy once")
	var record := structure.to_dict()
	_check(record.scene == path and record.position == [100.0, 0.0] and record.health == {"health": 0.0}
		and record.destroyed and record.cleanup_remaining == 1.0, "structure snapshot records scene position health and cleanup")
	await _frames(2)
	_check(structure.collision_layer == 0 and structure.collision_mask == 0,
		"destroyed structure no longer blocks bodies or bullets")
	_check(structure.get_node(^"Sprite").frame == 1, "broken frame is visible")
	structure.advance(0.4)
	_check(is_equal_approx(structure.modulate.a, 0.6), "broken structure fades by remaining time")
	structure.advance(0.6)
	await _frames(2)
	_check(not is_instance_valid(structure), "broken structure removed after fade")

func _firer(player_shooter: bool) -> RangedFirer:
	var shooter: Node2D
	var firer: RangedFirer
	if player_shooter:
		var player := load("res://character/player/player.tscn").instantiate() as Player
		_host.add_child(player)
		player.set_physics_process(false)
		player.status.set_physics_process(false)
		firer = player.ranged_firer
	else:
		shooter = Node2D.new()
		_host.add_child(shooter)
		firer = load("res://combat/ranged_firer.tscn").instantiate() as RangedFirer
		firer.target_layers = PhysicsLayers.PLAYER
		shooter.add_child(firer)
	firer.set_physics_process(false)
	firer.roll_damage_spread = false
	firer.emits_noise = false
	firer.muzzle.position = Vector2.ZERO
	return firer

func _structure_source_scope(path: String) -> void:
	var structure := _structure(path)
	var other_world := Node2D.new()
	_host.add_child(other_world)
	var outsider := Node2D.new()
	other_world.add_child(outsider)
	structure.take_damage(DamageInfo.new(20.0, DamageInfo.Source.BULLET, outsider))
	structure.take_creature_contact(2.0, outsider)
	_check(structure.structure_health.health == 100.0, "foreign world rejects bullet and creature contact")
	var actor := Node2D.new()
	_host.add_child(actor)
	structure.take_damage(DamageInfo.new(20.0, DamageInfo.Source.BULLET, actor))
	_check(structure.structure_health.health == 90.0, "same world accepts damage")
	actor.queue_free()
	structure.take_damage(DamageInfo.new(20.0, DamageInfo.Source.BULLET, actor))
	_check(structure.structure_health.health == 90.0, "queued attacker rejects damage")

func _structure_bullet(path: String, player_shooter: bool) -> void:
	var structure := _structure(path)
	var firer := _firer(player_shooter)
	await _frames(2)
	_check(firer.fire_fixed(Vector2.RIGHT, 20.0, 0.0) == 1, "actual shot reports structure hit")
	_check(structure.structure_health.health == 90.0, "both shooter masks damage fence by half bullet")
	_check(firer.tracer.points[-1].x < 110.0, "shot stops at closest structure")

func _structure_contact(path: String, id: String, damage: float) -> void:
	var structure := _structure(path)
	var creature := _creature(id)
	_check(creature.resource.structure_damage == damage, "independent contact damage table")
	await _move(creature, Vector2.RIGHT, 15)
	_check(creature.global_position.x < 95.0, "structure blocks creature movement")
	_check(structure.structure_health.health == 100.0 - damage, "contact starts one damage event")
	await _move(creature, Vector2.RIGHT, 6)
	_check(structure.structure_health.health == 100.0 - damage, "continuous contact does not repeat damage")
	await _move(creature, Vector2.LEFT, 3)
	await _move(creature, Vector2.RIGHT, 6)
	_check(structure.structure_health.health == 100.0 - damage * 2.0, "leaving and recontacting damages again")

func _structure_charge(path: String) -> void:
	var structure := _structure(path)
	var tank := _creature("zed_tank")
	var target := Node2D.new()
	target.position = Vector2(200, 0)
	_host.add_child(target)
	tank.target = target
	tank.state_machine.set_state(&"Charge")
	await _move(tank, Vector2.RIGHT, 15)
	_check(structure.structure_health.is_destroyed(), "tank charge destroys fence on initial contact")

func _world_obstacle() -> void:
	var obstacle := WorldObstacle.new()
	obstacle.collision_layer = PhysicsLayers.WORLD
	obstacle.collision_mask = 0
	obstacle.position = Vector2(100, 0)
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(10, 30)
	shape.shape = rectangle
	obstacle.add_child(shape)
	_host.add_child(obstacle)
	var firer := _firer(false)
	await _frames(2)
	_check(firer.fire_fixed(Vector2.RIGHT, 20.0, 0.0) == 0 and obstacle.hit_count == 0,
		"ordinary world obstacle stops shot without structure damage")
	_check(firer.tracer.points[-1].x < 110.0, "ordinary obstacle remains bullet blocker")

func _health_restore() -> void:
	var structure := load(STRUCTURES.barricade_h).instantiate() as DestructibleStructure
	_check(structure.structure_health.from_dict({"health": 37.0}), "restore health before tree entry")
	_host.add_child(structure)
	structure.set_physics_process(false)
	_check(structure.structure_health.health == 37.0, "ready preserves restored health")
	_host.remove_child(structure)
	_host.add_child(structure)
	structure.take_damage(DamageInfo.new(10.0, DamageInfo.Source.BULLET))
	_check(structure.structure_health.health == 32.0, "reentry preserves health and damage connection")

func _queued_ancestor() -> void:
	var ancestor := Node2D.new()
	_host.add_child(ancestor)
	var structure := load(STRUCTURES.barricade_v).instantiate() as DestructibleStructure
	ancestor.add_child(structure)
	ancestor.queue_free()
	structure.take_damage(DamageInfo.new(10.0, DamageInfo.Source.BULLET))
	_check(structure.structure_health.health == 100.0, "queued ancestor rejects structure damage")

func _register_traps() -> void:
	var targets := {"zed_normal": 200.0, "zed_fast": 200.0, "zed_army": 200.0,
		"zed_tank": 200.0, "zed_buried": 0.0, "zed_shooter": 200.0,
		"zed_shooter_puncher": 200.0, "zed_screamer": 0.0, "wolf": 100.0,
		"deer": 0.0, "rabbit": 0.0, "crow": 0.0}
	for key in [&"bear_trap", &"landmine", &"claymore"]:
		for outcome in ["complete", "cancel", "hit"]:
			_add("trap_deploy_%s_%s" % [key, outcome], _trap_deploy.bind(key, outcome))
		for condition in ["changed_item", "replaced_data", "restricted", "actor_parent", "foreign_entities", "missing_rng"]:
			_add("trap_deploy_source_%s_%s" % [key, condition], _trap_deploy_source.bind(key, condition))
		for id in targets:
			_add("trap_contact_%s_%s" % [key, id], _trap_contact.bind(key, id, targets[id]))
		_add("trap_contact_%s_emerged_zombie" % key, _trap_contact.bind(key, "zed_buried", 200.0, true))
		for susceptible in [false, true]:
			_add("trap_contact_%s_npc_%s" % [key, susceptible], _trap_npc.bind(key, susceptible))
		_add("trap_contact_%s_player" % key, _trap_player.bind(key))
		_add("trap_contact_%s_world_and_parent_scope" % key, _trap_scope.bind(key))
		_add("trap_geometry_and_preview_%s" % key, _trap_geometry.bind(key))
		_add("trap_snapshot_%s" % key, _trap_restore.bind(key))
		for invalidation in ["trap_reparented", "target_reparented", "queued_parent", "reentrant_trigger"]:
			_add("trap_deferred_trigger_%s_%s" % [key, invalidation], _trap_deferred.bind(key, invalidation))
		for blocker in ["world", "player", "warm", "restricted", "map_edge", "water"]:
			_add("trap_placement_%s_%s" % [key, blocker], _trap_placement.bind(key, blocker))
		_add("trap_menu_%s_two_players_and_stale_context" % key, _trap_menu_scope.bind(key))
	_add("trap_bear_arm_delay_contact_start_and_single_use", _bear_arm)
	_add("trap_burst_batch_timing_direction_and_noise", _claymore_batches)
	_add("trap_burst_seeded_full_circle_and_unowned_damage", _landmine_burst)
	for difficulty in range(3):
		for armor in [false, true]:
			_add("trap_shrapnel_player_difficulty_%s_armor_%s" % [difficulty, armor], _shrapnel_player.bind(difficulty, armor))
	for path in STRUCTURES.values():
		_add("trap_shrapnel_structure_" + path.get_file().get_basename(), _shrapnel_structure.bind(path, 62.5))
	_add("trap_shrapnel_tent_full_damage", _shrapnel_structure.bind("res://deploy/tent.tscn", 225.0))
	_add("trap_shrapnel_world_occlusion_and_foreign_collider", _shrapnel_occlusion)

func _trap(key: StringName, at := Vector2(100, 0)) -> Trap:
	var trap := load("res://deploy/%s.tscn" % key).instantiate() as Trap
	_check(trap.configure(_seeded_rng()), "prepare per-trap random stream")
	trap.position = at
	_host.add_child(trap)
	trap.set_physics_process(false)
	return trap

func _trap_item(actor: Player, key: StringName) -> NumberItem:
	var resource := load("res://item/res/number_item/%s.tres" % key) as NumberItemResource
	var item := ItemCreator.create_from_resource(resource) as NumberItem
	item.number = 2
	_check(actor.inventory.put_to_inventory(ItemCreator.create_item_from_id(ItemTestIds.PROJECT_BAG)), "equip storage for trap kit")
	_check(actor.inventory.store_item(item), "store trap kit")
	return item

func _trap_deploy(key: StringName, outcome: String) -> void:
	var actor := _deployment_player()
	var item := _trap_item(actor, key)
	var controller := actor.deploy_controller as DeployController
	var entry := controller.catalog.for_key(key)
	var built: Array[Node2D] = []
	controller.deployed.connect(func(node): built.append(node))
	var choices := actor.inventory.item_actions.create_options(item)
	var action: ItemActions.ItemAction
	for choice in choices:
		if choice.name == &"Deploy":
			action = choice
	_check(action != null, "owned kit exposes deployment menu")
	if action == null:
		return
	action.action.call()
	if key != &"bear_trap":
		_check(controller.state == DeployController.State.PREVIEW, "explosives use mouse preview")
		controller.set_preview_position(Vector2(50, 0))
		_check(controller.confirm(), "confirm explosive position")
	else:
		_check(controller.state == DeployController.State.BUILDING, "bear trap starts at feet without preview")
	var seconds := 1.0 if key == &"bear_trap" else 0.5
	_check(actor.status.to_dict().action.duration == seconds, "deployment uses required duration")
	actor.status.tick(seconds - 0.01)
	_check(built.is_empty() and item.number == 2, "no world change or cost before completion")
	if outcome == "cancel":
		_check(controller.cancel(), "cancel timed placement")
	elif outcome == "hit":
		actor.take_damage(DamageInfo.new(1.0, DamageInfo.Source.TRAP))
		_check(actor.status.action_runner.active, "hit preserves timed placement")
	actor.status.tick(0.02)
	_check(item.number == (2 if outcome == "cancel" else 1), "completion consumes exactly one kit; cancellation consumes none")
	_check(built.size() == (0 if outcome == "cancel" else 1), "one scene published only on completion")
	if not built.is_empty():
		var placed := built[0] as Trap
		placed.set_physics_process(false)
		_check(placed != null and placed.global_position == (Vector2.ZERO if key == &"bear_trap" else Vector2(50, 0)), "kit maps to correct scene and position")
		_check(placed.armed == (key != &"bear_trap"), "bear trap begins unarmed; explosives arm immediately")
	_check(controller.state == DeployController.State.IDLE and actor.locks.allows(ControlLocks.ALL), "placement releases its control locks")

func _trap_deploy_source(key: StringName, condition: String) -> void:
	var actor := _deployment_player()
	var item := _trap_item(actor, key)
	var controller := actor.deploy_controller as DeployController
	var entry := controller.catalog.for_key(key)
	var built: Array[Node2D] = []
	controller.deployed.connect(func(node): built.append(node))
	_check(controller.start(entry, [item]), "start owned trap placement")
	if key != &"bear_trap":
		controller.set_preview_position(Vector2(50, 0))
		_check(controller.confirm(), "confirm initial available location")
	match condition:
		"changed_item": item.number = 1
		"replaced_data": actor.inventory.replace_data(InventoryData.new())
		"restricted": controller.restricted_query = func(_actor, _position): return true
		"actor_parent":
			var parent := Node2D.new()
			_host.add_child(parent)
			actor.reparent(parent)
		"foreign_entities":
			var parent := Node2D.new()
			_host.add_child(parent)
			controller.entities_root = parent
		"missing_rng": controller.effect_rng = null
	actor.status.tick(1.1)
	_check(built.is_empty(), "invalidated source, world, query or random stream refuses publication")
	if condition != "changed_item":
		_check(item.number == 2, "failure preserves kit cost")
	controller.cancel()

func _trap_contact(key: StringName, id: String, expected: float, emerged := false) -> void:
	var target := _creature(id)
	target.position = Vector2(-200, -200)
	if emerged:
		target.state_machine.set_state(&"Chase")
		target.collision_layer = PhysicsLayers.ENEMY
	var infos: Array[DamageInfo] = []
	target.damaged.connect(func(info, _lost): infos.append(info))
	var trap := _trap(key)
	trap.advance(3.0)
	var triggers := [0]
	trap.triggered.connect(func(_body): triggers[0] += 1)
	await _frames(2)
	target.position = trap.position + (Vector2(12, 0) if key == &"claymore" else Vector2.ZERO)
	await _frames(4)
	_check(triggers[0] == int(expected > 0.0), "physical contact triggers only susceptible living families")
	if expected > 0.0:
		_check(not infos.is_empty(), "trigger damages target")
		if not infos.is_empty():
			_check(infos[0].source == DamageInfo.Source.TRAP and (infos[0].amount == expected if key == &"bear_trap" else infos[0].amount >= 56.25 and infos[0].amount <= 94.0), "damage amount and trap source match target family")
		_check(not is_instance_valid(trap), "trap is consumed after one contact")
	else:
		_check(infos.is_empty() and is_instance_valid(trap) and not trap.has_triggered, "immune family leaves trap intact")

func _npc(at: Vector2, susceptible := true) -> TrapNpc:
	var npc := TrapNpc.new()
	npc.collision_layer = PhysicsLayers.ENEMY
	npc.collision_mask = 0
	npc.position = at
	npc.susceptible = susceptible
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 7.0
	shape.shape = circle
	npc.add_child(shape)
	_host.add_child(npc)
	return npc

func _trap_npc(key: StringName, susceptible: bool) -> void:
	var npc := _npc(Vector2(-200, -200), susceptible)
	var trap := _trap(key)
	trap.advance(3.0)
	await _frames(2)
	npc.position = trap.position + (Vector2(12, 0) if key == &"claymore" else Vector2.ZERO)
	await _frames(4)
	_check(npc.infos.is_empty() == not susceptible, "NPC opts in through explicit damage contract")
	if susceptible:
		_check(npc.infos[0].amount == 200.0 if key == &"bear_trap" else npc.infos[0].amount >= 56.0 and npc.infos[0].amount <= 94.0, "NPC trap damage")
		_check(npc.infos[0].source == DamageInfo.Source.TRAP, "NPC receives trap relation signal through damage source")

func _trap_player(key: StringName) -> void:
	var actor := _deployment_player()
	var trap := _trap(key)
	trap.advance(3.0)
	actor.position = trap.position + (Vector2(12, 0) if key == &"claymore" else Vector2.ZERO)
	await _frames(4)
	_check(not trap.try_trigger(actor) and not trap.has_triggered and actor.status.health == 100.0, "player overlap never directly triggers any trap")

func _trap_scope(key: StringName) -> void:
	var npc := _npc(Vector2(112, 0))
	var foreign := Node2D.new()
	_host.add_child(foreign)
	var trap := load("res://deploy/%s.tscn" % key).instantiate() as Trap
	trap.configure(_seeded_rng())
	trap.position = Vector2(100, 0)
	foreign.add_child(trap)
	trap.set_physics_process(false)
	trap.advance(3.0)
	_check(not trap.try_trigger(npc), "distinct world owners reject trigger despite shared physics space")
	foreign.queue_free()
	_check(not trap.try_trigger(npc), "queued ancestor rejects trigger synchronously")

func _trap_geometry(key: StringName) -> void:
	var actor := _deployment_player()
	var item := _trap_item(actor, key)
	var controller := actor.deploy_controller as DeployController
	var entry := controller.catalog.for_key(key)
	if key == &"bear_trap":
		_check(entry.placement == DeployableResource.Placement.AT_FEET and entry.variants[0].ghost_offset == Vector2(-6, -4), "bear trap origin and direct placement")
		return
	controller.start(entry, [item])
	controller.set_preview_position(Vector2(100, 0))
	_check(controller.refresh() == &"" and controller.ghost.modulate == Color(0, 1, 0, 1), "boundary preview valid and opaque green")
	var atlas := controller.ghost.texture as AtlasTexture
	_check(atlas.region == (Rect2(99, 52, 20, 20) if key == &"landmine" else Rect2(83, 1, 31, 49)), "preview uses complete designated atlas frame")
	_check(controller.ghost.offset == (Vector2(-10, -10) if key == &"landmine" else Vector2(-6, -25)), "preview retains designated frame origin")
	if key == &"claymore":
		for step in range(4):
			_check(controller.rotate(), "directional mine rotates")
			_check(Vector2.RIGHT.rotated(controller.placement_angle).is_equal_approx(Vector2.RIGHT.rotated(-PI / 2.0 * (step + 1))), "quarter turn follows selected orientation")
	else:
		_check(not controller.rotate(), "omnidirectional mine refuses rotation")
	controller.set_preview_position(Vector2(101, 0))
	_check(controller.refresh() == &"too_far" and controller.ghost.modulate == Color(1, 0, 0, 0.5), "outside boundary preview invalid and half red")
	controller.cancel()

func _trap_restore(key: StringName) -> void:
	var trap := _trap(key)
	trap.advance(1.0)
	var snapshot := trap.to_dict()
	_check(JSON.parse_string(JSON.stringify(snapshot)) is Dictionary, "state is JSON compatible")
	var restored := load("res://deploy/%s.tscn" % key).instantiate() as Trap
	_check(restored.from_dict(snapshot), "restore state before entering tree")
	_host.add_child(restored)
	restored.set_physics_process(false)
	_check(restored.arm_remaining == trap.arm_remaining and restored.armed == trap.armed, "ready preserves arming remainder")
	_check(not restored.from_dict(snapshot), "live restore refuses mutation")
	var bad := load("res://deploy/%s.tscn" % key).instantiate() as Trap
	for invalid in [-1.0, INF, NAN, 4.0]:
		var data := snapshot.duplicate(true)
		data.arm_remaining = invalid
		_check(not bad.from_dict(data), "bad remainder rejected without mutation")
	bad.free()

func _bear_arm() -> void:
	var npc := _npc(Vector2(-200, 0))
	var trap := _trap(&"bear_trap")
	var arms := [0]
	trap.armed_changed.connect(func(_armed):
		arms[0] += 1
		trap.advance(100.0))
	trap.advance(2.99)
	_check(not trap.armed and arms[0] == 0, "bear trap takes full three seconds to arm")
	npc.position = trap.position
	await _frames(3)
	_check(npc.infos.is_empty() and not trap.has_triggered, "unarmed contact cannot trigger")
	trap.advance(0.01)
	_check(trap.armed and arms[0] == 1, "one atomic armed notification")
	await _frames(3)
	_check(npc.infos.is_empty(), "arming does not invent a second contact-start event")
	_check(trap.try_trigger(npc) and not trap.try_trigger(npc), "first valid contact consumes trap synchronously")
	await _frames(3)
	_check(npc.infos.size() == 1 and npc.infos[0].amount == 200.0, "deferred resolution applies damage once")

func _burst(batches: PackedInt32Array, half_angle: float, at: Vector2, angle := 0.0) -> ShrapnelBurst:
	var burst := ShrapnelBurst.new()
	_check(burst.configure(_seeded_rng(), batches, 0.05, half_angle), "configure reusable shrapnel tool")
	burst.position = at
	burst.rotation = angle
	return burst

func _claymore_batches() -> void:
	var burst := _burst(PackedInt32Array([7, 6, 8]), PI / 2.0, Vector2.ZERO, -PI / 2.0)
	var batches: Array[Array] = []
	burst.batch_fired.connect(func(traces):
		batches.append(traces)
		burst.advance(1.0))
	_host.add_child(burst)
	burst.set_physics_process(false)
	_check(batches.size() == 1 and batches[0].size() == 7, "first seven rays fire immediately, notification cannot advance next batch")
	burst.advance(0.049)
	_check(batches.size() == 1, "second batch waits fifty milliseconds")
	burst.advance(0.0011)
	_check(batches.size() == 2 and batches[1].size() == 6, "second six rays at first interval")
	burst.advance(0.05)
	_check(batches.size() == 3 and batches[2].size() == 8, "third eight rays at second interval")
	for batch in batches:
		for ray in batch:
			_check(ray.angle >= -PI and ray.angle <= 0.0 and ray.range >= 75.0 and ray.range <= 225.0, "all directional rays within facing cone and range")
	var trap := _trap(&"claymore", Vector2(500, 0))
	var npc := _npc(Vector2(512, 0))
	var bus := NoiseBus.new()
	_host.add_child(bus)
	var noises: Array[float] = []
	bus.noise_emitted.connect(func(_position, radius): noises.append(radius))
	_check(trap.try_trigger(npc), "physical trigger starts directional explosion")
	await _frames(3)
	_check(noises == [1000.0], "directional mine raises one radius-1000 noise")

func _landmine_burst() -> void:
	var npc := _npc(Vector2.ZERO)
	await _frames(2)
	var burst := _burst(PackedInt32Array([24]), PI, Vector2.ZERO)
	var rays: Array[Dictionary] = []
	burst.batch_fired.connect(func(traces): rays.append_array(traces))
	_host.add_child(burst)
	burst.set_physics_process(false)
	_check(rays.size() == 24 and npc.infos.size() == 24, "origin-inside target receives all twenty-four rays")
	_check(npc.infos.all(func(info): return info.amount >= 56.0 and info.amount <= 94.0 and info.source == DamageInfo.Source.TRAP and not info.attacker is Player), "unowned shrapnel never credits a player")
	var directions := rays.map(func(ray): return ray.angle)
	_check(directions.any(func(angle): return angle < -PI / 2.0) and directions.any(func(angle): return angle > PI / 2.0), "omnidirectional mine includes backward rays")
	var second_target := _npc(Vector2(500, 0))
	await _frames(2)
	var second := _burst(PackedInt32Array([24]), PI, Vector2(500, 0))
	var repeated: Array[Dictionary] = []
	second.batch_fired.connect(func(traces): repeated.append_array(traces))
	_host.add_child(second)
	second.set_physics_process(false)
	_check(rays.map(func(ray): return [ray.angle, ray.range]) == repeated.map(func(ray): return [ray.angle, ray.range])
		and npc.infos.map(func(info): return info.amount) == second_target.infos.map(func(info): return info.amount), "same injected seed and target configuration give identical complete angles ranges and damage")
	var trap := _trap(&"landmine", Vector2(700, 0))
	var trigger := _npc(Vector2(700, 0))
	var bus := NoiseBus.new()
	_host.add_child(bus)
	var noises: Array[float] = []
	bus.noise_emitted.connect(func(_position, radius): noises.append(radius))
	_check(trap.try_trigger(trigger), "mine trigger starts omnidirectional burst")
	await _frames(3)
	_check(noises == [500.0], "landmine raises one radius-500 noise")

func _shrapnel_player(difficulty: int, armor: bool) -> void:
	var old := GameConfig.difficulty
	GameConfig.difficulty = difficulty
	var actor := _deployment_player()
	actor.position = Vector2(50, 14)
	if armor:
		var resource := load("res://item/res/gear/moto_helmet.tres") as GearResource
		if resource != null:
			_check(actor.inventory.put_to_inventory(ItemCreator.create_item_from_id(resource.id)), "equip bullet armor")
	var receiver := actor.status.damage_receiver
	receiver.rng.seed = 104729
	var worn := receiver.worn_armor()
	_check((worn > 0.0) == armor, "armor setup matches requested case")
	var hits: Array[DamageInfo] = []
	receiver.hit_taken.connect(func(info, _lost): hits.append(info))
	await _frames(2)
	var burst := _burst(PackedInt32Array([1]), 0.0, Vector2.ZERO)
	_host.add_child(burst)
	var base: float = [68.0, 70.0, 72.0][difficulty]
	_check(hits.size() == 1 and hits[0].source == DamageInfo.Source.BULLET and hits[0].amount == base, "shrapnel applies difficulty reduction and bullet semantics")
	var lost := 100.0 - actor.status.health
	_check(lost >= base - worn - 1.0 and lost <= base - worn + 1.0, "existing receiver applies armor and bullet jitter")
	GameConfig.difficulty = old

func _shrapnel_structure(path: String, expected: float) -> void:
	var structure := _structure(path)
	var y := -2.0 if path.contains("_h") else 1.0
	if structure is Tent:
		y = -7.0
	await _frames(2)
	var burst := _burst(PackedInt32Array([1]), 0.0, Vector2(50, y))
	_host.add_child(burst)
	_check(structure.structure_health.health == expected, "shrapnel damages deployed and template structures with configured multiplier")

func _shrapnel_occlusion() -> void:
	var blocker := WorldObstacle.new()
	blocker.collision_layer = PhysicsLayers.WORLD
	blocker.position = Vector2(25, 0)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(5, 100)
	shape.shape = rect
	blocker.add_child(shape)
	_host.add_child(blocker)
	var npc := _npc(Vector2(50, 0))
	await _frames(2)
	_host.add_child(_burst(PackedInt32Array([1]), 0.0, Vector2.ZERO))
	_check(npc.infos.is_empty() and blocker.hit_count == 0, "opaque ordinary world body stops rays without receiving structure damage")
	blocker.queue_free()
	await _frames(2)
	var foreign := Node2D.new()
	_host.add_child(foreign)
	var other := _npc(Vector2(25, 0))
	other.reparent(foreign)
	await _frames(2)
	_host.add_child(_burst(PackedInt32Array([1]), 0.0, Vector2.ZERO))
	_check(other.infos.is_empty() and npc.infos.size() == 1, "foreign collider is skipped without shielding local target")

func _trap_deferred(key: StringName, invalidation: String) -> void:
	var trap := _trap(key)
	trap.advance(3.0)
	var npc := _npc(trap.position + (Vector2(12, 0) if key == &"claymore" else Vector2.ZERO))
	var other := Node2D.new()
	_host.add_child(other)
	var called := [0]
	trap.triggered.connect(func(_target):
		called[0] += 1
		_check(not trap.try_trigger(npc), "trigger notification cannot consume twice"))
	_check(trap.try_trigger(npc) and trap.has_triggered and called[0] == 0, "accepted trigger is terminal before deferred effects")
	if invalidation == "trap_reparented":
		trap.reparent(other)
	elif invalidation == "target_reparented":
		npc.reparent(other)
	elif invalidation == "queued_parent":
		_host.queue_free()
	await _frames(4)
	if invalidation == "trap_reparented":
		_check(npc.infos.is_empty() and other.get_child_count() == 0, "consumed trap moved to another world cannot emit effects there")
	elif invalidation == "target_reparented":
		_check(npc.infos.is_empty(), "delayed damage cannot reach target moved to another world")
	elif invalidation == "reentrant_trigger":
		_check(not npc.infos.is_empty() and (npc.infos.size() == 1 if key == &"bear_trap" else true), "one accepted trigger resolves normally")

func _trap_placement(key: StringName, blocker: String) -> void:
	var actor := _deployment_player()
	var entry := actor.deploy_controller.get("catalog") as DeployableCatalog
	var data := entry.for_key(key)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(40, 40)
	var target := Vector2(60, 0)
	var surface: Callable
	var restricted: Callable
	var expected: StringName
	match blocker:
		"world":
			var body := StaticBody2D.new()
			body.collision_layer = PhysicsLayers.WORLD
			body.position = target
			var collision := CollisionShape2D.new()
			collision.shape = shape
			body.add_child(collision)
			_host.add_child(body)
			expected = &"occupied"
		"player":
			var second := _deployment_player()
			second.position = target
			expected = &"player_overlap"
		"warm":
			var heat := HeatSource.new()
			heat.is_warm_zone = true
			heat.position = target
			var collision := CollisionShape2D.new()
			collision.shape = shape
			heat.add_child(collision)
			_host.add_child(heat)
			expected = &"warm_zone"
		"restricted":
			restricted = func(_actor, _position): return true
			expected = &"restricted_location"
		"map_edge", "water":
			surface = func(_shape, _transform): return StringName(blocker)
			expected = StringName(blocker)
	await _frames(2)
	var reason := PlacementRules.check(actor, data, 0, target, 0.0, surface, restricted)
	var foot_rules_exempt := key == &"bear_trap" and blocker in ["world", "player", "warm", "map_edge", "water"]
	_check(reason == (&"" if foot_rules_exempt else expected), "preview kits enforce surface and blockers; foot kits retain only the location restriction")

func _trap_menu_scope(key: StringName) -> void:
	var actor := _deployment_player()
	var second := _deployment_player()
	second.position = Vector2(300, 0)
	var first_item := _trap_item(actor, key)
	var second_item := _trap_item(second, key)
	_check(second.inventory.item_actions.create_options(first_item).is_empty(), "foreign same-type kit cannot be offered to second player")
	var context := actor.inventory.item_actions.create_context(self)
	var choices := context.create_options(first_item)
	context.release()
	for choice in choices:
		if choice.name == &"Deploy":
			choice.action.call()
	_check((actor.deploy_controller as DeployController).state == DeployController.State.IDLE and first_item.number == 2, "old UI action cannot start placement")
	_check((second.deploy_controller as DeployController).can_start((second.deploy_controller as DeployController).catalog.for_key(key), [second_item]), "other player's owned kit remains independently usable")

func _register_planting() -> void:
	var cases := load("res://dev_res/verify/gameplay_planting.gd").new() as Node
	add_child(cases)
	cases.register(self)
