class_name Crop
extends HarvestablePlant

const GROW_TICK_SECONDS := 20.0
const STAGE_SECONDS := 240.0
const WITHER_CHECK_SECONDS := 540.0
const MATURE_SECONDS := 1440.0
const MATURE_FRAME := 6
const WITHERED_FRAME := 7
const FRAME_COUNT := 8
const HARVEST_QUANTITY := 3
const CLEANUP_WAIT_SECONDS := 300.0
const FADE_SECONDS := 10.0
const CLOCK_EPSILON_SECONDS := 1e-9

@export var crop_kind: CropKind
var perk_query: Callable
var planter: WeakRef
var rng := RandomNumberGenerator.new()
var progress := 0.0
var mature := false
var withered := false
var _tick_elapsed := 0.0
var _cleanup_wait_remaining := CLEANUP_WAIT_SECONDS
var _fade_remaining := FADE_SECONDS

func bind_planter(actor: Player) -> void:
	planter = weakref(actor) if WorldActionContext.is_retained(actor) else null
	perk_query = actor.progression.has_perk if WorldActionContext.is_retained(actor) else Callable()

func _ready() -> void:
	_update_sprite()

func apply_spawn_rng(random: RandomNumberGenerator) -> void:
	if random != null:
		rng.seed = random.randi()

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or not WorldActionContext.is_retained(self):
		return
	var remaining := delta
	while remaining > 0.0:
		if withered:
			var wait_elapsed := minf(remaining, _cleanup_wait_remaining)
			_cleanup_wait_remaining = maxf(0.0, _cleanup_wait_remaining - wait_elapsed)
			remaining -= wait_elapsed
			_fade_remaining = maxf(0.0, _fade_remaining - remaining)
			# Decimal step boundaries can leave a floating-point remainder at the removal time.
			if _cleanup_wait_remaining < CLOCK_EPSILON_SECONDS:
				_cleanup_wait_remaining = 0.0
			if _fade_remaining < CLOCK_EPSILON_SECONDS:
				_fade_remaining = 0.0
			modulate.a = _fade_remaining / FADE_SECONDS
			if _fade_remaining <= 0.0:
				queue_free()
			return
		if mature:
			return
		var elapsed := minf(remaining, GROW_TICK_SECONDS - _tick_elapsed)
		remaining -= elapsed
		_tick_elapsed += elapsed
		if _tick_elapsed < GROW_TICK_SECONDS:
			return
		_tick_elapsed = 0.0
		progress += GROW_TICK_SECONDS
		if progress == WITHER_CHECK_SECONDS:
			var unlucky := rng.randi_range(1, 4) == 1
			if unlucky and not _agronom_active():
				_begin_cleanup()
		if not withered and progress >= MATURE_SECONDS:
			progress = MATURE_SECONDS
			mature = true
		_update_sprite()

func frame_index() -> int:
	if withered:
		return WITHERED_FRAME
	return MATURE_FRAME if mature else mini(MATURE_FRAME, floori(progress / STAGE_SECONDS))

func to_dict() -> Dictionary:
	return {"progress": progress, "tick_elapsed": _tick_elapsed, "mature": mature, "withered": withered,
		"cleanup_wait_remaining": _cleanup_wait_remaining, "fade_remaining": _fade_remaining,
		"rng_seed": str(rng.seed), "rng_state": str(rng.state)}

func valid_record(data: Dictionary) -> bool:
	if _harvester != null or not data.get("mature") is bool or not data.get("withered") is bool \
			or not SaveRecord.integer_text(data.get("rng_seed")) or not SaveRecord.integer_text(data.get("rng_state")):
		return false
	for key in ["progress", "tick_elapsed", "cleanup_wait_remaining", "fade_remaining"]:
		if not (data.get(key) is float or data.get(key) is int) or not is_finite(float(data[key])):
			return false
	var value := float(data.progress)
	var elapsed := float(data.tick_elapsed)
	var wait_remaining := float(data.cleanup_wait_remaining)
	var fade := float(data.fade_remaining)
	if value < 0.0 or value > MATURE_SECONDS or fmod(value, GROW_TICK_SECONDS) != 0.0 \
			or elapsed < 0.0 or elapsed >= GROW_TICK_SECONDS or fade < 0.0 or fade > FADE_SECONDS \
			or wait_remaining < 0.0 or wait_remaining > CLEANUP_WAIT_SECONDS \
			or (wait_remaining > 0.0 and fade != FADE_SECONDS) \
			or (not data.withered and (wait_remaining != CLEANUP_WAIT_SECONDS or fade != FADE_SECONDS)) \
			or (data.mature and (data.withered or value != MATURE_SECONDS)) \
			or (not data.withered and data.mature != (value == MATURE_SECONDS)) \
			or (data.withered and value not in [WITHER_CHECK_SECONDS, MATURE_SECONDS]) \
			or ((data.mature or data.withered) and elapsed != 0.0):
		return false
	return true

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	progress = float(data.progress)
	_tick_elapsed = float(data.tick_elapsed)
	mature = data.mature
	withered = data.withered
	_cleanup_wait_remaining = float(data.cleanup_wait_remaining)
	_fade_remaining = float(data.fade_remaining)
	rng.seed = data.rng_seed.to_int()
	rng.state = data.rng_state.to_int()
	_update_sprite()
	modulate.a = _fade_remaining / FADE_SECONDS if withered else 1.0
	return true

func _agronom_active() -> bool:
	return perk_query.is_valid() and bool(perk_query.call(&"agronom"))

func _has_harvest() -> bool:
	return mature and not withered and crop_kind != null and crop_kind.frames.size() == FRAME_COUNT

func _harvest_resource() -> NumberItemResource:
	return crop_kind.item if crop_kind != null else null

func _harvest_quantity(_actor: Node) -> int:
	return HARVEST_QUANTITY

func _consume_harvest() -> void:
	_begin_cleanup()
	_update_sprite()

func _begin_cleanup() -> void:
	mature = false
	withered = true
	_tick_elapsed = 0.0
	_cleanup_wait_remaining = CLEANUP_WAIT_SECONDS
	_fade_remaining = FADE_SECONDS
	modulate.a = 1.0

func _update_sprite() -> void:
	var sprite := get_node_or_null(^"Sprite") as Sprite2D
	if sprite != null and crop_kind != null and crop_kind.frames.size() == FRAME_COUNT:
		sprite.texture = crop_kind.frames[frame_index()]
		sprite.centered = false
		sprite.offset = crop_kind.sprite_offset
