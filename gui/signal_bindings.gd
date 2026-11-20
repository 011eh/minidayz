class_name SignalBindings
extends RefCounted

var _pairs: Array[Dictionary] = []

func bind(source: Signal, callback: Callable) -> void:
	if not is_instance_valid(source.get_object()) or not callback.is_valid() or source.is_connected(callback):
		return
	if source.connect(callback) == OK:
		_pairs.append({"signal": source, "callback": callback})

func clear() -> void:
	for pair in _pairs:
		var source: Signal = pair.signal
		var callback: Callable = pair.callback
		if is_instance_valid(source.get_object()) and source.is_connected(callback):
			source.disconnect(callback)
	_pairs.clear()
