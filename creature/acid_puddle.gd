class_name AcidPuddle
extends Node2D


const DAMAGE := 5.0
const INFECTION_CHANCE := 0.5
const DEATH_SECONDS := 17.0
const DEATH_SPREAD := 40.0
const TRAIL_SCALE := 0.4
const TRAIL_SECONDS := 2.0

@onready var sprite: Sprite2D = $Sprite
@onready var exposure_area: Area2D = $ExposureArea

var lifetime := DEATH_SECONDS
var delay := 0.0
var rng := RandomNumberGenerator.new()
var _age := 0.0
var _scale := 1.0
var _fade: Tween
var _receivers: Dictionary[Node2D, AcidExposure] = {}

func configure(scale_factor: float, seconds: float, start_delay: float, seed_value: int) -> void:
	_scale = scale_factor
	lifetime = seconds
	delay = start_delay
	rng.seed = seed_value

func _ready() -> void:
	add_to_group(&"acid_puddle")
	z_index = -1
	scale = Vector2.ONE * _scale
	visible = delay <= 0.0
	modulate.a = 0.0
	exposure_area.collision_mask = PhysicsLayers.PLAYER
	exposure_area.body_entered.connect(_on_body_entered)
	exposure_area.body_exited.connect(_on_body_exited)
	_fade = create_tween()
	_fade.pause()
	if delay > 0.0:
		_fade.tween_interval(delay)
		_fade.tween_callback(show)
	var fade_seconds := minf(0.5, lifetime * 0.5)
	_fade.tween_property(self, ^"modulate:a", 1.0, fade_seconds)
	if lifetime > fade_seconds * 2.0:
		_fade.tween_interval(lifetime - fade_seconds * 2.0)
	_fade.tween_property(self, ^"modulate:a", 0.0, fade_seconds)
	_fade.finished.connect(queue_free)

func _exit_tree() -> void:
	for receiver in _receivers.values():
		if is_instance_valid(receiver):
			receiver.leave(self)
	_receivers.clear()

func _physics_process(delta: float) -> void:
	step(delta)

func step(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta) or is_queued_for_deletion():
		return
	_age += delta
	if _fade != null and _fade.is_valid():
		_fade.custom_step(delta)

func is_active() -> bool:
	return _age >= delay and _age < delay + lifetime and not is_queued_for_deletion()

func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group(&"player"):
		return
	var receiver := AcidExposure.for_body(body)
	_receivers[body] = receiver
	receiver.enter(self)

func _on_body_exited(body: Node2D) -> void:
	var receiver := _receivers.get(body) as AcidExposure
	if is_instance_valid(receiver):
		receiver.leave(self)
	_receivers.erase(body)
