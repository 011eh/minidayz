extends WeaponResource

class_name RangedWeaponResource

## AUTOMATIC fires while the trigger is held every `attack_rate` seconds; the others fire once per press.
enum FireMode { AUTOMATIC, SEMI_AUTOMATIC, SHOTGUN, BOW }

## Dispersion values are degrees; the aiming model steps them every 0.1 s.
@export
var basic_spread: float
@export
var min_spread: float
@export
var max_spread: float
@export
var spread_per_shot: float
@export
var spread_recovery: float
@export
var mag_size: int
@export
var ammo_types: Array[NumberItemResource] = []
@export
var aim_speed: float
@export
var reload_time: float
@export
var fire_mode: FireMode
@export
var pellets: int = 1
@export
var noise_radius: float
## Added to the precise-shot headshot chance, in percentage points. Not the extra headshot
## damage, which travels as `DamageInfo.headshot_bonus`.
@export
var headshot_chance_bonus: float
