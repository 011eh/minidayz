extends Node

const OUTPUT := "res://dev_res/verify/out/modes/"
const SLOT := 17003
const C = CharacterUnlocks.Character
const E = PlayerInventory.EquipmentType
# Project item ids, named independently from the character resources.
const TSHIRT := 111
const JEANS := 114
const BANDANA := 121
const PARAMEDIC_PANTS := 116
const BANDAGE := 23
const RAG := 22
const GASMASK := 126
const DRESS := 97
const BUTCHER_KNIFE := 163
const JACKET := 102
const MOTO_HELMET_RED := 131
const PIPE_WRENCH := 157
const TRACKSUIT_PANTS := 117
const TRACKSUIT_JACKET := 110
const BALAKLAVA := 120
const BASEBALL_BAT := 152
const HUNTER_PANTS := 113
const IMPROVISED_BOW := 165
const COMPOSITE_ARROW := 12
const COWBOY_HAT := 124
const BAG := 143
const HUNTER_KNIFE := 164
const BASEBALL_CAP := 122
const BULLETPROOF_VEST := 138
const KOLT_1911 := 191
const ACP_AMMO := 9
const RAINCOAT_BLUE := 106
const CIVILIAN_TENT := 144
const HEADLAMP := 129
const BERET := 123
const HATCHET := 151
const DUCT_TAPE := 30
const PRESS_VEST := 141
const RADIO := 89
const CANTEEN := 83
const INITIAL_ITEMS := [
	[TSHIRT, JEANS], [TSHIRT, JEANS], [TSHIRT, JEANS], [TSHIRT, JEANS, BANDANA],
	[TSHIRT, PARAMEDIC_PANTS, BANDAGE], [TSHIRT, JEANS, RAG], [JEANS, GASMASK, DRESS, BUTCHER_KNIFE],
	[JEANS, JACKET, MOTO_HELMET_RED, PIPE_WRENCH], [TRACKSUIT_PANTS, TRACKSUIT_JACKET, BALAKLAVA, BASEBALL_BAT],
	[HUNTER_PANTS, IMPROVISED_BOW, COMPOSITE_ARROW], [JEANS, TSHIRT, COWBOY_HAT, BAG, HUNTER_KNIFE],
	[JEANS, TSHIRT, BASEBALL_CAP, BULLETPROOF_VEST, KOLT_1911, ACP_AMMO],
	[JEANS, RAINCOAT_BLUE, CIVILIAN_TENT, HEADLAMP], [HUNTER_PANTS, TSHIRT, BERET, HATCHET, DUCT_TAPE],
	[JEANS, TSHIRT, PRESS_VEST, BASEBALL_CAP, RADIO, CANTEEN]]
const INITIAL_PERKS := [[], [], [], ["header"], ["metabolism"], ["meleedef"], ["sweethome"], ["runner"],
	["meleeatk"], ["runner", "snowborn"], ["hunter", "regen"], ["spotter", "header"], ["hunter", "eye"],
	["camel", "hamster", "snowborn"], ["runner", "spotter"]]
const SKINS := ["def_1", "def_2", "def_3", "redneck", "doc", "boxer", "maniac", "biker", "bandit", "ganzo",
	"survivalist", "veteran", "kate", "jasmine", "aika"]

class RefusingPocket:
	extends PlayerInventory
	func put_to_slot(_item: Item, _gears: Array[Gear] = []) -> bool:
		return false

var _suite: Node

func register(suite: Node, entries: Dictionary) -> void:
	_suite = suite
	for id in range(C.WHITE, C.AIKA + 1):
		entries["character_%s_loadout_skin_perks_two_files" % CharacterUnlocks.character_name(id).to_lower()] = _survivor.bind(id)
	entries["character_invalid_identity_and_repeated_initialization_preserve_data"] = _bad_identity
	entries["character_initialization_reentry_and_storage_failure_drop_owned_items"] = _issuance
	entries["character_new_run_slot_and_restoration_do_not_reissue_loadout"] = _new_runs

func _check(value: bool, message: String) -> void:
	_suite._check(value, message)

func _actor(container: Node2D) -> Player:
	var actor := load("res://character/player/player.tscn").instantiate() as Player
	actor.get_node("ItemDropTarget").container = container
	container.add_child(actor)
	actor.set_physics_process(false)
	actor.status.set_physics_process(false)
	actor.progression.set_physics_process(false)
	return actor

func _items(actor: Player) -> Array[Item]:
	var result: Array[Item] = []
	for index in range(actor.inventory.equipment_slots.size()):
		var item := actor.inventory.equipment_slots[index]
		if item == null: continue
		if index != E.PLAYER_SLOT: result.append(item)
		if item is Gear:
			for stored in item.slots:
				if stored != null: result.append(stored)
	return result

func _expect(actor: Player, id: int) -> void:
	var ids := []
	for item in _items(actor):
		ids.append(item.get_item_id())
		if item is DurabilityItem:
			_check(item.durability == (50.0 if item.get_item_id() == RADIO else 100.0), "each initial durability matches its named rule")
	ids.sort()
	var expected: Array = INITIAL_ITEMS[id - 1].duplicate()
	expected.sort()
	_check(ids == expected, "all and only the independently listed initial project items are present")
	var progression := actor.progression.to_dict()
	_check(progression.learned == INITIAL_PERKS[id - 1] and progression.bought_count == 0 \
		and progression.experience == 16 and actor.progression.next_perk_cost() == 200, "free perks retain the first purchase cost and experience baseline")
	_check(actor.status.health == 100.0 and actor.status.speed == 100.0, "characters share base health and speed")
	var expected_hand := E.MAIN_WEAPON if id == C.HANZO else E.PISTOL if id == C.VETERAN else E.MELEE_WEAPON
	_check(actor.weapon_hands.held_slot == expected_hand, "initial hand is the main weapon for Hanzo, pistol for Veteran, and melee for the other survivors")
	_check(actor.movement_speed() == (110.0 if "runner" in INITIAL_PERKS[id - 1] else 100.0), "runner works through the existing progression speed source")
	var skin := actor.get_node("Sprites/Skin") as Sprite2D
	_check(actor.character_id == id and skin.texture.resource_path == "res://asset/images/character/player_skin/player_skin_%s.png" % SKINS[id - 1], "identity uses the trusted matching skin")
	_check(skin.texture.get_width() == 128 and skin.texture.get_height() == 352 and skin.hframes == 4 and skin.vframes == 11, "every skin fits the shared animation frames")
	var pocket := actor.inventory.equipment_slots[E.PLAYER_SLOT] as Gear
	var pocket_ids := {C.MANIAC: BUTCHER_KNIFE, C.HANZO: COMPOSITE_ARROW, C.SURVIVALIST: HUNTER_KNIFE,
		C.VETERAN: ACP_AMMO, C.AIKA: RADIO}
	if pocket_ids.has(id):
		_check(pocket.slots[0] != null and pocket.slots[0].get_item_id() == pocket_ids[id], "named pocket item stays in the built-in pocket")
	if id == C.HANZO:
		_check(actor.inventory.count_item(COMPOSITE_ARROW) == 5 and (actor.inventory.equipment_slots[E.MAIN_WEAPON] as RangedWeapon).get_round_count() == 1, "Hanzo has five reserve composite arrows and one loaded arrow")
	if id == C.VETERAN:
		_check(actor.inventory.count_item(ACP_AMMO) == 7 and (actor.inventory.equipment_slots[E.PISTOL] as RangedWeapon).get_round_count() == 7, "Veteran has seven reserve ACP rounds and seven loaded rounds")
	if id == C.AIKA:
		_check((actor.inventory.find_item(CANTEEN) as NumberItem).water_remaining == 25.0, "Aika's canteen contains one quarter of its independent water capacity")

func _survivor(id: int) -> void:
	var container := Node2D.new()
	add_child(container)
	var actor := _actor(container)
	_check(actor.start_character(id), "initialize a fresh survivor once")
	_expect(actor, id)
	var record := actor.to_dict()
	var path := OUTPUT + "character_%s.json" % CharacterUnlocks.character_name(id).to_lower()
	_check(JsonStore.write_record(path, record) == OK, "initial survivor snapshot reaches a real file")
	var bytes := FileAccess.get_file_as_bytes(path)
	for cycle in range(2):
		actor.free()
		actor = _actor(container)
		var result := JsonStore.read_record(path)
		_check(result.error == OK and actor.from_dict(result.data), "fresh player restores all aggregate sections from a real file")
		_expect(actor, id)
		_check(actor.to_dict() == record, "entire player aggregate preserves the independent initial state")
		_check(not actor.start_character(id), "restored survivor cannot duplicate initial gear or perks")
		_check(JsonStore.write_record(path, actor.to_dict()) == OK and FileAccess.get_file_as_bytes(path) == bytes, "two file cycles retain identical bytes")
	container.free()
	await get_tree().process_frame

func _bad_identity() -> void:
	var container := Node2D.new()
	add_child(container)
	var actor := _actor(container)
	var before := actor.to_dict()
	for id in [0, C.AIKA + 1]:
		_check(not actor.start_character(id) and actor.to_dict() == before, "unknown character does not change a fresh player")
	_check(actor.start_character(C.BLACK), "valid survivor starts after invalid requests")
	before = actor.to_dict()
	for invalid in [null, 0, C.AIKA + 1, "3", 3.5]:
		var bad := before.duplicate(true)
		bad.character_id = invalid
		_check(not actor.from_dict(bad) and actor.to_dict() == before, "malformed saved identity preserves all live player fields")
	var missing := before.duplicate(true)
	missing.erase("character_id")
	_check(not actor.from_dict(missing) and actor.to_dict() == before, "missing identity is a corrupt aggregate")
	_check(not actor.start_character(C.WHITE) and actor.to_dict() == before, "changing identity through initialization cannot overwrite an existing survivor")
	container.free()
	await get_tree().process_frame

func _issuance() -> void:
	var container := Node2D.new()
	add_child(container)
	var actor := _actor(container)
	var initialized_again := []
	actor.inventory.equipment_changed.connect(func(_slot, _item): initialized_again.append(actor.start_character(C.WHITE)))
	_check(actor.start_character(C.BIKER) and not initialized_again.is_empty() and not true in initialized_again, "equipment notifications cannot reenter initialization")
	_expect(actor, C.BIKER)
	actor.free()
	actor = _actor(container)
	var entry := CharacterStartingItem.new()
	entry.item_type = ItemCreator.get_resource(BANDAGE)
	entry.quantity = 0
	_check(entry.create_item() == null, "invalid starting stack cannot be materialized")
	var unavailable := actor.item_drop_target.container
	actor.item_drop_target.container = null
	var before := actor.to_dict()
	_check(not actor.start_character(C.WHITE) and actor.to_dict() == before, "missing drop destination rejects before any item is issued")
	actor.item_drop_target.container = unavailable
	var refusing_inventory := RefusingPocket.new()
	actor.add_child(refusing_inventory)
	refusing_inventory.owner = actor
	actor.inventory = refusing_inventory
	_check(actor.start_character(C.MANIAC), "storage rejection uses the fallback drop destination")
	var drops: Array[WorldItem] = []
	for child in container.get_children():
		if child is WorldItem: drops.append(child)
	_check(drops.size() == 1 and drops[0].instance.get_item_id() == BUTCHER_KNIFE and drops[0].source == WorldItem.Source.PLAYER,
		"unstoreable initial knife remains a persistent player drop")
	container.free()
	await get_tree().process_frame

func _freeze_world(world: GameWorld) -> void:
	if not WorldActionContext.is_live(world): return
	world.set_physics_process(false)
	world.player.set_physics_process(false)
	world.player.status.set_physics_process(false)
	world.player.progression.set_physics_process(false)
	world.creature_spawner.set_physics_process(false)
	world.vehicle_spawner.set_physics_process(false)
	world.surface_services.suspend_ticks(world)
	world.persistent_nodes.suspend_ticks()
	world.airdrop_system.set_physics_process(false)
	for node in world.entities.get_children():
		if node is CreatureBody or node is DrivableVehicle:
			node.set_physics_process(false)

func _new_runs() -> void:
	SaveSystem.world_changed.connect(_freeze_world)
	var roster: Node = get_tree().root.get_node("CharacterRoster")
	var account_before: Dictionary = roster.to_dict()
	_check(roster.from_dict({"version": 1, "unlocked": [C.DOC, C.BIKER, C.SURVIVALIST, C.VETERAN]}), "isolated in-memory unlock fixture enables available perk survivors without writing the user profile")
	var config := GameConfig.to_dict()
	config.map_seed = "1"
	config.level = 0
	config.density = GameConfig.SurvivalDensity.START
	config.game_mode = GameConfig.GameMode.NORMAL
	for id in [C.YELLOW, C.BLACK, C.DOC, C.BIKER, C.SURVIVALIST, C.VETERAN]:
		config.character_id = id
		_check(await SaveSystem.start_new_run(config, SLOT) == OK, "public new-run flow issues the selected survivor before its automatic save")
		var world := get_tree().current_scene as GameWorld
		_expect(world.player, id)
		var record := world.player.to_dict()
		var result := SaveSystem.inspect_slot(SLOT)
		_check(result.error == OK and int(result.data.config.character_id) == id and int(result.data.world.player.character_id) == id, "actual slot contains matching configuration and player identity")
		var bytes := FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT))
		for cycle in range(2):
			_check(await SaveSystem.load_slot(SLOT) == OK, "actual new-run slot loads through complete world reconstruction")
			world = get_tree().current_scene as GameWorld
			_expect(world.player, id)
			_check(world.player.to_dict() == record, "public load neither reissues gear nor resets initial perks")
			_check(SaveSystem.save_slot(SLOT) == OK and FileAccess.get_file_as_bytes(SaveSystem.slot_path(SLOT)) == bytes, "two world load cycles preserve the initial survivor file bytes")
	var before := get_tree().current_scene
	config.character_id = C.MANIAC
	_check(await SaveSystem.start_new_run(config, SLOT) == ERR_UNAVAILABLE and get_tree().current_scene == before, "unavailable character cannot enter through the public new-run API")
	await SaveSystem.return_to_menu(false)
	_check(roster.from_dict(account_before), "restore the original account without writing profile bytes")
	SaveSystem.world_changed.disconnect(_freeze_world)
	_check(SaveSystem.delete_slot(SLOT) == OK, "dedicated character verification slot is removed")
	SaveSystem.active_slot = SaveSystem.DEFAULT_SLOT
	await get_tree().process_frame
