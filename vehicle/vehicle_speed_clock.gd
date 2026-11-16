class_name VehicleSpeedClock
extends RefCounted

const INTERVAL := 0.1
const LATE_REBASE_SECONDS := 0.04
const TIME_EPSILON := 0.000000001

var elapsed := 0.0
var _last_sample := 0.0
var _clock_error := 0.0

func advance(seconds: float) -> void:
	if not is_finite(seconds) or seconds <= 0.0:
		return
	var adjusted := seconds - _clock_error
	var next := elapsed + adjusted
	_clock_error = (next - elapsed) - adjusted
	elapsed = next

func consume_if_due() -> bool:
	if elapsed + TIME_EPSILON < _last_sample + INTERVAL:
		return false
	_last_sample += INTERVAL
	if elapsed + TIME_EPSILON >= _last_sample + LATE_REBASE_SECONDS:
		_last_sample = elapsed
	return true
