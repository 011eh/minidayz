class_name VehicleMotion
extends RefCounted

const STOP_EPSILON := 0.001
const COAST_DECELERATION_FACTOR := 0.1
const MAX_DRIFT_ANGLE := PI * 0.5
const SOLID_FRICTION := 0.9

var resource: VehicleResource
var speed := 0.0
var heading := 0.0
var _movement_axis := 0.0
var _profile: DriveProfile
var _max_speed := 0.0
var active_max_speed: float:
	get: return _max_speed if _max_speed > 0.0 else resource.forward.max_speed
var travel_direction: float:
	get: return _movement_axis + (PI if speed < 0.0 else 0.0)
	set(value): _movement_axis = value - (PI if speed < 0.0 else 0.0)
var velocity: Vector2:
	get:
		return Vector2.from_angle(_movement_axis) * speed

func advance(seconds: float, throttle: float, steer: float, engine_running: bool,
		can_steer := true) -> float:
	return advance_controls(seconds, maxf(throttle, 0.0), maxf(-throttle, 0.0), steer,
		engine_running, can_steer)

func advance_controls(seconds: float, forward_input: float, reverse_input: float, steer: float,
		engine_running: bool, can_steer := true, forward_allowed := true, update_profile := true) -> float:
	if resource == null or not resource.is_valid() or not is_finite(seconds) or seconds <= 0.0 \
			or not is_finite(forward_input) or not is_finite(reverse_input) or not is_finite(steer):
		return 0.0
	forward_input = clampf(forward_input, 0.0, 1.0) if forward_allowed else 0.0
	reverse_input = clampf(reverse_input, 0.0, 1.0)
	steer = clampf(steer, -1.0, 1.0)
	if _profile == null:
		_profile = resource.forward
	var fuel_rate := 0.0
	var previous_speed := speed
	if update_profile and forward_input > 0.0:
		if engine_running:
			_profile = resource.forward
			_max_speed = _profile.max_speed
			fuel_rate += resource.fuel_per_second_forward
	elif update_profile:
		# Releasing the accelerator changes drag and steering, but retains the speed limit.
		_profile = resource.stalled
	if engine_running and reverse_input > 0.0:
		_profile = resource.reverse
		_max_speed = _profile.max_speed
		fuel_rate += resource.fuel_per_second_reverse
	var forward := engine_running and forward_input > 0.0
	var reverse := engine_running and reverse_input > 0.0
	if forward and not reverse:
		speed = minf(speed + _profile.acceleration * forward_input * seconds, active_max_speed)
	elif reverse and not forward:
		speed = maxf(speed - _profile.deceleration * reverse_input * seconds, -active_max_speed)
	else:
		speed = move_toward(speed, 0.0, _profile.deceleration * COAST_DECELERATION_FACTOR * seconds)
	if can_steer and speed != 0.0:
		# Control direction is chosen before acceleration; backward steering swaps it again.
		var control_direction := -1.0 if previous_speed <= 0.0 else 1.0
		control_direction *= -1.0 if speed < 0.0 else 1.0
		heading += deg_to_rad(_profile.steer_degrees) * steer * control_direction \
			* absf(speed) / active_max_speed * seconds
	var gap := absf(angle_difference(_movement_axis, heading))
	var recovery := deg_to_rad(_profile.drift_recover_degrees) * seconds + maxf(gap - MAX_DRIFT_ANGLE, 0.0)
	_movement_axis = rotate_toward(_movement_axis, heading, recovery)
	return fuel_rate * seconds

func coast(seconds: float) -> void:
	advance_controls(seconds, 0.0, 0.0, 0.0, false, false, true, false)

func reset(angle: float) -> void:
	speed = 0.0
	heading = angle
	_movement_axis = angle
	_profile = null
	_max_speed = 0.0

func set_speed(value: float) -> void:
	if resource != null and is_finite(value):
		speed = clampf(value, -active_max_speed, active_max_speed)

func bounce(normal: Vector2) -> void:
	if not normal.is_finite() or normal.is_zero_approx() or speed == 0.0:
		return
	_movement_axis = velocity.bounce(normal.normalized()).angle()
	speed = absf(speed) * (1.0 - SOLID_FRICTION)

func accept_velocity(value: Vector2) -> void:
	if not value.is_finite():
		return
	var direction := -1.0 if speed < 0.0 else 1.0
	speed = value.length() * direction if value.length() >= STOP_EPSILON else 0.0
	if speed != 0.0:
		_movement_axis = value.angle() - (PI if speed < 0.0 else 0.0)
