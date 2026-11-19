extends RefCounted

static func sprites_overlap(first: Sprite2D, second: Sprite2D) -> bool:
	if first.texture == null or second.texture == null:
		return false
	var a := first.get_rect()
	var b := second.get_rect()
	if not (first.global_transform * a).intersects(second.global_transform * b):
		return false
	if first.global_transform.determinant() == 0.0 or second.global_transform.determinant() == 0.0:
		return false
	var transform := second.global_transform.affine_inverse() * first.global_transform
	var candidate := (transform.affine_inverse() * b).intersection(a)
	# 每个不透明像素是一个完整单元；变换单元的交集避免漏掉半像素或缩小后的交叠。
	for y in range(maxi(0, floori(candidate.position.y - a.position.y)), mini(ceili(a.size.y), ceili(candidate.end.y - a.position.y))):
		for x in range(maxi(0, floori(candidate.position.x - a.position.x)), mini(ceili(a.size.x), ceili(candidate.end.x - a.position.x))):
			var origin := a.position + Vector2(x, y)
			if not first.is_pixel_opaque(origin + Vector2.ONE * 0.5):
				continue
			var quad := PackedVector2Array([transform * origin, transform * (origin + Vector2.RIGHT),
				transform * (origin + Vector2.ONE), transform * (origin + Vector2.DOWN)])
			var bounds := Rect2(quad[0], Vector2.ZERO)
			for point in quad: bounds = bounds.expand(point)
			bounds = bounds.intersection(b)
			for other_y in range(maxi(0, floori(bounds.position.y - b.position.y)), mini(ceili(b.size.y), ceili(bounds.end.y - b.position.y))):
				for other_x in range(maxi(0, floori(bounds.position.x - b.position.x)), mini(ceili(b.size.x), ceili(bounds.end.x - b.position.x))):
					var other := b.position + Vector2(other_x, other_y)
					if second.is_pixel_opaque(other + Vector2.ONE * 0.5) and _pixel_intersects(quad, other):
						return true
	return false

static func _pixel_intersects(quad: PackedVector2Array, origin: Vector2) -> bool:
	var square := PackedVector2Array([origin, origin + Vector2.RIGHT, origin + Vector2.ONE, origin + Vector2.DOWN])
	var axes: Array[Vector2] = [Vector2.RIGHT, Vector2.DOWN]
	for index in range(4):
		axes.append((quad[(index + 1) % 4] - quad[index]).orthogonal())
	for axis in axes:
		var a_min := INF
		var a_max := -INF
		var b_min := INF
		var b_max := -INF
		for point in quad:
			a_min = minf(a_min, point.dot(axis))
			a_max = maxf(a_max, point.dot(axis))
		for point in square:
			b_min = minf(b_min, point.dot(axis))
			b_max = maxf(b_max, point.dot(axis))
		if a_max <= b_min or b_max <= a_min:
			return false
	return true

class EngineLog extends Logger:
	var _mutex := Mutex.new()
	var _events: Array[Dictionary] = []

	func _log_error(function: String, file: String, line: int, code: String,
			rationale: String, _editor_notify: bool, error_type: int,
			script_backtraces: Array[ScriptBacktrace]) -> void:
		var source := file
		if not source.begins_with("res://"):
			for backtrace in script_backtraces:
				if backtrace.get_frame_count() > 0:
					source = backtrace.get_frame_file(0)
					break
		_mutex.lock()
		_events.append({
			"source": source, "line": line, "function": function,
			"message": rationale if not rationale.is_empty() else code,
			"type": error_type,
		})
		_mutex.unlock()

	func take_events() -> Array[Dictionary]:
		_mutex.lock()
		var events := _events
		_events = []
		_mutex.unlock()
		return events


static func parse_args(args: PackedStringArray, value_options: PackedStringArray,
		flag_options: PackedStringArray = []) -> Dictionary:
	var values := {}
	var index := 0
	while index < args.size():
		var option := args[index]
		if values.has(option):
			return {"error": "重复参数：%s" % option}
		if option in flag_options:
			values[option] = true
		elif option in value_options:
			index += 1
			if index >= args.size() or args[index].begins_with("--"):
				return {"error": "参数缺少值：%s" % option}
			values[option] = args[index]
		else:
			return {"error": "未知参数：%s" % option}
		index += 1
	return values


static func integer_list(value: String, minimum: int, maximum: int) -> Array[int]:
	var result: Array[int] = []
	for part in value.split(",", true):
		if not part.is_valid_int():
			return []
		var number := part.to_int()
		if number < minimum or number > maximum or number in result:
			return []
		result.append(number)
	return result


static func sorted_cells(cells: Array) -> Array:
	var result := cells.duplicate()
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	return result


static func position_text(position: Vector2) -> String:
	return "%.2f,%.2f" % [roundi(position.x * 100.0) / 100.0,
		roundi(position.y * 100.0) / 100.0]


static func spawned_nodes(template: LocationTemplate) -> Array[Node2D]:
	var result: Array[Node2D] = []
	if template.slots != null:
		for child in template.slots.get_children():
			if child is Node2D and not child is TemplateSlot and not child is ScatterGrid and not child.is_queued_for_deletion():
				result.append(child)
	var markers := template.get_node_or_null("Markers")
	if markers != null:
		for child in markers.get_children():
			if child is ZombieSpawnPoint and not child.is_queued_for_deletion():
				result.append(child)
	return result


static func node_count(node: Node) -> int:
	var count := 1
	for child in node.get_children(true):
		count += node_count(child)
	return count

static func loot_coverage_error(node: Node) -> String:
	if not node is Vehicle and not node is Building:
		var has_search := false
		for child in node.find_children("*", "", true, false):
			if child is SearchableInteraction:
				has_search = true
		if not has_search:
			return ""
	if node.scene_file_path == "res://environment/building/castle.tscn":
		return ""
	for child in node.find_children("*", "", true, false):
		if child is LootPoint:
			return ""
	return "可搜刮物体缺少 LootPoint：" + node.scene_file_path


static func spawn_frame_text(node: Node) -> String:
	if node is ZombieSpawnPoint:
		return "|frame=%d" % node.frame
	if node is Vehicle:
		var sprite := node.get_node_or_null("Sprite") as Sprite2D
		return "|frame=%d" % sprite.frame if sprite != null else "|frame=missing"
	return ""


static func is_dev_event(event: Dictionary) -> bool:
	return event.source.begins_with("res://dev_res/") \
		and not event.source.begins_with("res://dev_res/verify/")


static func event_text(event: Dictionary) -> String:
	return "%s:%d %s: %s" % [event.source, event.line, event.function, event.message]
