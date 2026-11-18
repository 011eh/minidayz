class_name ShootingRangePanel
extends Node2D

signal targets_changed(raised: bool)

const SWITCH_SECONDS := 1.0

var raised := false
var cooldown_remaining := 0.0
var _clock_error := 0.0
var _elapsed := 0.0

func _ready() -> void:
	_apply_state()

func _physics_process(delta: float) -> void:
	advance(delta)

func targets() -> Array[ShootingTarget]:
	var result: Array[ShootingTarget] = []
	if get_parent() != null:
		for node in get_parent().get_children():
			if node is ShootingTarget and WorldActionContext.is_live(node):
				result.append(node)
	return result

func available() -> bool:
	return WorldActionContext.is_live(self) and can_process() \
		and cooldown_remaining == 0.0 and not targets().is_empty()

func press(actor: Player) -> bool:
	if not available() or not WorldActionContext.belongs_to(self, actor) \
			or not actor.can_process() or actor.status.health <= 0.0 or actor.is_driving() \
			or not actor.locks.allows(ControlLocks.INTERACT):
		return false
	var reach := actor.get_node_or_null(^"DetectionArea/ReachArea") as Area2D
	if not WorldActionContext.is_live(reach) or not reach.overlaps_area($Interaction):
		return false
	raised = not raised
	cooldown_remaining = SWITCH_SECONDS
	_clock_error = 0.0
	_elapsed = 0.0
	for target in targets():
		target.set_raised(raised, true)
	targets_changed.emit(raised)
	return true

func advance(seconds: float) -> void:
	if not WorldActionContext.is_live(self) or not can_process() \
			or not is_finite(seconds) or seconds <= 0.0 or cooldown_remaining == 0.0:
		return
	var corrected := seconds - _clock_error
	var elapsed := _elapsed + corrected
	_clock_error = (elapsed - _elapsed) - corrected
	_elapsed = minf(SWITCH_SECONDS, elapsed)
	cooldown_remaining = SWITCH_SECONDS - _elapsed

func to_dict() -> Dictionary:
	return {"raised": raised, "cooldown_remaining": cooldown_remaining, "clock_error": _clock_error}

static func valid_record(data: Dictionary) -> bool:
	var remaining = data.get("cooldown_remaining")
	var error = data.get("clock_error", 0.0)
	if not data.get("raised") is bool or not (remaining is float or remaining is int) \
			or not is_finite(remaining) or remaining < 0.0 or remaining > SWITCH_SECONDS \
			or not (error is float or error is int) or not is_finite(error) or absf(error) > SWITCH_SECONDS:
		return false
	return true

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	var remaining: float = float(data.cooldown_remaining)
	var error: float = float(data.get("clock_error", 0.0))
	raised = data.raised
	cooldown_remaining = remaining
	_clock_error = error
	_elapsed = SWITCH_SECONDS - remaining
	if is_node_ready():
		_apply_state()
	return true

func _apply_state() -> void:
	for target in targets():
		target.set_raised(raised)
