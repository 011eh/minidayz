class_name SaveRecord
extends RefCounted

const MAX_SAFE_JSON_INTEGER := 9007199254740991

static func number(value: Variant, minimum: float = -INF, maximum: float = INF) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and float(value) >= minimum and float(value) <= maximum

static func integer(value: Variant, minimum: int = 0, maximum: int = MAX_SAFE_JSON_INTEGER) -> bool:
	if value is int:
		return value >= minimum and value <= maximum
	return value is float and number(value, minimum, maximum) and value == floor(value)

static func integer_text(value: Variant) -> bool:
	return value is String and value.is_valid_int() and str(value.to_int()) == value

static func vector(value: Variant) -> bool:
	return value is Array and value.size() == 2 and number(value[0]) and number(value[1]) \
		and Vector2(value[0], value[1]).is_finite()

static func rng_to_dict(rng: RandomNumberGenerator) -> Dictionary:
	return {"seed": str(rng.seed), "state": str(rng.state)}

static func valid_rng(record: Variant) -> bool:
	return record is Dictionary and integer_text(record.get("seed")) and integer_text(record.get("state"))

static func restore_rng(rng: RandomNumberGenerator, record: Dictionary) -> bool:
	if not valid_rng(record):
		return false
	rng.seed = record.seed.to_int()
	rng.state = record.state.to_int()
	return true

static func json_value(value: Variant) -> bool:
	# Track the current ancestry, allowing shared records but rejecting cycles before JSON traverses them.
	var pending: Array[Dictionary] = [{"value": value, "ancestors": []}]
	while not pending.is_empty():
		var entry: Dictionary = pending.pop_back()
		var current: Variant = entry.value
		if current == null or current is bool or current is String:
			continue
		if current is int:
			if not integer(current, -MAX_SAFE_JSON_INTEGER, MAX_SAFE_JSON_INTEGER):
				return false
			continue
		if current is float:
			if not number(current):
				return false
			continue
		if not (current is Array or current is Dictionary):
			return false
		for ancestor in entry.ancestors:
			if is_same(current, ancestor):
				return false
		var ancestors: Array = entry.ancestors.duplicate()
		ancestors.append(current)
		if current is Dictionary:
			for key in current:
				if not key is String:
					return false
				pending.append({"value": current[key], "ancestors": ancestors})
		else:
			for child in current:
				pending.append({"value": child, "ancestors": ancestors})
	return true
