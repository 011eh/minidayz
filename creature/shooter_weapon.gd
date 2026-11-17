class_name ShooterWeapon
extends Resource


## Weapon carried, fired for sound / muzzle flash and dropped on death (本项目物品 id).
@export var weapon_item_id := -1
## Seconds between bursts while the shooter has its target.
@export var interval := 2.0
## Bullets per burst and the delay between them; `pellets` bullets leave together (shotgun).
@export var burst := 1
@export var burst_gap := 0.0
@export var pellets := 1
## Zombie bullet damage before the fixed −5 against the player.
@export var bullet_damage := 18.0
## Each bullet leaves at the aim angle ± random(spread) degrees.
@export var spread_degrees := 20.0
## Drop: rounds left in the magazine are round(random(mag_drop_max)) with 1/3 chance.
@export var mag_drop_max := 0
## Drop: 1/3 chance of one extra ammo stack (本项目物品 id; -1 none).
@export var bonus_ammo_item_id := -1
