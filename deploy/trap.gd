class_name Trap
extends Area2D

signal triggered(target: Node2D)
signal armed_changed(armed: bool)

enum Kind { BEAR_TRAP, LANDMINE, CLAYMORE }

const CLAYMORE_BATCH_INTERVAL := 0.05
const LANDMINE_SHARDS := 24
const CLAYMORE_BATCHES := [7, 6, 8]
const LANDMINE_NOISE_RADIUS := 500.0
const CLAYMORE_NOISE_RADIUS := 1000.0
const BEAR_SOUND := preload("res://asset/media/action/trap_bear_0.ogg")
const EXPLOSION_SOUND := preload("res://asset/media/weapon/f1_explode.ogg")

@export var kind := Kind.BEAR_TRAP
@export var arm_seconds := 0.0

var armed: bool:
	get: return _arm_remaining <= 0.0 and not _triggered
var has_triggered: bool:
	get: return _triggered
var arm_remaining: float:
	get: return _arm_remaining

var _arm_remaining := 0.0
var _triggered := false
var _busy := false
var _rng: RandomNumberGenerator
var _restored := false
var _trigger_target: Node2D
var _trigger_parent: Node
var _trigger_world: Node
var _planter: WeakRef

func configure(seed_rng: RandomNumberGenerator = null, planter: Node = null) -> bool:
	if is_inside_tree() or (kind != Kind.BEAR_TRAP and seed_rng == null):
		return false
	_rng = RandomNumberGenerator.new()
	if seed_rng != null:
		_rng.seed = seed_rng.randi()
	_planter = weakref(planter) if is_instance_valid(planter) else null
	return true

func _ready() -> void:
	if not _restored:
		_arm_remaining = arm_seconds
	body_entered.connect(try_trigger)
	if _triggered:
		queue_free()

func _physics_process(delta: float) -> void:
	advance(delta)

func advance(seconds: float) -> void:
	if _busy or _triggered or not WorldActionContext.is_live(self) \
			or not is_finite(seconds) or seconds <= 0.0 or _arm_remaining <= 0.0:
		return
	_busy = true
	_arm_remaining = maxf(0.0, _arm_remaining - seconds)
	if armed:
		var planter := _planter.get_ref() as Node if _planter != null else null
		_planter = null
		if kind == Kind.BEAR_TRAP and WorldActionContext.belongs_to(planter, self) \
				and planter.get("status") is PlayerStatus and planter.status.health > 0.0:
			planter.call("show_message", tr("Beartrap planted."), &"success")
		armed_changed.emit(true)
	_busy = false

func try_trigger(target: Node2D) -> bool:
	if _busy or not armed or not WorldActionContext.belongs_to(target, self) \
			or WorldActionContext.world_owner(target) != WorldActionContext.world_owner(self) \
			or target is Player or target.is_in_group(&"players") \
			or not target.has_method(&"bear_trap_damage") or not target.has_method(&"take_damage") \
			or (kind != Kind.BEAR_TRAP and _rng == null):
		return false
	var damage: Variant = target.call(&"bear_trap_damage")
	if not (damage is float or damage is int) or not is_finite(float(damage)) or damage <= 0.0 \
			or not _overlaps(target):
		return false
	_triggered = true
	_trigger_target = target
	_trigger_parent = get_parent()
	_trigger_world = WorldActionContext.world_owner(self)
	set_deferred(&"monitoring", false)
	set_deferred(&"collision_mask", 0)
	call_deferred(&"_resolve_trigger", float(damage))
	return true

func _overlaps(target: Node2D) -> bool:
	var own_shape := get_node(^"Shape") as CollisionShape2D
	for child in target.get_children():
		if child is CollisionShape2D and not child.disabled and child.shape != null \
				and own_shape.shape.collide(own_shape.global_transform, child.shape, child.global_transform):
			return true
	return false

func _resolve_trigger(damage: float) -> void:
	if not WorldActionContext.is_live(self):
		return
	if get_parent() != _trigger_parent or WorldActionContext.world_owner(self) != _trigger_world:
		queue_free()
		return
	_busy = true
	if kind == Kind.BEAR_TRAP:
		if WorldActionContext.belongs_to(_trigger_target, self) \
				and WorldActionContext.world_owner(_trigger_target) == _trigger_world:
			_trigger_target.call(&"take_damage", DamageInfo.new(damage, DamageInfo.Source.TRAP, self))
		if not WorldActionContext.is_live(self):
			return
		var audio := AudioStreamPlayer2D.new()
		audio.stream = BEAR_SOUND
		audio.max_distance = ShrapnelBurst.SOUND_DISTANCE
		audio.position = position
		get_parent().add_child(audio)
		audio.finished.connect(audio.queue_free)
		audio.play()
	else:
		var burst := ShrapnelBurst.new()
		var batches := PackedInt32Array([LANDMINE_SHARDS]) if kind == Kind.LANDMINE else PackedInt32Array(CLAYMORE_BATCHES)
		burst.configure(_rng, batches, CLAYMORE_BATCH_INTERVAL,
			PI if kind == Kind.LANDMINE else PI / 2.0, EXPLOSION_SOUND)
		burst.transform = transform
		get_parent().add_child(burst)
		var bus := NoiseBus.find_for(self)
		if WorldActionContext.is_live(bus):
			bus.emit_noise(global_position, LANDMINE_NOISE_RADIUS if kind == Kind.LANDMINE else CLAYMORE_NOISE_RADIUS)
	if WorldActionContext.is_live(self):
		triggered.emit(_trigger_target)
		queue_free()
	_busy = false

func to_dict() -> Dictionary:
	return {"scene": scene_file_path, "kind": kind, "position": [position.x, position.y],
		"rotation": rotation, "armed": armed, "arm_remaining": _arm_remaining, "triggered": _triggered,
		"rng_seed": str(_rng.seed) if _rng != null else "", "rng_state": str(_rng.state) if _rng != null else ""}

func from_dict(data: Dictionary) -> bool:
	if not valid_record(data):
		return false
	if not String(data.rng_seed).is_empty():
		_rng = RandomNumberGenerator.new()
		SaveRecord.restore_rng(_rng, {"seed": data.rng_seed, "state": data.rng_state})
	else:
		_rng = null
	_arm_remaining = float(data.arm_remaining)
	_triggered = data.triggered
	_restored = true
	return true

func valid_record(data: Dictionary) -> bool:
	if is_inside_tree() or _busy or not WorldActionContext.is_retained(self) \
			or not SaveRecord.integer(data.get("kind"), Kind.BEAR_TRAP, Kind.CLAYMORE) \
			or data.kind != kind or not data.get("triggered") is bool \
			or not SaveRecord.number(data.get("arm_remaining"), 0.0, arm_seconds):
		return false
	if not data.get("armed") is bool or data.armed != (data.arm_remaining <= 0.0 and not data.triggered) \
			or (data.triggered and data.arm_remaining > 0.0):
		return false
	return SaveRecord.valid_rng({"seed": data.get("rng_seed"), "state": data.get("rng_state")}) \
		or (kind == Kind.BEAR_TRAP and data.get("rng_seed") == "" and data.get("rng_state") == "")

func planter() -> Node:
	return _planter.get_ref() as Node if _planter != null else null

func can_save() -> bool:
	return not _busy and not _triggered

func bind_planter(actor: Node) -> bool:
	if is_inside_tree() or _busy:
		return false
	_planter = weakref(actor) if _arm_remaining > 0.0 and WorldActionContext.is_retained(actor) else null
	return true
