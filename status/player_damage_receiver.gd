class_name PlayerDamageReceiver
extends Node

signal hit_taken(info: DamageInfo, health_lost: float)
signal hit_blocked(info: DamageInfo)

@export var inventory: PlayerInventory
@export var player: Player
@export var status: PlayerStatus
var rng := RandomNumberGenerator.new()
var _wiring_error_reported := false

func _ready() -> void:
	if not _valid_wiring():
		_wiring_error_reported = true
		push_error("PlayerDamageReceiver 未接到所属玩家 / 状态 / 库存")

func _valid_wiring() -> bool:
	return is_instance_valid(player) and is_instance_valid(status) and is_instance_valid(inventory) \
		and status.damage_receiver == self and player.is_ancestor_of(status) and player.is_ancestor_of(inventory)

const ZOMBIE_DAMAGE_FLOOR := 5.0
const BLOCKER_CHANCE_BONUS := 10.0
const WEAR_SLOT_BY_ROLL := {
	3: PlayerInventory.EquipmentType.HELMET,
	4: PlayerInventory.EquipmentType.BACKPACK,
	5: PlayerInventory.EquipmentType.CLOTHES,
	6: PlayerInventory.EquipmentType.VEST,
	7: PlayerInventory.EquipmentType.PANTS,
}

func take_damage(info: DamageInfo) -> void:
	if not is_instance_valid(status) or status.damage_receiver != self:
		return
	if not is_instance_valid(status) or info == null or info.amount <= 0.0 or not is_finite(info.amount) or status.health <= 0.0:
		return
	var armor := worn_armor()
	var melee_mode := is_instance_valid(player) and player.weapon_state == PlayerStateMachine.WeaponState.MELEE_WEAPON
	var lost := info.amount
	var bleed_roll := Vector2.ZERO
	var wear_range := Vector2.ZERO
	var spares_tent := false
	match info.source:
		DamageInfo.Source.BULLET:
			lost = info.amount + rng.randi_range(-1, 1) - armor
			bleed_roll = Vector2(3.0, 1.5)
			wear_range = Vector2(10.0, 15.0)
		DamageInfo.Source.MELEE, DamageInfo.Source.ZOMBIE:
			if melee_mode and rng.randf() * 100.0 <= block_percent():
				hit_blocked.emit(info)
				return
			if info.source == DamageInfo.Source.MELEE:
				lost = info.amount + rng.randi_range(-1, 1) - armor
				bleed_roll = Vector2(2.0, 1.5)
				wear_range = Vector2(5.0, 15.0)
			else:
				if melee_mode:
					var jitter := 0 if info.creature == DamageInfo.Creature.ZED_NORMAL else rng.randi_range(-1, 1)
					lost = info.amount + jitter - armor
				else:
					lost = maxf(ZOMBIE_DAMAGE_FLOOR, info.amount - roundf(armor) / 2.0)
				bleed_roll = Vector2(3.0, 2.5)
				wear_range = Vector2(10.0, 25.0) if info.creature == DamageInfo.Creature.WOLF else Vector2(10.0, 15.0)
				spares_tent = true
	lost = maxf(lost, 0.0)
	status.health -= lost
	hit_taken.emit(info, lost)
	if bleed_roll.x > 0.0:
		if rng.randf() * bleed_roll.x >= bleed_roll.y:
			status.start_bleeding()
		_wear_random_gear(wear_range, spares_tent)

func worn_armor() -> float:
	if not is_instance_valid(inventory):
		return 0.0
	var armor := 0.0
	for type in [PlayerInventory.EquipmentType.HELMET, PlayerInventory.EquipmentType.CLOTHES]:
		var gear := inventory.equipment_slots[type] as Gear
		if Item.is_live(gear) and gear.durability > 0.0:
			armor += gear.get_resource().armor
	return armor

func block_percent() -> float:
	if not is_instance_valid(inventory):
		return 0.0
	var weapon := inventory.equipment_slots[PlayerInventory.EquipmentType.MELEE_WEAPON]
	if Item.is_live(weapon) and weapon.resource is MeleeWeaponResource:
		var perk_bonus := BLOCKER_CHANCE_BONUS if is_instance_valid(player) and player.progression.has_perk(&"meleedef") else 0.0
		return weapon.resource.block_chance * 100.0 + perk_bonus
	return 0.0

func _wear_random_gear(wear_range: Vector2, spares_tent: bool) -> void:
	var slot: Variant = WEAR_SLOT_BY_ROLL.get(rng.randi_range(1, 7))
	if slot == null or not is_instance_valid(inventory):
		return
	var gear := inventory.equipment_slots[slot] as Gear
	if not Item.is_live(gear):
		return
	if spares_tent and gear.resource.spares_contact_wear:
		return
	gear.wear(roundf(rng.randf_range(wear_range.x, wear_range.y)))
	if gear.durability <= 0.0:
		inventory.release_broken_gear(gear)
