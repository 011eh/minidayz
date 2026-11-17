class_name CreatureResource
extends Resource

## Per-type data and the family scene that owns its behavior.

enum Faction { ZOMBIE, ANIMAL }
## Which perception / attack pattern the creature follows.
enum Behavior {
	ZOMBIE_MELEE,   ## chase on sight, hit on contact (normal, army, fast, buried)
	SHOOTER,        ## slow approach, bursts at the target
	SCREAMER,       ## stands and screams a huge noise while it sees the player
	TANK,           ## chase, wind-up scream, 2 s charge, stun on walls
	WOLF,           ## chase on sight, bite on contact
	PREY,           ## runs away from the player and from noises (deer, rabbit)
	CROW,           ## flies off when the player comes near; cannot be hurt
}

@export var id: StringName
@export var faction := Faction.ZOMBIE
@export var behavior := Behavior.ZOMBIE_MELEE
@export var scene: PackedScene
@export var collides_at_spawn := true
@export var distance_recyclable := true
## Positive values override the default distance and persistence rule (crow recycling).
@export var recycle_distance := 0.0
@export var max_health := 60
@export var barbed_wire_slow_seconds := 0.0
@export var chase_speed := Vector2(90.0, 100.0)
## Idle walk: every choose(walk_timer_choices) seconds, with `walk_chance`, walk a random way.
@export var walk_speed := Vector2(20.0, 20.0)
@export var walk_seconds := 3.0
@export var walk_timer_choices := PackedFloat32Array([4.0, 7.0, 9.0])
@export_range(0.0, 1.0) var walk_chance := 0.5
## Reaction to a heard noise: move toward it (zombies, wolves) or away (prey) for `alert_seconds`.
@export var alert_speed := Vector2(80.0, 90.0)
@export var alert_seconds := 2.0
## Random offset added to the heard noise position (± per axis).
@export var alert_jitter := 50.0
@export var hearing_margin := 200.0
## Line-of-sight range used to acquire and keep a target.
@export var detection_radius := 335.0
## Noise raised at the player's position when this creature acquires the player (0 = none).
@export var spot_noise_radius := 400.0

@export_group("Sound")
@export var spotted_sound: AudioStream
@export var attack_sound: AudioStream
@export var contact_hit_sound: AudioStream
@export var damaged_sound: AudioStream
@export var death_sound: AudioStream
@export var takeoff_sound: AudioStream

@export_group("Attack")
@export var structure_damage := 0.0
@export var bear_trap_damage := 0.0
## GameConfig difficulty key for contact damage against the player; empty = no melee.
@export var damage_key: StringName = &"zed_dmg"
@export var damage_multiplier := 1.0
@export var damage_creature := DamageInfo.Creature.ZED_NORMAL
## Seconds between contact hits while touching the player.
@export var attack_interval := 1.0
@export_range(0.0, 1.0) var contact_hit_chance := 0.5
@export var contact_damage_multiplier := 1.0
## Zombie receivers take the headshot extra (DamageInfo.zombie_damage()); animals, screamer do not.
@export var takes_headshots := true

@export_group("Special")
## Starts buried and pops out when the player comes within `emerge_radius`.
@export var starts_hidden := false
@export var emerge_radius := 200.0
@export var hidden_frames: SpriteFrames
## Screamer: noise radius and period while it sees the player.
@export var scream_noise_radius := 0.0
@export var scream_interval := 0.5
## Tank: charge speed / time, wind-up, stun, per-second chance to start a charge.
@export var charge_speed := 0.0
@export var charge_seconds := 2.0
@export var charge_windup := 1.5
@export var stun_seconds := 3.0
@export var charge_chance := 0.0
## Prey: run time after seeing the player.
@export var flee_seconds := 2.0
## Crow: take-off speed / acceleration, fade-out time.
@export var fly_speed := 200.0
@export var fly_acceleration := 50.0
@export var fly_fade_seconds := 3.0
@export var scare_radius := 300.0

@export_group("Death")
@export var skins: Array[CreatureSkin] = []
## Death drop: with `drop_chance`, and only if the player is within `drop_max_distance`, one of
## `drop_items` (本项目物品 id; duplicates are weights) appears 15 px below the body.
@export var drop_items: PackedInt32Array
@export_range(0.0, 1.0) var drop_chance := 0.0
@export var drop_max_distance := 500.0
@export var counts_as_zombie_kill := true

func pick_skin(rng: RandomNumberGenerator) -> CreatureSkin:
	if skins.is_empty():
		return null
	var total := 0.0
	for skin in skins:
		total += maxf(skin.weight, 0.0)
	var roll := rng.randf() * total
	for skin in skins:
		roll -= maxf(skin.weight, 0.0)
		if roll < 0.0:
			return skin
	return skins[-1]

func roll_speed(range_value: Vector2, rng: RandomNumberGenerator) -> float:
	return rng.randf_range(range_value.x, range_value.y)

func contact_damage() -> float:
	if damage_key.is_empty():
		return 0.0
	return GameConfig.scale(damage_key) * damage_multiplier

func has_melee() -> bool:
	return not damage_key.is_empty()
