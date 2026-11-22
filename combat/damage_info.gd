class_name DamageInfo
extends RefCounted

## ACID: zombie acid puddles take health directly, without armour, block or bleeding.
enum Source { BULLET, MELEE, ZOMBIE, TRAP, FIRE, COLLISION, ACID }
## Refines ZOMBIE hits: plain zombies take no ±1 jitter in melee mode and wolves wear clothing harder.
enum Creature { ANY, ZED_NORMAL, ZED_FAST, ZED_ARMY, WOLF }

var amount: float
var source: Source
var attacker: Node
var is_crit: bool
var creature: Creature
var headshot_bonus := 0.0
const NO_WEAPON_ID := -1
## Project item id; NO_WEAPON_ID means unarmed or a hit without weapon identity.
var weapon_id := NO_WEAPON_ID

func _init(damage: float = 0.0, damage_source: Source = Source.MELEE, damage_attacker: Node = null,
		critical: bool = false, damage_creature: Creature = Creature.ANY) -> void:
	amount = damage
	source = damage_source
	attacker = damage_attacker
	is_crit = critical
	creature = damage_creature

## Damage a zombie takes from this hit: the normal roll plus any headshot extra.
func zombie_damage() -> float:
	return amount + headshot_bonus
