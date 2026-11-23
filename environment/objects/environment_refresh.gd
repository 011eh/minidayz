class_name EnvironmentRefresh
extends Node

const REFILL_GROUP := &"environment_refill"
const REFILL_DISTANCE := 500.0
const SEED_SALT := "environment_refill"

var service: LootProvider
var rng := RandomNumberGenerator.new()
var _cycles := 0
var _timer: Timer
var _world: Node
var _seed := 0
var _source_rng: RandomNumberGenerator
var _syncing := false
var _timer_remaining := 0.0
var _timer_period := 0.0

static func for_context(context: Node) -> EnvironmentRefresh:
	if not WorldActionContext.is_live(context):
		return null
	var provider := LootProvider.service_for(context)
	if not WorldActionContext.is_live(provider) or not provider.has_method("metrics") \
			or not WorldActionContext.is_live(provider.world_root) \
			or not provider.world_root.is_ancestor_of(provider) \
			or (context != provider.world_root and not provider.world_root.is_ancestor_of(context)):
		return null
	for child in provider.get_children():
		if child is EnvironmentRefresh and WorldActionContext.is_live(child):
			return child
	var refresh := EnvironmentRefresh.new()
	refresh.name = "EnvironmentRefresh"
	refresh.service = provider
	provider.add_child(refresh)
	return refresh

func _ready() -> void:
	_timer = service.get("respawn_timer") as Timer
	if _timer != null:
		_timer.timeout.connect(sync)
	_reset_stream()

func _physics_process(_delta: float) -> void:
	if _timer == null or not _active_binding():
		return
	# A manual service step restarts its Timer; ordinary countdown frames need no world scan.
	if _timer.time_left > _timer_remaining or _timer.wait_time != _timer_period \
			or service.world_root != _world or service.get("rng") != _source_rng:
		sync()
	_timer_remaining = _timer.time_left
	_timer_period = _timer.wait_time

func tick(delta: float) -> void:
	if _active_binding() and can_process():
		service.call("tick", delta)
		sync()

func sync() -> void:
	if _syncing or not _active_binding() or not can_process():
		return
	var source_rng := service.get("rng") as RandomNumberGenerator
	var current: int = service.call("metrics").get("cycles", 0)
	if service.world_root != _world or source_rng == null or source_rng != _source_rng or source_rng.seed != _seed or current < _cycles:
		_reset_stream()
		return
	_syncing = true
	while _cycles < current:
		_cycles += 1
		_refill()
	_syncing = false

func _active_binding() -> bool:
	return WorldActionContext.is_live(self) and WorldActionContext.is_live(service) \
		and WorldActionContext.is_live(service.world_root) and service.world_root.is_ancestor_of(service) \
		and service.world_root.is_ancestor_of(self)

func _reset_stream() -> void:
	_world = service.world_root
	var source_rng := service.get("rng") as RandomNumberGenerator
	_source_rng = source_rng
	_seed = source_rng.seed if source_rng != null else 0
	rng.seed = hash([_seed, SEED_SALT])
	_cycles = service.call("metrics").get("cycles", 0)

func to_dict() -> Dictionary:
	sync()
	return {"cycles": _cycles, "rng": SaveRecord.rng_to_dict(rng)}

static func valid_record(data: Dictionary) -> bool:
	return SaveRecord.integer(data.get("cycles")) and SaveRecord.valid_rng(data.get("rng"))

func from_dict(data: Dictionary) -> bool:
	if _syncing or not _active_binding() or not valid_record(data) \
			or not service.get("rng") is RandomNumberGenerator \
			or data.cycles > service.call("metrics").get("cycles", 0):
		return false
	_world = service.world_root
	_source_rng = service.get("rng") as RandomNumberGenerator
	_seed = _source_rng.seed
	_cycles = int(data.cycles)
	SaveRecord.restore_rng(rng, data.rng)
	_timer_remaining = _timer.time_left if _timer != null else 0.0
	_timer_period = _timer.wait_time if _timer != null else 0.0
	return true

func _refill() -> void:
	var players: Array[Node2D] = []
	for actor in service.get("players"):
		if actor is Node2D and WorldActionContext.is_live(actor) and actor.can_process() \
				and WorldActionContext.belongs_to(self, actor) and LootProvider.service_for(actor) == service:
			players.append(actor)
	if players.is_empty():
		return
	for object in get_tree().get_nodes_in_group(REFILL_GROUP):
		if not object is Node2D or not WorldActionContext.is_live(object) or not object.can_process() \
				or not service.world_root.is_ancestor_of(object) or LootProvider.service_for(object) != service:
			continue
		var nearby := false
		for actor in players:
			if object.global_position.distance_to(actor.global_position) < REFILL_DISTANCE:
				nearby = true
				break
		if not nearby:
			object.refill(rng)
