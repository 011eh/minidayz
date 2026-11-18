class_name AirdropCrate
extends Area2D

signal landed
signal opened_changed
signal expired

const DESCENT_SECONDS := 3.0
const DESCENT_HEIGHT := 240.0
const LIFETIME_SECONDS := 300.0
const RECLAIM_INTERVAL := 60.0
const RECLAIM_DISTANCE := 500.0
const FADE_SECONDS := 1.0
const PARACHUTE_ATTACHMENT_Y := -32.0
const FOLDED_PARACHUTE_Y := -12.0
const PARACHUTE_COLLAPSE_SECONDS := 1.0
const MAX_CRATE_ID := 2147483647
const CLOCK_ABSOLUTE_TOLERANCE := 0.000000001
const CLOCK_RELATIVE_TOLERANCE := 0.000000000000001

@export var group: AirdropTable.DropGroup = AirdropTable.DropGroup.NORMAL
var crate_id := 0
var system: AirdropSystem
var age := 0.0
var opened := false
var fading := false
var fade_remaining := FADE_SECONDS
var _age_error := 0.0
var _pending_position: Array = []

func _init() -> void:
	collision_layer = 0
	collision_mask = PhysicsLayers.PLAYER_SENSOR
	monitorable = false

func _ready() -> void:
	if not _pending_position.is_empty():
		global_position = Vector2(_pending_position[0], _pending_position[1])
		_pending_position.clear()
	area_entered.connect(_on_sensor_entered)
	_refresh()

func _on_sensor_entered(sensor: Area2D) -> void:
	if sensor is HeatProbe:
		# Item creation must wait until physics contact queries have finished.
		_open_sensor.call_deferred(weakref(sensor))

func _open_sensor(reference: WeakRef) -> void:
	var sensor := reference.get_ref() as HeatProbe
	if WorldActionContext.is_live(sensor):
		try_open(sensor.get_parent() as Player)

func is_landed() -> bool:
	return age >= DESCENT_SECONDS

func is_active() -> bool:
	return not fading and not opened and WorldActionContext.is_live(self)

func try_open(actor: Player) -> bool:
	if not is_active() or not is_landed() or not WorldActionContext.belongs_to(self, actor) \
			or not can_process() or not actor.can_process() or actor.status.health <= 0.0 \
			or not overlaps_area(actor.status.heat_probe) or not is_instance_valid(system) \
			or not WorldActionContext.is_live(system):
		return false
	return system.open_crate(self, actor)

func begin_fade(was_opened: bool) -> void:
	if fading or (is_instance_valid(system) and not system.can_mutate_crates()):
		return
	opened = was_opened
	fading = true
	fade_remaining = FADE_SECONDS
	if opened:
		opened_changed.emit()
	else:
		expired.emit()

func advance(seconds: float) -> void:
	if seconds <= 0.0 or not is_finite(seconds) or (is_instance_valid(system) and not system.can_mutate_crates()):
		return
	if fading:
		fade_remaining = maxf(0.0, fade_remaining - seconds)
		if fade_remaining <= CLOCK_ABSOLUTE_TOLERANCE:
			fade_remaining = 0.0
		_refresh()
		if fade_remaining <= 0.0:
			queue_free()
		return
	var was_landed := is_landed()
	var increment := seconds - _age_error
	var total := age + increment
	_age_error = (total - age) - increment
	age = total
	_refresh()
	if not was_landed and is_landed():
		landed.emit()
		for sensor in get_overlapping_areas():
			_on_sensor_entered(sensor)

func is_reclaim_eligible() -> bool:
	return is_active() and age >= DESCENT_SECONDS + LIFETIME_SECONDS

func reclaim(players: Array[Player]) -> void:
	if is_reclaim_eligible() and _all_players_far(players):
		begin_fade(false)

func _all_players_far(players: Array[Player]) -> bool:
	for actor in players:
		if WorldActionContext.belongs_to(self, actor) \
				and global_position.distance_to(actor.global_position) <= RECLAIM_DISTANCE:
			return false
	return true

func _refresh() -> void:
	$Sprite.frame = AirdropTable.crate_frame(group)
	var height := DESCENT_HEIGHT * maxf(0.0, 1.0 - age / DESCENT_SECONDS)
	$Sprite.position.y = -height
	$Parachute.position.y = -height + PARACHUTE_ATTACHMENT_Y if not is_landed() else FOLDED_PARACHUTE_Y
	$Parachute.frame = 0 if not is_landed() else 4
	$Parachute.modulate.a = 1.0 if not is_landed() else maxf(0.0, 1.0 - (age - DESCENT_SECONDS) / PARACHUTE_COLLAPSE_SECONDS)
	modulate.a = fade_remaining / FADE_SECONDS if fading else 1.0

func to_dict() -> Dictionary:
	var point: Array = _pending_position.duplicate() if not _pending_position.is_empty() else [global_position.x, global_position.y]
	return {"crate_id": crate_id, "group": group, "position": point,
		"age": age, "age_error": _age_error, "opened": opened, "fading": fading,
		"fade_remaining": fade_remaining}

static func valid_record(data: Dictionary) -> bool:
	if not valid_integer(data.get("crate_id"), 1) or not valid_integer(data.get("group"), 0) \
			or not int(data.group) in AirdropTable.DropGroup.values() or not SaveRecord.vector(data.get("position")) \
			or not data.get("opened") is bool or not data.get("fading") is bool:
		return false
	for key in ["age", "fade_remaining", "age_error"]:
		if not SaveRecord.number(data.get(key)):
			return false
	return data.age >= 0.0 and data.fade_remaining >= 0.0 and data.fade_remaining <= FADE_SECONDS \
		and absf(data.age_error) <= maxf(CLOCK_ABSOLUTE_TOLERANCE, data.age * CLOCK_RELATIVE_TOLERANCE) \
		and (not data.opened or data.fading) and (not data.fading or data.age >= DESCENT_SECONDS) \
		and (data.fading or data.fade_remaining == FADE_SECONDS)

static func valid_integer(value: Variant, minimum: int) -> bool:
	return SaveRecord.integer(value, minimum, MAX_CRATE_ID)

func from_dict(data: Dictionary) -> bool:
	if not SaveRecord.json_value(data) or not valid_record(data) or is_queued_for_deletion() \
			or (is_inside_tree() and is_instance_valid(system) and not system.can_mutate_crates()):
		return false
	crate_id = int(data.crate_id)
	group = int(data.group)
	if is_inside_tree():
		global_position = Vector2(data.position[0], data.position[1])
	else:
		_pending_position = data.position.duplicate()
	age = data.age
	_age_error = data.age_error
	opened = data.opened
	fading = data.fading
	fade_remaining = data.fade_remaining
	if is_node_ready():
		_refresh()
	return true
