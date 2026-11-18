class_name BunkerEntrance
extends Node2D

signal entry_requested(actor: Player, entrance: BunkerEntrance)
signal discovered_changed

const REOPEN_SECONDS := 1800.0

var discovered: bool:
	get: return _discovered
var reopen_remaining: float:
	get: return _reopen_remaining

var _discovered := false
var _reopen_remaining := 0.0
var _reopen_elapsed := REOPEN_SECONDS
var _reopen_error := 0.0
var _contacts: Dictionary[int, bool] = {}

func _ready() -> void:
	$Discovery.area_entered.connect(_on_sensor_entered)
	$Discovery.area_exited.connect(_on_sensor_exited)
	_refresh()

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or not WorldActionContext.is_live(self) or not can_process():
		return
	if _reopen_remaining > 0.0:
		var adjusted := delta - _reopen_error
		var advanced := _reopen_elapsed + adjusted
		_reopen_error = (advanced - _reopen_elapsed) - adjusted
		_reopen_elapsed = advanced
		_reopen_remaining = maxf(0.0, REOPEN_SECONDS - _reopen_elapsed)
		_refresh()

func mark_discovered() -> void:
	if _discovered:
		return
	_discovered = true
	discovered_changed.emit()

func request_entry(actor: Player) -> void:
	if not WorldActionContext.belongs_to(self, actor) or actor.is_driving() \
			or not actor.locks.allows(ControlLocks.INTERACT) or not can_process() or actor.status.health <= 0.0:
		return
	var reach := actor.detection_area.reach_area
	var interaction := get_node_or_null("Interaction") as InteractionArea
	if not WorldActionContext.is_live(reach) or interaction == null or not interaction.can_interact() \
			or not reach.overlaps_area(interaction):
		return
	mark_discovered()
	if _reopen_remaining > 0.0:
		actor.show_message(tr("Bunker closed"))
		return
	entry_requested.emit(actor, self)

func close_after_exit() -> void:
	_reopen_remaining = REOPEN_SECONDS
	_reopen_elapsed = 0.0
	_reopen_error = 0.0
	_refresh()

func to_dict() -> Dictionary:
	return {"discovered": _discovered, "reopen_remaining": _reopen_remaining, "clock_error": _reopen_error}

static func valid_record(data: Dictionary) -> bool:
	var remaining: Variant = data.get("reopen_remaining")
	if not data.get("discovered") is bool or not (remaining is float or remaining is int) \
			or not is_finite(float(remaining)) or remaining < 0.0 or remaining > REOPEN_SECONDS \
			or not SaveRecord.number(data.get("clock_error", 0.0), -REOPEN_SECONDS, REOPEN_SECONDS):
		return false
	return true

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	var changed: bool = _discovered != data.discovered
	_discovered = data.discovered
	_reopen_remaining = float(data.reopen_remaining)
	_reopen_elapsed = REOPEN_SECONDS - _reopen_remaining
	_reopen_error = float(data.get("clock_error", 0.0))
	_refresh()
	if changed:
		discovered_changed.emit()
	return true

func _refresh() -> void:
	if is_node_ready():
		$Sprite.self_modulate = Color(0.55, 0.55, 0.55) if _reopen_remaining > 0.0 else Color.WHITE

func _on_sensor_entered(area: Area2D) -> void:
	if not area is HeatProbe:
		return
	var actor := area.get_parent() as Player
	if WorldActionContext.belongs_to(self, actor):
		mark_discovered()
		var contact_id := area.get_instance_id()
		if not _contacts.has(contact_id):
			_contacts[contact_id] = true
			call_deferred("_request_contact", contact_id)

func _request_contact(contact_id: int) -> void:
	var sensor := instance_from_id(contact_id) as Area2D
	if WorldActionContext.is_live(sensor) and $Discovery.overlaps_area(sensor):
		request_entry(sensor.get_parent() as Player)

func _on_sensor_exited(area: Area2D) -> void:
	# Player migration leaves the disabled surface sensor; preserve that contact until a real walk away.
	call_deferred("_release_contact", area.get_instance_id())

func _release_contact(contact_id: int) -> void:
	var sensor := instance_from_id(contact_id) as Area2D
	if not is_instance_valid(sensor) or (can_process() and WorldActionContext.is_live(sensor) \
			and not BunkerContact.overlaps_current_shapes($Discovery, sensor)):
		_contacts.erase(contact_id)
