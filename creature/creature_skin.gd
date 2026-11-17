class_name CreatureSkin
extends Resource


@export var frames: SpriteFrames
@export var corpse_frames: SpriteFrames
@export var weight := 1.0
## Replaces the type's max health when > 0.
@export var max_health := 0
## Acid puddles left on death and the delay before they appear.
@export var death_acid_puddles := 0
@export var death_acid_delay := 0.0
## Leaves a small short-lived acid puddle every `acid_trail_interval` seconds while alive (0 = never).
@export var acid_trail_interval := 0.0
## Shooter skins only: weapon loadouts picked with equal chance.
@export var weapons: Array[ShooterWeapon] = []
