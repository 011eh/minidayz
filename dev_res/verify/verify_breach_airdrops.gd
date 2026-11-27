extends SceneTree

var _drop_groups
var _catalog_script: GDScript
var _table_script: GDScript
var _item_creator: GDScript
var _log := preload("res://dev_res/verify/verify_support.gd").EngineLog.new()
const BARBED_WIRE := 43 # Project item id 43 Barbed Wire.
const LANDMINE := 45 # Project item id 45 Landmine.
const CLAYMORE := 46 # Project item id 46 Claymore.
const BLOOD_BAG := 81 # Project item id 81 Blood Bag.
const SALINE_BAG := 80 # Project item id 80 Saline Bag.
const ENERGY_DRINK := 47 # Project item id 47 Energy Drink.
const BANDAGE := 23 # Project item id 23 Bandage.
const VETERAN_DIFFICULTY := 2

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	_table_script = load("res://loot/airdrop_table.gd") as GDScript
	_item_creator = load("res://item/item_creator.gd") as GDScript
	_catalog_script = load("res://loot/breach_airdrop_catalog.gd") as GDScript
	if _table_script == null or _catalog_script == null or _item_creator == null:
		print("BREACH_AIRDROPS groups=0 errors=1")
		quit(1)
		return
	_drop_groups = _table_script.DropGroup
	var group_defense = _drop_groups.DEFENSE_SUPPLIES
	var group_maintenance = _drop_groups.MAINTENANCE
	var group_weapons = _drop_groups.WEAPONS_AMMO
	var group_advanced = _drop_groups.ADVANCED_WEAPONS
	var group_elite = _drop_groups.ELITE_WEAPONS
	var errors := 0
	errors += _check_bundle_group(group_defense, [BARBED_WIRE, BARBED_WIRE, LANDMINE, LANDMINE, CLAYMORE, CLAYMORE])
	errors += _check_medical()
	errors += _check_independent_schema()
	errors += _check_independent(group_maintenance, [
		["RDS Scope", "PU Scope", "PSO-1 Scope", "ACOG Scope", "Bandolier", "Magpul", "Choke", "Hacksaw"],
		["5.56x45 Ammo", ".45 ACP Ammo", "7.62 Ammo", "7.62x39 Ammo", "5.45x39 Ammo", ".357 Ammo", "12cal Ammo", "9mm Ammo", "9x18 Ammo", "9x39 Ammo"],
		["5.56x45 Ammo", ".45 ACP Ammo", "7.62 Ammo", "7.62x39 Ammo", "5.45x39 Ammo", ".357 Ammo", "12cal Ammo", "9mm Ammo", "9x18 Ammo", "9x39 Ammo"],
		["Sewing Kit"],
		["Cleaning Kit"],
	], [0, 0, 0, 0, 0])
	errors += _check_weapon_group(group_weapons, [
		["PM", "9x18 Ammo", 50, 8],
		["Kolt 1911", ".45 ACP Ammo", 50, 7],
		["Glock", "9mm Ammo", 50, 17],
		["Magnum", ".357 Ammo", 30, 6],
		["Amphibia", ".22lr Ammo", 70, 10],
		["MAC-10", "9mm Ammo", 50, 30],
	])
	errors += _check_weapon_group(group_advanced, [
		["IZH-43", "12cal Ammo", 20, 2],
		["Remington 870", "12cal Ammo", 20, 6],
		["Bizon", "9x18 Ammo", 60, 40],
		["MP5K", "9mm Ammo", 60, 30],
		["UMP-45", ".45 ACP Ammo", 60, 30],
		["SKS", "7.62x39 Ammo", 20, 6],
		["AKM", "7.62x39 Ammo", 60, 30],
		["AK-74", "5.45x39 Ammo", 60, 30],
		["AKS74U", "5.45x39 Ammo", 60, 30],
		["Mosin", "7.62 Ammo", 20, 5],
		["SVD", "7.62 Ammo", 20, 10],
		["Repeater", ".357 Ammo", 25, 6],
		["Sporter 22", ".22lr Ammo", 50, 30],
		["FN CAL", "5.56x45 Ammo", 60, 20],
		["L85", "5.56x45 Ammo", 60, 30],
		["M4 Carbine", "5.56x45 Ammo", 60, 30],
		["RPK", "7.62x39 Ammo", 40, 40],
		["Groza", "9x39 Ammo", 60, 30],
		["VSS", "9x39 Ammo", 40, 20],
		["AUG", "5.56x45 Ammo", 60, 30],
		["Saiga-12", "12cal Ammo", 25, 8],
		["SV-98", "7.62 Ammo", 20, 10],
	])
	errors += _check_independent(group_elite, [
		["Bulletproof Vest", "Press Vest", "Assault Vest", "High Capacity Vest", "Kevlar Vest", "", "", "", ""],
		["Taloon Backpack", "Hunter Backpack", "Mountain Backpack", "School Backpack", "Tortilla Backpack", "", ""],
		["Jeans", "Worker Pants", "Gorka Pants", "Orel Pants", "Paramedic Pants", "Hunter Pants"],
		["", "Raincoat Blue", "Jacket", "Gorka Jacket", "Hoodie Gray", "Paramedic Jacket", "Orel Jacket", "Dress", "Hunter Jacket", "Sweater"],
		["Pipe Wrench", "Shovel", "Hatchet", "Baseball bat", "Fire axe", "Crowbar", "Pickaxe", "Pitchfork", "Sledgehammer", "Pipe Wrench", "Shovel", "Hatchet", "Baseball bat", "Fire axe", "Crowbar", "Pickaxe", "Pitchfork", "Sledgehammer", "Sword"],
		["Gasmask", "Army Helmet", "Moto Helmet", "Beret", "Baseball Cap", "Hard Helmet", "Welding Mask", "Gorka Helmet", "", "", ""],
	], [4, 2, 0, 1, 0, 3])
	var engine_errors := _log.take_events().filter(func(event: Dictionary) -> bool: return event.type != Logger.ERROR_TYPE_WARNING)
	if not engine_errors.is_empty():
		errors += engine_errors.size()
		print("ENGINE_ERRORS=%d" % engine_errors.size())
	print("BREACH_AIRDROPS groups=6 errors=%d" % errors)
	OS.remove_logger(_log)
	quit(1 if errors > 0 else 0)

func _table(group) -> Resource:
	return _catalog_script.table_for(group)

func _check_bundle_group(group, expected_ids: Array[int]) -> int:
	var table := _table(group)
	if not table.validation_errors().is_empty() or table.delivery_choices.size() != 1:
		return 1
	var deliveries = table.delivery_choices[0].deliveries
	if deliveries.size() != expected_ids.size():
		return 1
	for index in expected_ids.size():
		if deliveries[index].project_item_id != expected_ids[index]:
			return 1
	return 0

func _check_medical() -> int:
	var table := _table(_drop_groups.MEDICAL)
	if not table.validation_errors().is_empty() or table.delivery_choices.size() != 1:
		return 1
	var deliveries = table.delivery_choices[0].deliveries
	if deliveries.size() != 4:
		return 1
	return int(deliveries[0].project_item_id != BLOOD_BAG or deliveries[1].project_item_id != SALINE_BAG \
		or deliveries[2].project_item_id != ENERGY_DRINK or deliveries[3].project_item_id != BANDAGE \
		or deliveries[3].number != 3)

func _check_independent_schema() -> int:
	var delivery_script := load("res://loot/airdrop_delivery.gd") as GDScript
	var bundle_script := load("res://loot/airdrop_bundle.gd") as GDScript
	var first = delivery_script.new()
	first.project_item_id = BARBED_WIRE
	var second = delivery_script.new()
	second.project_item_id = CLAYMORE
	var invalid = delivery_script.new()
	var table = _table_script.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var errors := 0
	for candidate in [[first, second], [first, invalid], [first, null], []]:
		table.independent_choices.clear()
		table.independent_choices.append([candidate])
		if table.validation_errors().is_empty() or not table.roll_deliveries(VETERAN_DIFFICULTY, rng).is_empty():
			errors += 1
			print("Independent candidate must reject invalid shape: ", candidate)
	table.independent_choices.clear()
	table.independent_choices.append([[first]])
	var bundle = bundle_script.new()
	bundle.deliveries.append(second)
	table.delivery_choices.append(bundle)
	if table.validation_errors().is_empty() or not table.roll_deliveries(VETERAN_DIFFICULTY, rng).is_empty():
		errors += 1
		print("Mixed delivery formats must be rejected")
	table.delivery_choices.clear()
	var records: Array = table.roll_deliveries(VETERAN_DIFFICULTY, rng)
	if not table.validation_errors().is_empty() or records != [{"project_item_id": BARBED_WIRE}]:
		errors += 1
	print("AIRDROP_SCHEMA errors=%d" % errors)
	return errors

func _check_independent(group, expected_members: Array, expected_empty: Array[int]) -> int:
	var table := _table(group)
	if not table.validation_errors().is_empty() or table.independent_choices.size() != expected_members.size():
		print("Independent delivery table invalid group=%s errors=%s" % [group, table.validation_errors()])
		return 1
	for index in expected_members.size():
		var choices: Array = table.independent_choices[index]
		if choices.size() != expected_members[index].size():
			return 1
		var empty_count := 0
		for member_index in choices.size():
			var delivery = choices[member_index][0]
			var member_name := "" if delivery.allow_empty else str(_item_creator.get_resource(delivery.project_item_id).item_name)
			if member_name != expected_members[index][member_index]:
				print("Independent member mismatch expected=%s actual=%s" % [expected_members[index][member_index], member_name])
				return 1
			if delivery.allow_empty:
				empty_count += 1
			elif group == _drop_groups.ELITE_WEAPONS and delivery.durability != _table_script.FULL_DURABILITY:
				return 1
		if empty_count != expected_empty[index]:
			print("Independent empty choices mismatch group=%s category=%s expected=%s actual=%s" % [group, index, expected_empty[index], empty_count])
			return 1
	return 0

func _check_weapon_group(group, expected: Array) -> int:
	var table := _table(group)
	if not table.validation_errors().is_empty() or table.delivery_choices.size() != expected.size():
		return 1
	for index in expected.size():
		var deliveries = table.delivery_choices[index].deliveries
		if deliveries.size() != 2:
			return 1
		var weapon = _item_creator.get_resource(deliveries[0].project_item_id)
		var ammunition = _item_creator.get_resource(deliveries[1].project_item_id)
		var actual := [str(weapon.item_name), str(ammunition.item_name), deliveries[1].number, deliveries[0].loaded]
		if actual != expected[index]:
			print("Weapon delivery mismatch expected=%s actual=%s" % [expected[index], actual])
			return 1
		if deliveries[0].durability != _table_script.FULL_DURABILITY or deliveries[0].loaded <= 0 \
			or deliveries[1].number <= 0 or deliveries[0].loaded > _item_creator.get_resource(deliveries[0].project_item_id).mag_size:
			return 1
	return 0
