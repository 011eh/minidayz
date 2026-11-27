extends Node2D

signal impacted(at: Vector2, collider: Object, flight_seconds: float)

enum Style { SPRITE, GLOW, PARTICLES, SMEAR }

const MAX_DISTANCE := 360.0
const FLASH_SECONDS := 1.0 / 15.0
const STREAK_LENGTH := 30.0
const PARTICLE_SECONDS := 0.1
const SMEAR_SHADER := preload("res://test/bullet_motion_smear.gdshader")

var _speed := 600.0
var _direction := Vector2.RIGHT
var _collision_mask := 0
var _frames: Array
var _sprite: Sprite2D
var _streak: Line2D
var _particles: CPUParticles2D
var _smear: ShaderMaterial
var _travelled := 0.0
var _age := 0.0
var _frame_index := -1
var _flying := true
var _tail_remaining := PARTICLE_SECONDS + 0.05


func configure(preset: Dictionary, style: Style, direction: Vector2, collision_mask: int) -> void:
	_speed = preset.speed
	_frames = preset.frames
	_direction = direction
	_collision_mask = collision_mask
	_sprite = Sprite2D.new()
	_sprite.centered = false
	_sprite.region_enabled = true
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.rotation = direction.angle()
	add_child(_sprite)
	match style:
		Style.GLOW:
			var additive := CanvasItemMaterial.new()
			additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			_sprite.material = additive
			_streak = Line2D.new()
			_streak.width = 4.0
			_streak.gradient = Gradient.new()
			_streak.gradient.colors = PackedColorArray([Color(1.0, 0.65, 0.2, 0.0), Color(1.0, 0.94, 0.65, 0.8)])
			_streak.width_curve = Curve.new()
			_streak.width_curve.add_point(Vector2(0.0, 0.0))
			_streak.width_curve.add_point(Vector2(1.0, 1.0))
			_streak.material = additive
			add_child(_streak)
			move_child(_streak, 0)
		Style.PARTICLES:
			_create_particles()
		Style.SMEAR:
			_smear = ShaderMaterial.new()
			_smear.shader = SMEAR_SHADER
			_smear.set_shader_parameter(&"smear_pixels", _speed / 30.0)
			_sprite.material = _smear
	_set_frame(0)


func _create_particles() -> void:
	_particles = CPUParticles2D.new()
	_particles.emitting = false
	_particles.amount = 24
	_particles.lifetime = PARTICLE_SECONDS
	_particles.local_coords = false
	_particles.gravity = Vector2.ZERO
	_particles.direction = -_direction
	_particles.spread = 12.0
	_particles.initial_velocity_min = 4.0
	_particles.initial_velocity_max = 12.0
	_particles.scale_amount_min = 1.0
	_particles.scale_amount_max = 2.0
	_particles.color_ramp = Gradient.new()
	_particles.color_ramp.colors = PackedColorArray([Color(1.0, 0.88, 0.45, 0.8), Color(1.0, 0.55, 0.2, 0.0)])
	add_child(_particles)
	move_child(_particles, 0)


func _ready() -> void:
	if _particles != null:
		_particles.emitting = true


func _physics_process(delta: float) -> void:
	if not _flying:
		_tail_remaining -= delta
		if _tail_remaining <= 0.0:
			queue_free()
		return
	_age += delta
	_set_frame(1 if _age >= FLASH_SECONDS else 0)
	var step := minf(_speed * delta, MAX_DISTANCE - _travelled)
	var previous := position
	var next := previous + _direction * step
	var host := get_parent() as Node2D
	var query := PhysicsRayQueryParameters2D.create(host.to_global(previous), host.to_global(next), _collision_mask)
	query.hit_from_inside = true
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		position = host.to_local(hit.position)
		_travelled += previous.distance_to(position)
		impacted.emit(hit.position, hit.collider, _travelled / _speed)
		_finish()
		return
	position = next
	_travelled += step
	if _streak != null:
		_streak.points = PackedVector2Array([-_direction * minf(_travelled, STREAK_LENGTH), Vector2.ZERO])
	if _travelled >= MAX_DISTANCE:
		_finish()


func _set_frame(index: int) -> void:
	if index == _frame_index:
		return
	_frame_index = index
	var frame: Dictionary = _frames[index]
	var region: Rect2 = frame.region
	_sprite.texture = frame.texture
	_sprite.region_rect = region
	_sprite.offset = Vector2(-region.size.x, -frame.baseline)
	if _smear != null:
		var texture_size := _sprite.texture.get_size()
		_smear.set_shader_parameter(&"frame_region", Vector4(region.position.x / texture_size.x,
			region.position.y / texture_size.y, region.size.x / texture_size.x, region.size.y / texture_size.y))
		_smear.set_shader_parameter(&"frame_size", region.size)


func _finish() -> void:
	_flying = false
	_sprite.visible = false
	if _streak != null:
		_streak.visible = false
	if _particles != null:
		_particles.emitting = false
	else:
		queue_free()
