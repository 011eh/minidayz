extends Node2D

## Debug-only firing range: test dummies, a wall and a starter loadout. Not used by the real world.

const LOADOUT := [
	ItemTestIds.PROJECT_MOUNTAIN_BACKPACK, ItemTestIds.PROJECT_CROWBAR, ItemTestIds.PROJECT_M4_CARBINE, ItemTestIds.PROJECT_PM,
]
const AMMO := {ItemTestIds.PROJECT_556_AMMO: 90, ItemTestIds.PROJECT_9X18_AMMO: 32, ItemTestIds.PROJECT_12CAL_AMMO: 20}

@onready var player: Player = $Entities/Player
@onready var loot_service: LootService = $LootSystem

func _ready() -> void:
	player.inventory.world_root = self
	loot_service.bind_world(self, $Entities, [player], GameConfig.map_seed)
	player.item_drop_target.register_ground_item = loot_service.register_ground_item
	$UI/StatusUI.setup(player.status)
	$UI/InventoryUI.setup(player)
	$UI/WeaponHUD.setup(player)
	for project_item_id in LOADOUT:
		player.inventory.put_to_inventory(ItemCreator.create_item_from_id(project_item_id))
	for project_item_id in AMMO:
		var ammo := ItemCreator.create_item_from_id(project_item_id) as NumberItem
		ammo.number = AMMO[project_item_id]
		if not player.inventory.store_item(ammo):
			ammo.free()
	for type in [PlayerInventory.EquipmentType.MAIN_WEAPON, PlayerInventory.EquipmentType.PISTOL]:
		var weapon := player.inventory.equipment_slots[type] as RangedWeapon
		var ammo := player.ranged_firer.find_reload_ammo(weapon)
		if ammo != null:
			weapon.reload(ammo)
