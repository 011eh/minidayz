class_name SpawnModeController
extends Node

var _world: GameWorld
var _profile: GameModeProfile
var _rng := RandomNumberGenerator.new()
var _remaining := 0.0
var _applied := false

func setup(world: GameWorld) -> void:
	_world = world
	_profile = GameConfig.mode_profile
	_remaining = _profile.spawn_delay_seconds
	_rng.seed = hash([world.ground.world_seed, "spawn_mode"])

func _physics_process(seconds: float) -> void:
	tick(seconds)

func tick(seconds: float) -> void:
	if not is_finite(seconds) or seconds < 0.0 or _applied or not _can_apply():
		return
	_remaining = maxf(0.0, _remaining - seconds)
	if _remaining > 0.0:
		return
	for node in _world.get_tree().get_nodes_in_group(&"zombie_spawn_point"):
		if node is ZombieSpawnPoint and _world.ground.is_ancestor_of(node) \
				and not node.is_queued_for_deletion() \
				and node.frame in [ZombieSpawnPoint.SpawnKind.CIVILIAN, ZombieSpawnPoint.SpawnKind.MILITARY]:
			node.frame = _profile.replacement_frame(_rng)
			# Animal and shooter rules have no military patrol variants.
			node.subtype = ZombieSpawnPoint.MilitaryVariant.STANDARD
	_applied = true

func _can_apply() -> bool:
	return WorldActionContext.is_live(self) and can_process() and WorldActionContext.is_live(_world) \
		and WorldActionContext.is_live(_world.ground) and _world.ground.can_process() \
		and WorldActionContext.is_live(_world.entities) and _world.entities.can_process() \
		and _world.is_world_ready and _world.can_process() \
		and WorldActionContext.is_live(_world.player) and _world.player.can_process() and _world.player.status.health > 0.0 \
		and not _world.world_state.in_bunker

func to_dict() -> Dictionary:
	return {"remaining": _remaining, "applied": _applied, "rng": SaveRecord.rng_to_dict(_rng)}

static func valid_record(data: Dictionary, profile: GameModeProfile) -> bool:
	return data.size() == 3 and data.get("applied") is bool \
		and SaveRecord.number(data.get("remaining"), 0.0, profile.spawn_delay_seconds) \
		and (not data.applied or float(data.remaining) == 0.0) and SaveRecord.valid_rng(data.get("rng"))

func from_dict(data: Dictionary) -> bool:
	if _world == null or _world.is_world_ready or not valid_record(data, _profile):
		return false
	_remaining = float(data.remaining)
	_applied = data.applied
	SaveRecord.restore_rng(_rng, data.rng)
	return true
