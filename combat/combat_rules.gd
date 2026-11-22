class_name CombatRules
extends RefCounted


const POWER_TIER_DISTANCES := [100.0, 220.0]
const HEADSHOT_BASE_BY_TIER := {3: 20.0, 2: 10.0, 1: 5.0}
const HEADSHOT_MULTIPLIER := 3.0
const PROJECTILE_RANGE := 360.0

static func roll_hit_damage(base: float, rng: RandomNumberGenerator) -> int:
	return roundi(base + rng.randf_range(-base / 4.0, base / 4.0))

## Unrounded (base ± base / 4) × 3 added on a headshot.
static func roll_headshot_bonus(base: float, rng: RandomNumberGenerator) -> float:
	return (base + rng.randf_range(-base / 4.0, base / 4.0)) * HEADSHOT_MULTIPLIER

static func roll_percent_at_most(percent: float, rng: RandomNumberGenerator) -> bool:
	return roundi(rng.randf() * 100.0) <= percent

static func roll_percent_below(percent: float, rng: RandomNumberGenerator) -> bool:
	return roundi(rng.randf() * 100.0) < percent

static func power_tier(travelled: float) -> int:
	if travelled < POWER_TIER_DISTANCES[0]:
		return 3
	if travelled < POWER_TIER_DISTANCES[1]:
		return 2
	return 1

static func headshot_chance(travelled: float, bonus: float) -> float:
	return HEADSHOT_BASE_BY_TIER[power_tier(travelled)] + bonus

static func npc_bullet_damage(raw: float) -> float:
	return raw - GameConfig.scale(&"dmg_reducer")

static func crosshair_frame(dispersion: float, settled: float, widest: float) -> int:
	if dispersion <= settled:
		return 4
	if dispersion < widest / 3.0:
		return 3
	if dispersion < widest * 2.0 / 3.0:
		return 2
	if dispersion < widest:
		return 1
	return 0
