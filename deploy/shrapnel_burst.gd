class_name ShrapnelBurst
extends Node2D

signal batch_fired(traces: Array[Dictionary])

const DAMAGE := 75.0
const MIN_RANGE := 75.0
const MAX_RANGE := 225.0
const TRACE_SECONDS := 0.12
const SOUND_DISTANCE := 360.0
const HIT_MASK := PhysicsLayers.WORLD | PhysicsLayers.PLAYER | PhysicsLayers.ENEMY
const MAX_SHARDS_PER_BATCH := 2147483647

var _rng: RandomNumberGenerator
var _batches := PackedInt32Array()
var _interval := 0.0
var _half_angle := PI
var _next_batch := 0
var _remaining := 0.0
var _cleanup_remaining := 0.0
var _traces: Array[Dictionary] = []
var _busy := false
var _configured := false
var _restored := false

func configure(seed_rng: RandomNumberGenerator, batches: PackedInt32Array, interval: float,
		half_angle: float, sound: AudioStream = null) -> bool:
	if is_inside_tree() or seed_rng == null or batches.is_empty() \
			or not is_finite(interval) or interval < 0.0 \
			or not is_finite(half_angle) or half_angle < 0.0 or half_angle > PI:
		return false
	for count in batches:
		if count <= 0:
			return false
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_rng.randi()
	_batches = batches.duplicate()
	_interval = interval
	_half_angle = half_angle
	_cleanup_remaining = TRACE_SECONDS
	if sound != null:
		var audio := AudioStreamPlayer2D.new()
		audio.name = "ExplosionSound"
		audio.stream = sound
		audio.max_distance = SOUND_DISTANCE
		audio.autoplay = true
		add_child(audio)
		_cleanup_remaining = maxf(TRACE_SECONDS, sound.get_length())
	_configured = true
	return true

func _ready() -> void:
	if not _configured:
		queue_free()
		return
	if not _restored:
		advance(0.0)

func _physics_process(delta: float) -> void:
	advance(delta)

func advance(seconds: float) -> void:
	if _busy or not _configured or not WorldActionContext.is_live(self) \
			or not is_finite(seconds) or seconds < 0.0:
		return
	_busy = true
	for trace in _traces:
		trace.remaining -= seconds
	_traces = _traces.filter(func(trace): return trace.remaining > 0.0)
	_remaining -= seconds
	while _next_batch < _batches.size() and _remaining <= 0.0 and WorldActionContext.is_live(self):
		var count := _batches[_next_batch]
		_next_batch += 1
		_remaining += _interval
		var traces: Array[Dictionary] = []
		for index in count:
			if not WorldActionContext.is_live(self):
				break
			var angle := global_rotation + _rng.randf_range(-_half_angle, _half_angle)
			var length := _rng.randf_range(MIN_RANGE, MAX_RANGE)
			var end := global_position + Vector2.RIGHT.rotated(angle) * length
			var hit := _ray_hit(global_position, end)
			var actual_end: Vector2 = hit.get("position", end)
			var receiver := ProjectileHit.resolve(hit.get("collider"), PhysicsLayers.PLAYER | PhysicsLayers.ENEMY)
			if receiver != null:
				var source := DamageInfo.Source.BULLET if receiver is Player \
					or receiver.is_in_group(&"drivable_vehicle") else DamageInfo.Source.TRAP
				var amount := _target_damage(receiver)
				ProjectileHit.deliver(receiver, DamageInfo.new(amount, source, self))
			traces.append({"angle": angle, "range": length, "end": actual_end, "hit": receiver != null})
			_traces.append({"end": actual_end, "remaining": TRACE_SECONDS})
		batch_fired.emit(traces)
	if _next_batch >= _batches.size():
		_cleanup_remaining -= seconds
		if _cleanup_remaining <= 0.0:
			queue_free()
	queue_redraw()
	_busy = false

func _target_damage(receiver: Node) -> float:
	if receiver is Player:
		return DAMAGE - GameConfig.scale(&"dmg_reducer")
	if receiver.is_in_group(&"structure"):
		return DAMAGE
	var rolled := DAMAGE + _rng.randf_range(-DAMAGE / 4.0, DAMAGE / 4.0)
	if receiver is CreatureBody and receiver.resource.behavior == CreatureResource.Behavior.WOLF:
		return rolled
	return roundf(rolled)

func _ray_hit(from: Vector2, to: Vector2) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, HIT_MASK)
	query.collide_with_areas = true
	query.hit_from_inside = true
	var space := get_world_2d().direct_space_state
	var ignored: Array[RID] = []
	while true:
		query.exclude = ignored
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return hit
		var collider := hit.collider as Node
		var receiver := collider.body as Node if collider is BulletHitbox else collider
		if WorldActionContext.belongs_to(collider, self) and WorldActionContext.is_live(receiver) \
				and WorldActionContext.world_owner(receiver) == WorldActionContext.world_owner(self) \
				and not (receiver is CreatureBody and receiver.is_dead) \
				and not (receiver is Player and receiver.status.health <= 0.0) \
				and not (receiver is DestructibleStructure and receiver.structure_health.is_destroyed()):
			return hit
		ignored.append(hit.rid)
	return {}

func _draw() -> void:
	for trace in _traces:
		draw_line(Vector2.ZERO, to_local(trace.end), Color(1.0, 0.8, 0.4, trace.remaining / TRACE_SECONDS))

func to_dict() -> Dictionary:
	var traces: Array = []
	for trace in _traces:
		traces.append({"end": [trace.end.x, trace.end.y], "remaining": trace.remaining})
	return {"position": [position.x, position.y], "rotation": rotation, "batches": Array(_batches),
		"interval": _interval, "half_angle": _half_angle, "next_batch": _next_batch,
		"remaining": _remaining, "cleanup_remaining": _cleanup_remaining,
		"rng_seed": str(_rng.seed) if _rng != null else "", "rng_state": str(_rng.state) if _rng != null else "",
		"traces": traces}

func valid_record(data: Dictionary) -> bool:
	if is_inside_tree() or _busy or not WorldActionContext.is_retained(self) \
			or not data.get("batches") is Array or data.batches.is_empty() \
			or not SaveRecord.number(data.get("interval"), 0.0) \
			or not SaveRecord.number(data.get("half_angle"), 0.0, PI) \
			or not SaveRecord.integer(data.get("next_batch"), 0, data.batches.size()) \
			or not SaveRecord.number(data.get("remaining"), -INF, data.interval) \
			or not SaveRecord.number(data.get("cleanup_remaining"), 0.0) \
			or not SaveRecord.valid_rng({"seed": data.get("rng_seed"), "state": data.get("rng_state")}) \
			or not data.get("traces") is Array:
		return false
	for count in data.batches:
		if not SaveRecord.integer(count, 1, MAX_SHARDS_PER_BATCH):
			return false
	if data.next_batch < data.batches.size() and data.remaining < 0.0:
		return false
	for trace in data.traces:
		if not trace is Dictionary or not SaveRecord.vector(trace.get("end")) \
				or not SaveRecord.number(trace.get("remaining"), 0.0, TRACE_SECONDS) or trace.remaining == 0.0:
			return false
	return true

func can_save() -> bool:
	return _configured and not _busy

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	var batches := PackedInt32Array()
	for count in data.batches:
		batches.append(int(count))
	var traces: Array[Dictionary] = []
	for trace in data.traces:
		traces.append({"end": Vector2(trace.end[0], trace.end[1]), "remaining": float(trace.remaining)})
	_rng = RandomNumberGenerator.new()
	SaveRecord.restore_rng(_rng, {"seed": data.rng_seed, "state": data.rng_state})
	_batches = batches
	_interval = float(data.interval)
	_half_angle = float(data.half_angle)
	_next_batch = int(data.next_batch)
	_remaining = float(data.remaining)
	_cleanup_remaining = float(data.cleanup_remaining)
	_traces = traces
	_configured = true
	_restored = true
	return true
