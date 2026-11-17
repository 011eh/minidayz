class_name ShooterResource
extends CreatureResource


## Target layers for the shooter's bullets: the player body (layer 3).
@export_flags_2d_physics var target_layers := PhysicsLayers.PLAYER
@export var player_damage_offset := -5.0

func pick_weapon(skin: CreatureSkin, rng: RandomNumberGenerator) -> ShooterWeapon:
	if skin == null or skin.weapons.is_empty():
		return null
	return skin.weapons[rng.randi_range(0, skin.weapons.size() - 1)]
