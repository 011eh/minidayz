class_name VehiclePresentation
extends Node2D

const LIGHT_MASK := preload("res://asset/images/car/car_light-sheet0.png")
const SMOKE_TEXTURE := preload("res://asset/images/effect/eff_car_smoke_particles.png")
const FENCE_IMPACTS: Array[AudioStream] = [preload("res://asset/media/effect/fence_destroy_1.ogg"),
	preload("res://asset/media/effect/fence_destroy_2.ogg")]
const FENCE_SCENES := ["res://environment/objects/obst_fence_h.tscn", "res://environment/objects/obst_fence_v.tscn"]
const BODY_IMPACTS: Array[AudioStream] = [preload("res://asset/media/effect/body_1.ogg"),
	preload("res://asset/media/effect/body_2.ogg")]
const HARD_IMPACTS: Array[AudioStream] = [preload("res://asset/media/car/car_crash_1.ogg"),
	preload("res://asset/media/car/car_crash_2.ogg"), preload("res://asset/media/car/car_crash_3.ogg")]
const SMOKE_LIFETIME := 1.5
const SMOKE_AMOUNT := 9
const SMOKE_FRAME_SIZE := Vector2(7, 7)

static var _light_texture: Texture2D
var headlight := PointLight2D.new()
var smoke := CPUParticles2D.new()
var _vehicle: DrivableVehicle
var _bindings := SignalBindings.new()
var _visual_rng := RandomNumberGenerator.new()

func _init() -> void:
	headlight.name = "Headlight"
	headlight.enabled = false
	headlight.texture = light_texture()
	headlight.rotation = PI
	headlight.range_z_max = RenderingServer.CANVAS_ITEM_Z_MAX
	add_child(headlight)
	smoke.name = "EngineSmoke"
	smoke.emitting = false
	smoke.texture = smoke_texture()
	smoke.amount = SMOKE_AMOUNT
	smoke.lifetime = SMOKE_LIFETIME
	smoke.local_coords = false
	smoke.direction = Vector2.UP
	smoke.spread = 20.0
	smoke.gravity = Vector2.ZERO
	smoke.initial_velocity_min = 12.0
	smoke.initial_velocity_max = 24.0
	smoke.scale_amount_min = 1.5
	smoke.scale_amount_max = 3.0
	smoke.color_ramp = smoke_gradient()
	add_child(smoke)
	_visual_rng.randomize()

func _ready() -> void:
	_vehicle = get_parent() as DrivableVehicle
	_resume()

func _enter_tree() -> void:
	if is_node_ready():
		call_deferred("_resume")

func _exit_tree() -> void:
	_bindings.clear()
	headlight.enabled = false
	smoke.emitting = false

func _resume() -> void:
	if not WorldActionContext.is_live(_vehicle):
		return
	_bindings.bind(_vehicle.impact_occurred, _on_impact)
	_bindings.bind(TimeSystem.day_phase_changed, _on_day_phase_changed)
	_bindings.bind(TimeSystem.run_reset, refresh)
	refresh()

func refresh() -> void:
	if not WorldActionContext.is_live(self) or not WorldActionContext.is_live(_vehicle) or not _vehicle.is_node_ready():
		return
	headlight.position = _vehicle.resource.body_offset \
		+ Vector2(_vehicle.resource.body_size.x * 0.5 + headlight.texture.get_width() * 0.5, 0)
	headlight.enabled = TimeSystem.is_night() and not _vehicle.is_destroyed()
	smoke.position = _vehicle.resource.body_offset + Vector2(_vehicle.resource.body_size.x * 0.25, 0)
	smoke.global_rotation = 0.0
	smoke.emitting = _vehicle.wrecked and not _vehicle.is_destroyed()

func _on_day_phase_changed(_night: bool) -> void:
	refresh()

func _on_impact(position: Vector2, target: Node) -> void:
	if not is_instance_valid(_vehicle):
		return
	var broken_fence := target.scene_file_path in FENCE_SCENES and target.is_queued_for_deletion()
	var candidates := FENCE_IMPACTS if broken_fence else HARD_IMPACTS
	var body_impact: bool = target is CreatureBody and target.resource.id != &"zed_tank"
	if body_impact:
		candidates = BODY_IMPACTS
	var stream := candidates[_visual_rng.randi_range(0, candidates.size() - 1)]
	var audio := play_sound(_vehicle.get_parent(), position, stream)
	if audio != null and body_impact:
		audio.volume_db = -5.0

static func play_sound(parent: Node, position: Vector2, stream: AudioStream) -> AudioStreamPlayer2D:
	if not WorldActionContext.is_live(parent):
		return null
	var audio := AudioStreamPlayer2D.new()
	audio.name = "VehicleSound"
	audio.stream = AudioStreams.one_shot(stream)
	audio.finished.connect(audio.queue_free)
	parent.add_child(audio)
	audio.global_position = position
	if WorldActionContext.is_live(audio):
		audio.play()
	else:
		audio.queue_free()
	return audio

static func light_texture() -> Texture2D:
	if _light_texture == null:
		# The source is a black night-mask cutout; light emission uses its alpha as white intensity.
		var bitmap := LIGHT_MASK.get_image()
		bitmap.convert(Image.FORMAT_RGBA8)
		for y in range(bitmap.get_height()):
			for x in range(bitmap.get_width()):
				bitmap.set_pixel(x, y, Color(1, 1, 1, bitmap.get_pixel(x, y).a))
		_light_texture = ImageTexture.create_from_image(bitmap)
	return _light_texture

static func smoke_texture() -> Texture2D:
	var atlas := AtlasTexture.new()
	atlas.atlas = SMOKE_TEXTURE
	atlas.region = Rect2(Vector2.ZERO, SMOKE_FRAME_SIZE)
	return atlas

static func smoke_gradient() -> Gradient:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)])
	return gradient
