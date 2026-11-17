extends Node

const DEPLOYMENTS := {
	"fence": [["number_item/wood_sticks", "number_item/wood_piles"], [5, 1], 3.0, ["fence_h", "fence_v"]],
	"campfire": [["number_item/campfire_kit"], [1], 3.0, ["campfire"]],
	"tent": [["gear/civilian_tent"], [1], 5.0, ["tent"]],
	"bear_trap": [["number_item/bear_trap"], [1], 1.0, ["bear_trap"]],
	"landmine": [["number_item/landmine"], [1], 0.5, ["landmine"]],
	"claymore": [["number_item/claymore"], [1], 0.5, ["claymore"]],
	"barbed_wire": [["number_item/barbed_wire"], [1], 3.0, ["barbed_wire_h", "barbed_wire_v"]],
}
const CREATURES := ["zed_normal", "zed_fast", "zed_army", "zed_buried", "zed_shooter",
	"zed_shooter_puncher", "zed_screamer", "zed_tank", "wolf", "deer", "rabbit"]

var _suite: Node
var _host: Node2D:
	get: return _suite._host

func register(suite: Node) -> void:
	_suite = suite
	for source in [DamageInfo.Source.BULLET, DamageInfo.Source.MELEE]:
		for broken in [false, true]:
			_add("contracts_tent_damage_%s_%s" % [source, broken], _tent_hit.bind(source, broken))
	for key in DEPLOYMENTS:
		for index in DEPLOYMENTS[key][3].size():
			_add("contracts_catalog_%s_%s" % [key, index], _catalog.bind(key, index))
	for id in CREATURES:
		_add("contracts_shrapnel_damage_" + id, _shrapnel.bind(id))
	_add("contracts_shrapnel_npc_damage", _shrapnel_npc)
	_add("contracts_action_audio_two_players", _audio)
	_add("contracts_ground_sand_overlay", _sand)
	_add("contracts_wire_multiple_contacts", _wire_contacts)
	_add("contracts_wire_adjacent_movement", _wire_movement)
	_add("contracts_wire_last_contact_lifetime", _wire_lifetime)
	_add("contracts_preview_geometry", _geometry)
	_add("contracts_preview_foot_clearance", _foot_clearance)
	_add("contracts_case_names_describe_features", _case_names)
	_add("contracts_bear_armed_feedback_owner", _bear_feedback)
	_add("contracts_trigger_notification_committed", _trigger_publication)
	_add("contracts_claymore_notification_and_damage_batches", _claymore_notification)
	_add("contracts_structure_component_world_and_notification", _structure_publication)
	_add("contracts_ignite_notification_committed", _ignite_publication)
	_add("contracts_deployment_entities_parent", _entities_parent)
	for key in ["campfire", "bear_trap"]:
		_add("contracts_shore_foot_placement_" + key, _shore_placement.bind(key))
	for parent_scene in [false, true]:
		_add("contracts_campfire_retained_reentry_%s" % parent_scene, _campfire_reentry.bind(parent_scene))

func _add(name: String, callback: Callable) -> void:
	_suite._add(name, callback)

func _check(value: bool, message: String) -> void:
	_suite._check(value, message)

func _shore_placement(key: String) -> void:
	var ground := load("res://environment/ground.tscn").instantiate() as Ground
	ground.map_seed = 1
	ground.auto_render_decoration = false
	_host.add_child(ground)
	var actor: Player = _suite._deployment_player()
	actor.position = Vector2(30, 16290)
	var sand_cell := ground.sand_layer.local_to_map(ground.sand_layer.to_local(actor.position))
	_check(ground.sand_layer.get_cell_source_id(sand_cell) >= 0
		and ground.water_layer.get_cell_source_id(ground.water_layer.local_to_map(ground.water_layer.to_local(actor.position))) < 0,
		"real shore fixture is visible sand without water")
	var controller := actor.deploy_controller as DeployController
	controller.surface_query = ground.placement_surface_reason
	var kit: NumberItem = _suite._owned_number(actor, load("res://item/res/number_item/%s.tres" % ("campfire_kit" if key == "campfire" else key)))
	var built: Array[Node2D] = []
	controller.deployed.connect(func(node): built.append(node); node.set_physics_process(false))
	var choice: ItemActions.ItemAction = _suite._menu_choice(actor, kit, &"Deploy")
	_check(choice != null, "shore actor has the actual kit menu")
	if choice != null: choice.action.call()
	_check(actor.status.action_runner.active and kit.number == 1, "shore foot deployment starts without charging early")
	actor.status.tick(3.01 if key == "campfire" else 1.01)
	_check(built.size() == 1 and kit.number == 0, "shore kit completes through the shared clock and charges exactly once")
	_check(ground.planting_surface_reason(actor.position) == &"map_edge", "same sand shore remains unsuitable for planting")
	for entry in controller.catalog.entries:
		if entry.placement != DeployableResource.Placement.PREVIEW: continue
		for index in entry.variants.size():
			var position := actor.position + Vector2(0, 65)
			_check(PlacementRules.check(actor, entry, index, position, 0.0, ground.placement_surface_reason) == &"map_edge",
				"every preview variant still rejects shore edge placement")

func _campfire_reentry(parent_scene: bool) -> void:
	var retained_parent := Node2D.new()
	_host.add_child(retained_parent)
	var fire: Campfire = _suite._campfire(Vector2.ZERO, retained_parent)
	_check(fire.ignite(), "ignite a real campfire before retaining it")
	fire.advance(5.0)
	get_tree().paused = true
	var paused_snapshot := fire.to_dict()
	fire.advance(5.0)
	await _frames(2)
	_check(fire.to_dict() == paused_snapshot, "paused campfire retains its burn budget")
	get_tree().paused = false
	fire.advance(1.0)
	_check(fire.burn_remaining == 174.0 and fire.heat_source.active and fire.sound.playing,
		"resumed campfire advances with heat and loop audio")
	var retained: Node = retained_parent if parent_scene else fire
	var parent := retained.get_parent()
	var snapshot := fire.to_dict()
	parent.remove_child(retained)
	fire.advance(5.0)
	_check(fire.to_dict() == snapshot and not fire.heat_source.active and not fire.sound.playing,
		"detached campfire stops heat and audio without spending fuel")
	parent.add_child(retained)
	fire.set_physics_process(false)
	_check(fire.is_available(true) and fire.heat_source.active and fire.light.enabled and fire.sound.playing,
		"retained campfire immediately restores heat light and loop audio on reentry")
	_check(fire.to_dict() == snapshot, "reentry does not consume fuel or replenish charges")
	fire.advance(1.0)
	_check(fire.burn_remaining == 173.0, "reentered campfire continues the preserved countdown")

func _frames(count: int) -> void:
	await _suite._frames(count)

func _tent_hit(source: DamageInfo.Source, broken: bool) -> void:
	var actor: Player = _suite._deployment_player()
	var item: Gear = _suite._equipped_tent(actor)
	if broken:
		item.durability = 1.0
	var controller := actor.deploy_controller as DeployController
	actor.inventory.put_to_inventory(ItemCreator.create_from_resource(load("res://item/res/ranged_weapon/akm.tres")))
	actor.weapon_hands.set_held(PlayerInventory.EquipmentType.MAIN_WEAPON)
	var built: Array[Node2D] = []
	controller.deployed.connect(func(node): built.append(node))
	_check(controller.start(controller.catalog.for_key(&"tent"), [item]), "equipped tent starts preview")
	controller.set_preview_position(Vector2(50, 0))
	_check(controller.confirm(), "tent confirmation starts the clock")
	actor.damage_receiver.rng.seed = 2
	actor.take_damage(DamageInfo.new(1.0, source))
	_check(actor.status.health > 0.0 and item.durability < (1.0 if broken else 73.0), "real incoming hit wears the equipped tent")
	if not broken:
		_check(actor.status.action_runner.active, "surviving damage keeps construction active")
		var sources: Dictionary = actor.inventory.item_actions.pending_action_sources()
		_check(sources.get("0", {}).get("item_state") == item.to_dict(), "pending source snapshot preserves current damaged durability")
	actor.status.tick(5.01)
	_check(built.size() == int(not broken), "usable damaged tent completes; broken tent cannot deploy")
	_check(controller.state == DeployController.State.IDLE and actor.locks.allows(ControlLocks.ALL), "both damage outcomes release action locks")
	if not broken:
		_check(item.consumed and actor.inventory.equipment_slots[PlayerInventory.EquipmentType.BACKPACK] == null, "completion consumes the same equipped instance")

func _catalog(key: String, index: int) -> void:
	var actor: Player = _suite._deployment_player()
	var expected: Array = DEPLOYMENTS[key]
	var controller := actor.deploy_controller as DeployController
	var entry := controller.catalog.for_key(StringName(key))
	_check(controller.catalog.entries.size() == 7 and entry != null, "catalog has all seven deployment capabilities")
	if entry == null:
		return
	_check(entry.build_seconds == expected[2] and entry.components.size() == expected[0].size()
		and entry.variants.size() == expected[3].size(), "catalog timing and complete materials and variants are independent expectations")
	var items: Array[Item] = []
	if key != "tent":
		actor.inventory.put_to_inventory(ItemCreator.create_from_resource(load("res://item/res/gear/bag.tres")))
	for material_index in expected[0].size():
		var resource := load("res://item/res/%s.tres" % expected[0][material_index]) as ItemResource
		var item := ItemCreator.create_from_resource(resource)
		if item is NumberItem:
			item.number = expected[1][material_index]
		_check(entry.ingredient_for(resource) != null and entry.ingredient_for(resource).quantity == expected[1][material_index], "material resource and quantity match the kit contract")
		_check(actor.inventory.put_to_inventory(item) if item is Gear else actor.inventory.store_item(item), "own independent deployment input")
		items.append(item)
	var built: Array[Node2D] = []
	controller.deployed.connect(func(node): built.append(node); node.set_physics_process(false))
	_check(controller.start(entry, items), "public deployment accepts the named materials")
	if entry.placement == DeployableResource.Placement.PREVIEW:
		if index > 0:
			controller.rotate()
		controller.set_preview_position(Vector2(75, 0))
		_check(controller.confirm(), "confirm selected variant")
	actor.status.tick(expected[2] - 0.01)
	_check(built.is_empty(), "independent deadline does not publish early")
	actor.status.tick(0.02)
	_check(built.size() == 1, "one deployment completes")
	if not built.is_empty():
		_check(built[0].scene_file_path == "res://deploy/%s.tscn" % expected[3][index], "named kit publishes the independently expected scene")
		if built[0] is Trap:
			_check(built[0].kind == {"bear_trap": 0, "landmine": 1, "claymore": 2}[key], "trap kind matches the selected kit")
	for item in items:
		_check(item.number == 0 if item is NumberItem else item.consumed, "all independent costs commit exactly once")

func _shrapnel(id: String) -> void:
	var target: CreatureBody = _suite._creature(id)
	target.position = Vector2(30, 0)
	if id == "zed_buried":
		target.state_machine.set_state(&"Chase")
		target.collision_layer = PhysicsLayers.ENEMY
	var amounts: Array[float] = []
	target.damaged.connect(func(info, _lost): amounts.append(info.amount))
	await _frames(2)
	var expected := _expected_shard_damage(104729, id == "wolf")
	var burst: ShrapnelBurst = _suite._burst(PackedInt32Array([1]), 0.0, target.position)
	_host.add_child(burst)
	burst.set_physics_process(false)
	_check(amounts.size() == 1 and is_equal_approx(amounts[0], expected), "fixed injected stream produces the independently rolled target damage")
	_check(expected >= 56.25 and expected <= 94.0 and not is_equal_approx(expected, 75.0), "chosen stream distinguishes variable damage from a fixed base")

func _expected_shard_damage(seed_value: int, fractional: bool) -> float:
	var parent := RandomNumberGenerator.new()
	parent.seed = seed_value
	var random := RandomNumberGenerator.new()
	random.seed = parent.randi()
	random.randf_range(0.0, 0.0)
	random.randf_range(75.0, 225.0)
	var amount := 75.0 + random.randf_range(-18.75, 18.75)
	return amount if fractional else roundf(amount)

func _shrapnel_npc() -> void:
	var target: CharacterBody2D = _suite._npc(Vector2.ZERO)
	await _frames(2)
	var burst: ShrapnelBurst = _suite._burst(PackedInt32Array([1]), 0.0, Vector2.ZERO)
	_host.add_child(burst)
	_check(target.infos.size() == 1 and target.infos[0].amount == _expected_shard_damage(104729, false), "NPC bullet-family damage is rolled and rounded")

func _playing(actor: Node, file_name: String) -> Array[AudioStreamPlayer2D]:
	var result: Array[AudioStreamPlayer2D] = []
	for child in actor.get_children():
		if child is AudioStreamPlayer2D and child.stream is AudioStreamOggVorbis and child.playing \
				and child.stream.packet_sequence == (load("res://asset/media/action/" + file_name) as AudioStreamOggVorbis).packet_sequence \
				and not child.stream.loop:
			result.append(child)
		result.append_array(_playing(child, file_name))
	return result

func _audio() -> void:
	var first: Player = _suite._deployment_player()
	var second: Player = _suite._deployment_player()
	second.position = Vector2(300, 0)
	var item: Gear = _suite._equipped_tent(first)
	var tent_items: Array[Item] = [item]
	first.deploy_controller.start(first.deploy_controller.catalog.for_key(&"tent"), tent_items)
	first.deploy_controller.set_preview_position(Vector2(50, 0))
	_check(_playing(first, "tentpack.ogg").is_empty(), "preview does not play build audio")
	first.deploy_controller.confirm()
	_check(_playing(first, "tentpack.ogg").size() == 1 and _playing(second, "tentpack.ogg").is_empty(), "tent action audio belongs to its actor")
	first.cancel_current_action()
	_check(_playing(first, "tentpack.ogg").is_empty(), "cancelling stops tent audio")
	_suite._campfire(second.position + Vector2(0, 10))
	var matches: NumberItem = _suite._owned_number(second, load("res://item/res/number_item/matches.tres"), 2)
	await _frames(2)
	var choice: ItemActions.ItemAction = _suite._menu_choice(second, matches, &"Light")
	_check(choice != null, "light menu is available")
	if choice != null:
		choice.action.call()
	_check(_playing(second, "match_burn.ogg").size() == 1 and _playing(first, "match_burn.ogg").is_empty(), "match audio plays during the owning actor's light action")
	second.cancel_current_action()
	_check(_playing(second, "match_burn.ogg").is_empty() and matches.number == 2, "cancel stops match sound without cost")

func _sand() -> void:
	var ground := load("res://environment/ground.tscn").instantiate() as Ground
	ground.map_seed = 1
	ground.auto_render_decoration = false
	_host.add_child(ground)
	var sand := ground.get_node(^"SandLayer") as TileMapLayer
	var position := Vector2.INF
	for cell in sand.get_used_cells():
		var candidate := sand.to_global(sand.map_to_local(cell))
		var tile := ground.ground_layer.get_cell_tile_data(ground.ground_layer.local_to_map(ground.ground_layer.to_local(candidate)))
		if tile != null and tile.has_custom_data(&"tillable") and tile.get_custom_data(&"tillable") == true \
				and ground.water_layer.get_cell_source_id(ground.water_layer.local_to_map(ground.water_layer.to_local(candidate))) < 0:
			position = candidate
			break
	_check(position.is_finite(), "real generated sand overlaps usable underlying soil")
	if not position.is_finite():
		return
	_check(ground.planting_surface_reason(position) == &"map_edge", "visible sand overlay rejects underlying grass")
	var shape := RectangleShape2D.new()
	shape.size = Vector2(2, 2)
	_check(ground.placement_surface_reason(shape, Transform2D(0.0, position)) == &"map_edge", "deployment footprint checks real edge coverage")
	var actor: Player = _suite._deployment_player()
	actor.position = position
	actor.inventory.put_to_inventory(ItemCreator.create_from_resource(load("res://item/res/gear/bag.tres")))
	actor.inventory.put_to_inventory(ItemCreator.create_from_resource(load("res://item/res/melee_weapon/shovel.tres")))
	actor.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
	var fruit: NumberItem = _suite._owned_number(actor, load("res://item/res/status_item/tomato.tres"), 2)
	actor.plant_controller.entities_root = _host
	actor.plant_controller.soil_query = ground.planting_surface_reason
	_check(not actor.plant_controller.start(fruit) and fruit.number == 2, "real actor cannot spend a tomato planting on visible sand")
	for path in ["craft/tomato_seeds_pack", "craft/pepper_seeds_pack", "craft/zucchini_seeds_pack",
			"status_item/tomato", "status_item/bell_pepper", "status_item/zucchini"]:
		var planter: Player = _suite._deployment_player()
		planter.position = position
		planter.inventory.put_to_inventory(ItemCreator.create_from_resource(load("res://item/res/gear/bag.tres")))
		planter.inventory.put_to_inventory(ItemCreator.create_from_resource(load("res://item/res/melee_weapon/shovel.tres")))
		planter.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
		planter.plant_controller.entities_root = _host
		planter.plant_controller.soil_query = ground.planting_surface_reason
		var source := ItemCreator.create_from_resource(load("res://item/res/%s.tres" % path))
		_check(planter.inventory.store_item(source) and Item.is_live(source), "own each named planting source on real generated sand")
		var before := source.to_dict()
		_check(not planter.plant_controller.start(source) and source.to_dict() == before,
			"every seed pack and fruit remains unspent on real sand-covered soil")

func _wire_contacts() -> void:
	var actor: Player = _suite._deployment_player()
	var first: BarbedWire = _suite._wire(0, Vector2.ZERO)
	var second: BarbedWire = _suite._wire(0, Vector2(0, 12))
	_check(first.try_contact(actor), "first contact commits")
	actor.speed_modifiers.advance(0.4)
	actor.position = second.position
	_check(second.try_contact(actor) and actor.speed_modifiers.slow_factor() == 0.0625, "two active wire contacts multiply to one sixteenth")
	actor.speed_modifiers.advance(0.61)
	_check(actor.speed_modifiers.slow_factor() == 0.25, "first deadline removes only its multiplier")
	second.release_contact(actor)
	_check(second.try_contact(actor) and actor.speed_modifiers.slow_factor() == 0.0625, "same wire reentry retains both unexpired contacts")
	actor.speed_modifiers.advance(0.4)
	_check(actor.speed_modifiers.slow_factor() == 0.25, "reentry does not refresh the previous deadline")
	actor.speed_modifiers.advance(0.61)
	_check(actor.speed_modifiers.slow_factor() == 1.0, "all independent contact timers restore base speed")

func _wire_movement() -> void:
	var actor: Player = _suite._deployment_player()
	actor.position = Vector2(0, -24)
	var first: BarbedWire = _suite._wire(0, Vector2.ZERO)
	var second: BarbedWire = _suite._wire(0, Vector2(0, 12))
	var contacts: Array[float] = []
	first.touched.connect(func(_target): contacts.append(actor.speed_modifiers.slow_factor()))
	second.touched.connect(func(_target): contacts.append(actor.speed_modifiers.slow_factor()))
	actor.set_physics_process(true)
	Input.action_press(&"move_down")
	for frame in 80:
		await _frames(1)
		if contacts.size() >= 2:
			break
	Input.action_release(&"move_down")
	actor.set_physics_process(false)
	_check(contacts == [0.25, 0.0625], "real movement through nonoverlapping adjacent wires compounds slowdown")
	print("WIRE_CONTACTS=%s HEALTH=%s,%s" % [contacts, first.structure_health.health, second.structure_health.health])
	_check(first.structure_health.health == 49.0 and second.structure_health.health == 49.0, "each physical contact wears its own segment once")

func _wire_lifetime() -> void:
	var actor: Player = _suite._deployment_player()
	var wire: BarbedWire = _suite._wire(0, Vector2.ZERO, 1.0)
	wire.set_physics_process(false)
	_check(wire.try_contact(actor) and not wire.try_contact(actor), "last contact is terminal and cannot wear twice")
	await _frames(2)
	_check(is_instance_valid(wire), "exhausted wire remains until last contact wait completes")
	if is_instance_valid(wire):
		wire.advance(0.99)
		_check(not wire.is_queued_for_deletion(), "wire lifetime includes full last-contact second")
		wire.advance(0.02)
		print("WIRE_LIFETIME health=%s remaining=%s queued=%s" % [wire.structure_health.health, wire.to_dict().cleanup_remaining, wire.is_queued_for_deletion()])
		_check(wire.is_queued_for_deletion(), "wire disappears after contact wait")

func _geometry() -> void:
	var catalog := load("res://deploy/deployables.tres") as DeployableCatalog
	var expected := {"fence": [[Vector2(56, 25), Vector2(-28, -13), Vector2(50, 10), Vector2(1, 5)],
		[Vector2(29, 67), Vector2(-15, -35), Vector2(11, 51), Vector2(-3.5, 5.5)]],
		"landmine": [[Vector2(20, 20), Vector2(-10, -10), Vector2(20, 10), Vector2(0, 5)]],
		"claymore": [[Vector2(31, 49), Vector2(-6, -25), Vector2(37, 48), Vector2(10.5, -1)]]}
	for key in expected:
		for index in expected[key].size():
			var variant := catalog.for_key(key).variants[index]
			var row: Array = expected[key][index]
			_check(variant.ghost_texture.get_size() / Vector2(variant.ghost_hframes, variant.ghost_vframes) == row[0]
				and variant.ghost_offset == row[1], "display frame and origin match independent geometry")
			_check(variant.footprint is RectangleShape2D and variant.footprint.get_rect().size == row[2]
				and variant.footprint_transform.origin == row[3], "placement footprint is independent of real collision shape")
	var actor: Player = _suite._deployment_player()
	actor.position = Vector2(0, -70)
	var obstacle: DestructibleStructure = _suite._structure("res://environment/objects/barricade_h.tscn")
	obstacle.position = Vector2.ZERO
	await _frames(2)
	_check(PlacementRules.check(actor, catalog.for_key(&"landmine"), 0, Vector2(0, 9)) == &"", "mine's upper display pixels do not enlarge occupied footprint")

func _bear_feedback() -> void:
	var actor: Player = _suite._deployment_player()
	var other: Player = _suite._deployment_player()
	other.position = Vector2(300, 0)
	var messages: Array[String] = []
	var foreign_messages: Array[String] = []
	var ui := load("res://gui/inventory_ui.tscn").instantiate() as InventoryUI
	_host.add_child(ui)
	ui.setup(actor)
	actor.message_requested.connect(func(message, _tone): messages.append(message))
	other.message_requested.connect(func(message, _tone): foreign_messages.append(message))
	var item: NumberItem = _suite._owned_number(actor, load("res://item/res/number_item/bear_trap.tres"), 1)
	var built: Array[Node2D] = []
	actor.deploy_controller.deployed.connect(func(node): built.append(node); node.set_physics_process(false))
	var trap_items: Array[Item] = [item]
	actor.deploy_controller.start(actor.deploy_controller.catalog.for_key(&"bear_trap"), trap_items)
	actor.status.tick(1.01)
	_check(built.size() == 1 and messages.is_empty(), "placement precedes armed feedback")
	if built.is_empty():
		return
	var trap := built[0] as Trap
	ui.setup(other)
	trap.advance(2.99)
	_check(messages.is_empty(), "no success message before the arm deadline")
	trap.advance(0.02)
	trap.advance(5.0)
	_check(messages == ["Beartrap planted."] and foreign_messages.is_empty(), "armed feedback goes once to the placing actor across UI rebinding")

func _foot_clearance() -> void:
	var actor: Player = _suite._deployment_player()
	var catalog := load("res://deploy/deployables.tres") as DeployableCatalog
	await _frames(2)
	_check(PlacementRules.check(actor, catalog.for_key(&"fence"), 0, actor.global_position) == &"player_overlap", "foot clearance includes the complete preview placement probe")
	_check(PlacementRules.check(actor, catalog.for_key(&"fence"), 0, actor.global_position + Vector2(0, 6)) == &"", "placement just beyond the foot probe remains valid")

func _case_names() -> void:
	for entry in _suite._cases:
		_check(not "original" in entry.name, "case names describe the covered feature")

func _trigger_publication() -> void:
	for key in [&"bear_trap", &"landmine", &"claymore"]:
		var at := Vector2(100 if key == &"bear_trap" else (400 if key == &"landmine" else 700), 0)
		var trap: Trap = _suite._trap(key, at)
		trap.advance(3.0)
		var target: CharacterBody2D = _suite._npc(trap.position)
		var committed: Array[bool] = []
		trap.triggered.connect(func(_target): committed.append(not target.infos.is_empty() and trap.has_triggered); _check(not trap.try_trigger(target), "success listener cannot retrigger"))
		_check(trap.try_trigger(target), "target accepts a new trigger")
		_check(committed.is_empty(), "accepted trigger waits for deferred effect commit before success notification")
		await _frames(3)
		_check(committed == [true], "success listener observes already committed target damage")

func _claymore_notification() -> void:
	var trap: Trap = _suite._trap(&"claymore", Vector2(100, 0))
	trap.monitoring = false
	var target: CharacterBody2D = _suite._npc(trap.position)
	var bus := NoiseBus.new()
	_host.add_child(bus)
	var noises: Array[float] = []
	bus.noise_emitted.connect(func(_position, radius): noises.append(radius))
	var bursts: Array[ShrapnelBurst] = []
	var notifications := [0]
	trap.triggered.connect(func(_target):
		notifications[0] += 1
		for node in _host.get_children():
			if node is ShrapnelBurst:
				node.set_physics_process(false)
				bursts.append(node)
		_check(target.infos.size() == 7 and bursts.size() == 1 and bursts[0].to_dict().next_batch == 1,
			"trigger notification observes exactly seven hits and one committed batch")
		_check(noises == [1000.0] and trap.has_triggered, "trigger notification observes one committed noise and terminal trap"), CONNECT_ONE_SHOT)
	await _frames(2)
	_check(trap.try_trigger(target), "real overlapping target accepts the directional mine")
	await _frames(2)
	_check(notifications[0] == 1 and bursts.size() == 1, "one trigger notification publishes one persistent burst")
	if bursts.is_empty(): return
	var burst := bursts[0]
	burst.advance(0.049)
	_check(target.infos.size() == 7 and burst.to_dict().next_batch == 1, "no later damage before fifty milliseconds")
	burst.advance(0.0011)
	_check(target.infos.size() == 13 and burst.to_dict().next_batch == 2, "second six hits settle at the first interval")
	burst.advance(0.05)
	_check(target.infos.size() == 21 and burst.to_dict().next_batch == 3, "last eight hits settle at the second interval")
	_check(notifications[0] == 1 and noises == [1000.0], "later batches do not emit another trap trigger or noise")

func _structure_publication() -> void:
	var tent: Tent = _suite._tent()
	var seen: Array[bool] = []
	var callback := func(health):
		if health <= 0.0:
			seen.append(not tent.heat_source.active and not tent.roof.visible and tent.ruins.visible
				and not tent.shelter.is_in_group(&"loot_cull_shelter"))
	tent.structure_health.health_changed.connect(callback)
	var foreign := Node2D.new()
	add_child(foreign)
	_check(not tent.structure_health.take_damage(DamageInfo.new(10.0, DamageInfo.Source.BULLET, foreign))
		and tent.structure_health.health == 300.0, "component entry rejects foreign attacker without relying on host wrapper")
	foreign.queue_free()
	tent.take_damage(DamageInfo.new(300.0, DamageInfo.Source.BULLET))
	_check(seen == [true], "health observer sees fully committed destruction effects")
	tent.structure_health.health_changed.disconnect(callback)

func _ignite_publication() -> void:
	var actor: Player = _suite._deployment_player()
	var fire: Campfire = _suite._campfire()
	var item: NumberItem = _suite._owned_number(actor, load("res://item/res/number_item/matches.tres"), 1)
	var seen: Array[bool] = []
	fire.state_changed.connect(func(): seen.append(not actor.inventory.contains_instance(item)
		and PlayerInventory.get_inventory_owner(item) == null and fire.heat_source.active))
	await _frames(2)
	var choice: ItemActions.ItemAction = _suite._menu_choice(actor, item, &"Light")
	if choice != null:
		choice.action.call()
	actor.status.tick(3.01)
	_check(seen == [true], "ignition observer sees consumed matches released from inventory ownership")

func _entities_parent() -> void:
	var actor: Player = _suite._deployment_player()
	var entities := Node2D.new()
	_host.add_child(entities)
	actor.deploy_controller.entities_root = entities
	var materials: Array[Item] = _suite._fence_materials(actor)
	actor.deploy_controller.start(actor.deploy_controller.catalog.for_key(&"fence"), materials)
	actor.deploy_controller.set_preview_position(Vector2(50, 0))
	actor.deploy_controller.confirm()
	var replacement := Node2D.new()
	_host.add_child(replacement)
	entities.reparent(replacement)
	actor.status.tick(3.01)
	_check(entities.get_child_count() == 0 and materials[0].number == 5, "reparented entity destination invalidates pending construction without cost")
