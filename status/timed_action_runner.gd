class_name TimedActionRunner
extends RefCounted

signal active_changed(active: bool)

var deadline := INF
var active := false
var interrupt_on_hit := false
var _complete: Callable
var _cancel: Callable

func begin(now: float, duration: float, on_complete: Callable, on_cancel: Callable = Callable(), hit_interrupt: bool = false) -> bool:
	if active or not is_finite(duration) or duration < 0.0 or not on_complete.is_valid():
		return false
	active = true
	deadline = now + duration
	interrupt_on_hit = hit_interrupt
	_complete = on_complete
	_cancel = on_cancel
	active_changed.emit(true)
	return true

func finish() -> void:
	if not active:
		return
	var callback := _complete
	_clear()
	if callback.is_valid():
		callback.call()

func replace_with(prepared: TimedActionRunner) -> Callable:
	var callback := _cancel if active else Callable()
	deadline = prepared.deadline
	active = prepared.active
	interrupt_on_hit = prepared.interrupt_on_hit
	_complete = prepared._complete
	_cancel = prepared._cancel
	return callback

func cancel() -> void:
	if not active:
		return
	var callback := _cancel
	_clear()
	if callback.is_valid():
		callback.call()

func on_hit() -> void:
	if interrupt_on_hit:
		cancel()

func _clear() -> void:
	active = false
	deadline = INF
	_complete = Callable()
	_cancel = Callable()
	active_changed.emit(false)
