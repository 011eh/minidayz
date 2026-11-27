class_name BreachAirdropCatalog
extends RefCounted

static var _tables: Dictionary = {}

const EMPTY_ITEM_ID := -1
const PROJECT_BLOOD_BAG := 81 # Project item id 81 Blood Bag.
const PROJECT_SALINE_BAG := 80 # Project item id 80 Saline Bag.
const PROJECT_ENERGY_DRINK := 47 # Project item id 47 Energy Drink.
const PROJECT_BANDAGE := 23 # Project item id 23 Bandage.
const PROJECT_SEWING_KIT := 92 # Project item id 92 Sewing Kit.
const PROJECT_CLEANING_KIT := 91 # Project item id 91 Cleaning Kit.
const PROJECT_RDS_SCOPE := 40 # Project item id 40 RDS Scope.
const PROJECT_PU_SCOPE := 39 # Project item id 39 PU Scope.
const PROJECT_PSO1_SCOPE := 38 # Project item id 38 PSO-1 Scope.
const PROJECT_ACOG_SCOPE := 36 # Project item id 36 ACOG Scope.
const PROJECT_BANDOLIER := 33 # Project item id 33 Bandolier.
const PROJECT_MAGPUL := 34 # Project item id 34 Magpul.
const PROJECT_CHOKE := 35 # Project item id 35 Choke.
const PROJECT_HACKSAW := 90 # Project item id 90 Hacksaw.
const PROJECT_556_AMMO := 1 # Project item id 1 5.56x45 Ammo.
const PROJECT_45_AMMO := 9 # Project item id 9 .45 ACP Ammo.
const PROJECT_762_AMMO := 2 # Project item id 2 7.62 Ammo.
const PROJECT_762X39_AMMO := 3 # Project item id 3 7.62x39 Ammo.
const PROJECT_545_AMMO := 0 # Project item id 0 5.45x39 Ammo.
const PROJECT_357_AMMO := 10 # Project item id 10 .357 Ammo.
const PROJECT_12CAL_AMMO := 7 # Project item id 7 12cal Ammo.
const PROJECT_9MM_AMMO := 4 # Project item id 4 9mm Ammo.
const PROJECT_9X18_AMMO := 5 # Project item id 5 9x18 Ammo.
const PROJECT_9X39_AMMO := 6 # Project item id 6 9x39 Ammo.
const PROJECT_BARBED_WIRE := 43 # Project item id 43 Barbed Wire.
const PROJECT_LANDMINE := 45 # Project item id 45 Landmine.
const PROJECT_CLAYMORE := 46 # Project item id 46 Claymore.
const PROJECT_BULLETPROOF_VEST := 138 # Project item id 138 Bulletproof Vest.
const PROJECT_PRESS_VEST := 141 # Project item id 141 Press Vest.
const PROJECT_ASSAULT_VEST := 137 # Project item id 137 Assault Vest.
const PROJECT_HIGH_CAPACITY_VEST := 139 # Project item id 139 High Capacity Vest.
const PROJECT_KEVLAR_VEST := 140 # Project item id 140 Kevlar Vest.
const PROJECT_TALOON_BACKPACK := 149 # Project item id 149 Taloon Backpack.
const PROJECT_HUNTER_BACKPACK := 145 # Project item id 145 Hunter Backpack.
const PROJECT_MOUNTAIN_BACKPACK := 147 # Project item id 147 Mountain Backpack.
const PROJECT_SCHOOL_BACKPACK := 148 # Project item id 148 School Backpack.
const PROJECT_TORTILLA_BACKPACK := 150 # Project item id 150 Tortilla Backpack.
const PROJECT_JEANS := 114 # Project item id 114 Jeans.
const PROJECT_WORKER_PANTS := 118 # Project item id 118 Worker Pants.
const PROJECT_GORKA_PANTS := 112 # Project item id 112 Gorka Pants.
const PROJECT_OREL_PANTS := 115 # Project item id 115 Orel Pants.
const PROJECT_PARAMEDIC_PANTS := 116 # Project item id 116 Paramedic Pants.
const PROJECT_HUNTER_PANTS := 113 # Project item id 113 Hunter Pants.
const PROJECT_RAINCOAT_BLUE := 106 # Project item id 106 Raincoat Blue.
const PROJECT_JACKET := 102 # Project item id 102 Jacket.
const PROJECT_GORKA_JACKET := 98 # Project item id 98 Gorka Jacket.
const PROJECT_HOODIE_GRAY := 99 # Project item id 99 Hoodie Gray.
const PROJECT_PARAMEDIC_JACKET := 104 # Project item id 104 Paramedic Jacket.
const PROJECT_OREL_JACKET := 103 # Project item id 103 Orel Jacket.
const PROJECT_DRESS := 97 # Project item id 97 Dress.
const PROJECT_HUNTER_JACKET := 101 # Project item id 101 Hunter Jacket.
const PROJECT_SWEATER := 109 # Project item id 109 Sweater.
const PROJECT_PIPE_WRENCH := 157 # Project item id 157 Pipe Wrench.
const PROJECT_SHOVEL := 159 # Project item id 159 Shovel.
const PROJECT_HATCHET := 151 # Project item id 151 Hatchet.
const PROJECT_BASEBALL_BAT := 152 # Project item id 152 Baseball Bat.
const PROJECT_FIRE_AXE := 154 # Project item id 154 Fire Axe.
const PROJECT_CROWBAR := 153 # Project item id 153 Crowbar.
const PROJECT_PICKAXE := 156 # Project item id 156 Pickaxe.
const PROJECT_PITCHFORK := 158 # Project item id 158 Pitchfork.
const PROJECT_SLEDGEHAMMER := 160 # Project item id 160 Sledgehammer.
const PROJECT_SWORD := 161 # Project item id 161 Sword.
const PROJECT_GASMASK := 126 # Project item id 126 Gasmask.
const PROJECT_ARMY_HELMET := 119 # Project item id 119 Army Helmet.
const PROJECT_MOTO_HELMET := 130 # Project item id 130 Moto Helmet.
const PROJECT_BERET := 123 # Project item id 123 Beret.
const PROJECT_BASEBALL_CAP := 122 # Project item id 122 Baseball Cap.
const PROJECT_HARD_HELMET := 128 # Project item id 128 Hard Helmet.
const PROJECT_WELDING_MASK := 136 # Project item id 136 Welding Mask.
const PROJECT_GORKA_HELMET := 127 # Project item id 127 Gorka Helmet.
const PROJECT_PM := 197 # Project item id 197 PM.
const PROJECT_KOLT_1911 := 191 # Project item id 191 Kolt 1911.
const PROJECT_GLOCK := 193 # Project item id 193 Glock.
const PROJECT_MAGNUM := 195 # Project item id 195 Magnum.
const PROJECT_AMPHIBIA := 190 # Project item id 190 Amphibia.
const PROJECT_MAC10 := 194 # Project item id 194 MAC-10.
const PROJECT_IZH43 := 172 # Project item id 172 IZH-43.
const PROJECT_REMINGTON_870 := 180 # Project item id 180 Remington 870.
const PROJECT_BIZON := 171 # Project item id 171 Bizon.
const PROJECT_MP5K := 179 # Project item id 179 MP5K.
const PROJECT_UMP45 := 188 # Project item id 188 UMP-45.
const PROJECT_SKS := 184 # Project item id 184 SKS.
const PROJECT_AKM := 168 # Project item id 168 AKM.
const PROJECT_AK74 := 167 # Project item id 167 AK-74.
const PROJECT_AKS74U := 169 # Project item id 169 AKS74U.
const PROJECT_MOSIN := 178 # Project item id 178 Mosin.
const PROJECT_SVD := 187 # Project item id 187 SVD.
const PROJECT_REPEATER := 181 # Project item id 181 Repeater.
const PROJECT_SPORTER22 := 185 # Project item id 185 Sporter 22.
const PROJECT_FN_CAL := 173 # Project item id 173 FN CAL.
const PROJECT_L85 := 175 # Project item id 175 L85.
const PROJECT_M4_CARBINE := 176 # Project item id 176 M4 Carbine.
const PROJECT_RPK := 182 # Project item id 182 RPK.
const PROJECT_GROZA := 174 # Project item id 174 Groza.
const PROJECT_VSS := 189 # Project item id 189 VSS.
const PROJECT_AUG := 170 # Project item id 170 AUG.
const PROJECT_SAIGA12 := 183 # Project item id 183 Saiga-12.
const PROJECT_SV98 := 186 # Project item id 186 SV-98.

static func table_for(group: AirdropTable.DropGroup) -> AirdropTable:
	if _tables.has(group):
		return _tables[group]
	var table := AirdropTable.new()
	if group == AirdropTable.DropGroup.MAINTENANCE:
		table.independent_choices = _maintenance_choices()
	elif group == AirdropTable.DropGroup.ELITE_WEAPONS:
		table.independent_choices = _elite_choices()
	else:
		table.delivery_choices = _bundles(group)
	_tables[group] = table
	return table

static func register_all(system: AirdropSystem) -> bool:
	for group in [AirdropTable.DropGroup.DEFENSE_SUPPLIES, AirdropTable.DropGroup.MEDICAL,
		AirdropTable.DropGroup.MAINTENANCE, AirdropTable.DropGroup.WEAPONS_AMMO,
		AirdropTable.DropGroup.ADVANCED_WEAPONS, AirdropTable.DropGroup.ELITE_WEAPONS]:
		if not system.register_table(group, table_for(group)):
			return false
	return true

static func _bundles(group: AirdropTable.DropGroup) -> Array[AirdropBundle]:
	var result: Array[AirdropBundle] = []
	if group == AirdropTable.DropGroup.WEAPONS_AMMO:
		return [
			_weapon_bundle(PROJECT_PM, 50, 8),
			_weapon_bundle(PROJECT_KOLT_1911, 50, 7),
			_weapon_bundle(PROJECT_GLOCK, 50, 17),
			_weapon_bundle(PROJECT_MAGNUM, 30, 6),
			_weapon_bundle(PROJECT_AMPHIBIA, 70, 10),
			_weapon_bundle(PROJECT_MAC10, 50, 30),
		]
	if group == AirdropTable.DropGroup.ADVANCED_WEAPONS:
		return [
			_weapon_bundle(PROJECT_IZH43, 20, 2),
			_weapon_bundle(PROJECT_REMINGTON_870, 20, 6),
			_weapon_bundle(PROJECT_BIZON, 60, 40),
			_weapon_bundle(PROJECT_MP5K, 60, 30),
			_weapon_bundle(PROJECT_UMP45, 60, 30),
			_weapon_bundle(PROJECT_SKS, 20, 6),
			_weapon_bundle(PROJECT_AKM, 60, 30),
			_weapon_bundle(PROJECT_AK74, 60, 30),
			_weapon_bundle(PROJECT_AKS74U, 60, 30),
			_weapon_bundle(PROJECT_MOSIN, 20, 5),
			_weapon_bundle(PROJECT_SVD, 20, 10),
			_weapon_bundle(PROJECT_REPEATER, 25, 6),
			_weapon_bundle(PROJECT_SPORTER22, 50, 30),
			_weapon_bundle(PROJECT_FN_CAL, 60, 20),
			_weapon_bundle(PROJECT_L85, 60, 30),
			_weapon_bundle(PROJECT_M4_CARBINE, 60, 30),
			_weapon_bundle(PROJECT_RPK, 40, 40),
			_weapon_bundle(PROJECT_GROZA, 60, 30),
			_weapon_bundle(PROJECT_VSS, 40, 20),
			_weapon_bundle(PROJECT_AUG, 60, 30),
			_weapon_bundle(PROJECT_SAIGA12, 25, 8),
			_weapon_bundle(PROJECT_SV98, 20, 10),
		]
	if group == AirdropTable.DropGroup.MEDICAL:
		return [_bundle([_delivery(PROJECT_BLOOD_BAG), _delivery(PROJECT_SALINE_BAG),
			_delivery(PROJECT_ENERGY_DRINK), _delivery(PROJECT_BANDAGE, 3)])]
	var rows: Array = _rows(group)
	for row in rows:
		result.append(_bundle(row.map(func(item_id): return _delivery(item_id))))
	return result

static func _maintenance_choices() -> Array[Array]:
	var scopes := [PROJECT_RDS_SCOPE, PROJECT_PU_SCOPE, PROJECT_PSO1_SCOPE, PROJECT_ACOG_SCOPE,
		PROJECT_BANDOLIER, PROJECT_MAGPUL, PROJECT_CHOKE, PROJECT_HACKSAW]
	var ammunition := [PROJECT_556_AMMO, PROJECT_45_AMMO, PROJECT_762_AMMO, PROJECT_762X39_AMMO,
		PROJECT_545_AMMO, PROJECT_357_AMMO, PROJECT_12CAL_AMMO, PROJECT_9MM_AMMO,
		PROJECT_9X18_AMMO, PROJECT_9X39_AMMO]
	var result: Array[Array] = []
	result.append(scopes.map(func(item_id): return [_delivery(item_id)]))
	result.append(ammunition.map(func(item_id): return [_delivery(item_id)]))
	result.append(ammunition.map(func(item_id): return [_delivery(item_id)]))
	result.append([[_delivery(PROJECT_SEWING_KIT)]])
	result.append([[_delivery(PROJECT_CLEANING_KIT)]])
	return result

static func _elite_choices() -> Array[Array]:
	var groups := [
		[PROJECT_BULLETPROOF_VEST, PROJECT_PRESS_VEST, PROJECT_ASSAULT_VEST, PROJECT_HIGH_CAPACITY_VEST,
			PROJECT_KEVLAR_VEST, EMPTY_ITEM_ID, EMPTY_ITEM_ID, EMPTY_ITEM_ID, EMPTY_ITEM_ID],
		[PROJECT_TALOON_BACKPACK, PROJECT_HUNTER_BACKPACK, PROJECT_MOUNTAIN_BACKPACK,
			PROJECT_SCHOOL_BACKPACK, PROJECT_TORTILLA_BACKPACK, EMPTY_ITEM_ID, EMPTY_ITEM_ID],
		[PROJECT_JEANS, PROJECT_WORKER_PANTS, PROJECT_GORKA_PANTS, PROJECT_OREL_PANTS,
			PROJECT_PARAMEDIC_PANTS, PROJECT_HUNTER_PANTS],
		[EMPTY_ITEM_ID, PROJECT_RAINCOAT_BLUE, PROJECT_JACKET, PROJECT_GORKA_JACKET,
			PROJECT_HOODIE_GRAY, PROJECT_PARAMEDIC_JACKET, PROJECT_OREL_JACKET, PROJECT_DRESS,
			PROJECT_HUNTER_JACKET, PROJECT_SWEATER],
		[PROJECT_PIPE_WRENCH, PROJECT_SHOVEL, PROJECT_HATCHET, PROJECT_BASEBALL_BAT, PROJECT_FIRE_AXE,
			PROJECT_CROWBAR, PROJECT_PICKAXE, PROJECT_PITCHFORK, PROJECT_SLEDGEHAMMER, PROJECT_PIPE_WRENCH,
			PROJECT_SHOVEL, PROJECT_HATCHET, PROJECT_BASEBALL_BAT, PROJECT_FIRE_AXE, PROJECT_CROWBAR,
			PROJECT_PICKAXE, PROJECT_PITCHFORK, PROJECT_SLEDGEHAMMER, PROJECT_SWORD],
		[PROJECT_GASMASK, PROJECT_ARMY_HELMET, PROJECT_MOTO_HELMET, PROJECT_BERET, PROJECT_BASEBALL_CAP,
			PROJECT_HARD_HELMET, PROJECT_WELDING_MASK, PROJECT_GORKA_HELMET,
			EMPTY_ITEM_ID, EMPTY_ITEM_ID, EMPTY_ITEM_ID],
	]
	var result: Array[Array] = []
	for group in groups:
		var choices: Array = []
		for item_id in group:
			var delivery := _delivery(item_id)
			if not delivery.allow_empty:
				delivery.durability = AirdropTable.FULL_DURABILITY
			choices.append([delivery])
		result.append(choices)
	return result

static func _bundle(deliveries: Array) -> AirdropBundle:
	var bundle := AirdropBundle.new()
	for delivery in deliveries:
		bundle.deliveries.append(delivery)
	return bundle

static func _delivery(project_item_id: int, number := EMPTY_ITEM_ID, loaded := EMPTY_ITEM_ID) -> AirdropDelivery:
	var delivery := AirdropDelivery.new()
	if project_item_id == EMPTY_ITEM_ID:
		delivery.allow_empty = true
	else:
		delivery.project_item_id = project_item_id
	if number > EMPTY_ITEM_ID:
		delivery.number = number
	if loaded >= 0:
		delivery.loaded = loaded
	return delivery

static func _weapon_bundle(weapon_id: int, ammunition_number: int, loaded_rounds: int) -> AirdropBundle:
	var ammunition := _ammunition_for_weapon(weapon_id)
	var weapon_delivery := _delivery_with_durability(weapon_id, AirdropTable.FULL_DURABILITY)
	weapon_delivery.loaded = loaded_rounds
	return _bundle([weapon_delivery, _delivery(ammunition, ammunition_number)])

static func _delivery_with_durability(project_item_id: int, durability: float) -> AirdropDelivery:
	var delivery := _delivery(project_item_id)
	delivery.durability = durability
	return delivery

static func _ammunition_for_weapon(weapon_id: int) -> int:
	var weapon_type := ItemCreator.get_resource(weapon_id) as RangedWeaponResource
	return weapon_type.ammo_types[0].id

static func _rows(group: AirdropTable.DropGroup) -> Array:
	match group:
		AirdropTable.DropGroup.DEFENSE_SUPPLIES:
			return [[PROJECT_BARBED_WIRE, PROJECT_BARBED_WIRE, PROJECT_LANDMINE,
				PROJECT_LANDMINE, PROJECT_CLAYMORE, PROJECT_CLAYMORE]]
		AirdropTable.DropGroup.MAINTENANCE:
			return []
	return []
