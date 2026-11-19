extends SceneTree

## Fits collision shapes to the opaque pixels of a scene's Sprite2D frame.
## Dry run by default; pass --apply to save the scenes. See dev_res/tools/README.md.

const OUT_DIR := "res://dev_res/tools/out/"
const PREVIEW_SCALE := 4
const PREVIEW_PAD := 6.0
const BASE_SCAN_FRACTION := 0.4
const BASE_MAX_RUN_WIDTH := 16
const BASE_MIN_RUN_WIDTH := 2
const BASE_SUPPORT_ROWS := 4
const BASE_DEPTH_STEP := 3
const POLYGON_SNAP := Vector2(0.5, 0.5)

var _alpha_min := 250
var _bottom := 0.0
var _pad_radius := 1.0
var _pad_length := 3.0
var _orient := "auto"
var _length := 0.0
var _median := false
var _cover_path := NodePath()
var _sprite_path := NodePath()
var _shape_path := NodePath()
var _align_x := false
var _apply := false
var _preview := false
var _polygon := false
var _points_text := ""
var _manual_points := PackedVector2Array()
var _polygon_pad := 1.5
var _max_vertices := 8
var _failures := 0


func _initialize() -> void:
	var scenes := _parse_args(OS.get_cmdline_user_args())
	if _polygon and not _validate_polygon_args(scenes):
		quit(1)
		return
	if scenes.is_empty():
		push_error("no scene matched; use --scene <res path> or --dir <res dir> [--match <substring>]")
		quit(1)
		return
	for path in scenes:
		_process_scene(path)
	print("SCENES=%d FAILED=%d APPLIED=%s" % [scenes.size(), _failures, _apply])
	quit(1 if _failures > 0 else 0)


func _parse_args(args: PackedStringArray) -> PackedStringArray:
	var scenes := PackedStringArray()
	var dir := ""
	var match_text := ""
	var i := 0
	while i < args.size():
		var key := args[i]
		var value := args[i + 1] if i + 1 < args.size() else ""
		match key:
			"--scene": scenes.append(value); i += 1
			"--dir": dir = value; i += 1
			"--match": match_text = value; i += 1
			"--sprite": _sprite_path = NodePath(value); i += 1
			"--shape": _shape_path = NodePath(value); i += 1
			"--alpha": _alpha_min = int(value); i += 1
			"--bottom": _bottom = float(value); i += 1
			"--pad-radius": _pad_radius = float(value); i += 1
			"--pad-length": _pad_length = float(value); i += 1
			"--orient": _orient = value; i += 1
			"--length": _length = float(value); i += 1
			"--median": _median = true
			"--cover": _cover_path = NodePath(value); i += 1
			"--align-x": _align_x = true
			"--apply": _apply = true
			"--preview": _preview = true
			"--polygon": _polygon = true
			"--points": _points_text = value; i += 1
			"--pad": _polygon_pad = float(value); i += 1
			"--max-vertices": _max_vertices = int(value); i += 1
			_: push_error("unknown argument: %s" % key)
		i += 1
	if not dir.is_empty():
		var base := dir.trim_suffix("/") + "/"
		for file in DirAccess.get_files_at(base):
			if file.ends_with(".tscn") and (match_text.is_empty() or file.contains(match_text)):
				scenes.append(base + file)
	return scenes


func _validate_polygon_args(scenes: PackedStringArray) -> bool:
	if _shape_path.is_empty() or _polygon_pad < 0.0 or not is_finite(_polygon_pad) \
			or _max_vertices < 3 or _max_vertices > 8 or _alpha_min < 0 or _alpha_min > 255:
		push_error("--polygon requires --shape, --pad >= 0, --max-vertices 3..8 and --alpha 0..255")
		return false
	if _align_x or _bottom != 0.0 or _median or _orient != "auto" or _length != 0.0 \
			or not _cover_path.is_empty() or _pad_radius != 1.0 or _pad_length != 3.0:
		push_error("capsule fitting options cannot be combined with --polygon")
		return false
	if _points_text.is_empty():
		return true
	if scenes.size() != 1:
		push_error("--points requires exactly one scene; coordinates are in scene root space")
		return false
	for pair in _points_text.split(" ", false):
		var xy := pair.split(",")
		if xy.size() != 2 or not xy[0].is_valid_float() or not xy[1].is_valid_float():
			push_error("invalid base point: %s; use --points \"x1,y1 x2,y2 ...\"" % pair)
			return false
		var point := Vector2(float(xy[0]), float(xy[1]))
		if not point.is_finite():
			push_error("base points must be finite")
			return false
		_manual_points.append(point)
	if _manual_points.size() < 3:
		push_error("--points requires at least three non-collinear base points")
		return false
	return true


func _process_scene(path: String) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		_fail(path, "not a PackedScene")
		return
	var root := packed.instantiate(PackedScene.GEN_EDIT_STATE_MAIN) as Node2D
	if root == null:
		_fail(path, "root is not Node2D")
		return
	var sprite := _find_sprite(root)
	if sprite == null:
		_fail(path, "no Sprite2D")
		root.free()
		return

	var frame := _frame_rect(sprite)
	var image := sprite.texture.get_image()
	if image.is_compressed():
		image.decompress()
	var opaque := _opaque_rect(image, frame)
	if not opaque.has_area():
		_fail(path, "frame has no pixel with alpha >= %d" % _alpha_min)
		root.free()
		return
	var band := opaque
	if _bottom > 0.0 and _bottom < opaque.size.y:
		var rows := Rect2i(frame.position.x, opaque.end.y - int(_bottom), frame.size.x, int(_bottom))
		band = _median_row_rect(image, _opaque_rect(image, rows)) if _median else _opaque_rect(image, rows)

	if _align_x:
		var band_center := _frame_to_root(sprite, frame, Vector2(band.get_center().x, 0)).x
		sprite.position.x -= roundf(band_center)

	var opaque_root := _frame_rect_to_root(sprite, frame, opaque)
	var band_root := _frame_rect_to_root(sprite, frame, band)
	print("%s  sprite=%s frame=%s" % [path, sprite.position, frame])
	print("  opaque(alpha>=%d) local=%s band local=%s" % [_alpha_min, opaque_root, band_root])

	var target: CollisionShape2D = null
	var base_points := PackedVector2Array()
	if not _shape_path.is_empty():
		target = root.get_node_or_null(_shape_path) as CollisionShape2D
		if target == null:
			_fail(path, "shape node %s not found" % _shape_path)
			root.free()
			return
		if _polygon:
			base_points = _manual_points if not _manual_points.is_empty() else \
					_detect_base_points(sprite, image, frame, opaque)
			print("  bases(%s)=%s" % ["manual" if not _manual_points.is_empty() else "auto",
					_format_points(base_points)])
			if not _fit_polygon(target, base_points):
				_fail(path, "cannot fit a padded convex polygon covering the bases; inspect --preview or use --points")
				root.free()
				return
			print("  %s -> polygon points=%s pos=%s rot=%s" % [_shape_path,
					_format_points((target.shape as ConvexPolygonShape2D).points), target.position,
					target.rotation_degrees])
		else:
			if not _fit_scene_capsule(path, root, target, band_root):
				root.free()
				return

	if _preview:
		_save_preview(path, root, sprite, image, frame, opaque_root, band_root, target, base_points)
	if _apply:
		_patch_scene_file(path, root, sprite, target)
	root.free()


func _fit_scene_capsule(path: String, root: Node, target: CollisionShape2D, band_root: Rect2) -> bool:
	var fit_rect := band_root
	if _length > 0.0:
		fit_rect = Rect2(band_root.position.x, band_root.end.y - _length, band_root.size.x, _length)
	var min_radius := 0.0
	if not _cover_path.is_empty():
		var cover := root.get_node_or_null(_cover_path) as CollisionShape2D
		if cover == null or cover.shape == null:
			_fail(path, "cover node %s has no shape" % _cover_path)
			return false
		var bounds := _to_root(cover) * cover.shape.get_rect()
		if _orient == "horizontal":
			# Ground footprint: centred on the cover shape, spanning both it and the band.
			min_radius = bounds.size.y / 2.0 + _pad_radius
			var left := minf(fit_rect.position.x, bounds.position.x)
			var right := maxf(fit_rect.end.x, bounds.end.x)
			fit_rect = Rect2(left, bounds.get_center().y, right - left, 0.0)
		else:
			min_radius = bounds.size.x / 2.0 + _pad_radius
			fit_rect = fit_rect.expand(Vector2(fit_rect.get_center().x, bounds.get_center().y))
	_fit_capsule(target, fit_rect, min_radius)
	var capsule := target.shape as CapsuleShape2D
	print("  %s -> capsule r=%s h=%s pos=%s rot=%s" % [_shape_path, capsule.radius, capsule.height,
			target.position, target.rotation_degrees])
	return true

# Text patch instead of PackedScene.pack + ResourceSaver: repacking drops the scene / ext_resource UIDs
# and strips exported values that equal the base defaults. Only the touched properties are rewritten.
func _patch_scene_file(path: String, root: Node, sprite: Sprite2D, target: CollisionShape2D) -> void:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		_fail(path, "cannot read scene text")
		return
	var newline := "\r\n" if text.contains("\r\n") else "\n"
	var lines := text.replace("\r\n", "\n").split("\n")
	if _align_x:
		_set_node_property(lines, root, sprite, "position", var_to_str(sprite.position))
	if target != null:
		var section := _find_node_section(lines, root, target)
		var old_id := _sub_resource_ref(lines, section)
		var shape_type := "ConvexPolygonShape2D" if _polygon else "CapsuleShape2D"
		var new_id := "%s_%s" % [shape_type, _id_suffix(String(root.get_path_to(target)))]
		var base_id := new_id
		var suffix := 2
		while _sub_resource_block(lines, new_id).x >= 0 and \
				(new_id != old_id or text.count('SubResource("%s")' % old_id) != 1):
			new_id = "%s_%d" % [base_id, suffix]
			suffix += 1
		var block := PackedStringArray(['[sub_resource type="%s" id="%s"]' % [shape_type, new_id]])
		if _polygon:
			block.append("points = PackedVector2Array(%s)" % _format_points(
					(target.shape as ConvexPolygonShape2D).points))
		else:
			var capsule := target.shape as CapsuleShape2D
			block.append("radius = %s" % var_to_str(capsule.radius))
			block.append("height = %s" % var_to_str(capsule.height))
		block.append("")
		var old_block := _sub_resource_block(lines, old_id)
		if old_block.x >= 0 and text.count('SubResource("%s")' % old_id) == 1:
			_replace_lines(lines, old_block.x, old_block.y, block)
		else:
			_replace_lines(lines, _first_node_line(lines), _first_node_line(lines), block)
		_set_node_property(lines, root, target, "position", var_to_str(target.position))
		_set_node_property(lines, root, target, "rotation",
				"0.0" if _polygon else ("1.5707964" if is_equal_approx(target.rotation, PI / 2.0) else ""))
		_set_node_property(lines, root, target, "shape", 'SubResource("%s")' % new_id)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail(path, "cannot write scene: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(newline.join(lines))


func _id_suffix(node_path: String) -> String:
	return node_path.to_snake_case().replace("/", "_").replace(".", "_")


func _first_node_line(lines: PackedStringArray) -> int:
	for i in lines.size():
		if lines[i].begins_with("[node "):
			return i
	return lines.size()


func _section_end(lines: PackedStringArray, start: int) -> int:
	var i := start + 1
	while i < lines.size() and not lines[i].begins_with("["):
		i += 1
	while i > start + 1 and lines[i - 1].strip_edges().is_empty():
		i -= 1
	return i


## Returns the header line of the node's section, appending a minimal override section when the
## scene does not override that inherited node yet.
func _find_node_section(lines: PackedStringArray, root: Node, node: Node) -> int:
	var parent_path := String(root.get_path_to(node.get_parent()))
	var name_attr := 'name="%s"' % node.name
	var parent_attr := 'parent="%s"' % parent_path
	for i in lines.size():
		if lines[i].begins_with("[node ") and lines[i].contains(name_attr) and lines[i].contains(parent_attr):
			return i
	if not lines[lines.size() - 1].strip_edges().is_empty():
		lines.append("")
	lines.append('[node name="%s" parent="%s"]' % [node.name, parent_path])
	lines.append("")
	return lines.size() - 2


func _set_node_property(lines: PackedStringArray, root: Node, node: Node, key: String, value: String) -> void:
	var start := _find_node_section(lines, root, node)
	var end := _section_end(lines, start)
	for i in range(start + 1, end):
		if lines[i].begins_with(key + " = "):
			if value.is_empty():
				lines.remove_at(i)
			else:
				lines[i] = "%s = %s" % [key, value]
			return
	if not value.is_empty():
		lines.insert(end, "%s = %s" % [key, value])


func _sub_resource_ref(lines: PackedStringArray, section: int) -> String:
	for i in range(section + 1, _section_end(lines, section)):
		if lines[i].begins_with('shape = SubResource("'):
			return lines[i].get_slice('"', 1)
	return ""


## Line range [start, end) of a sub_resource block including its trailing blank line.
func _sub_resource_block(lines: PackedStringArray, id: String) -> Vector2i:
	if id.is_empty():
		return Vector2i(-1, -1)
	for i in lines.size():
		if lines[i].begins_with("[sub_resource ") and lines[i].contains('id="%s"' % id):
			var end := _section_end(lines, i)
			if end < lines.size() and lines[end].strip_edges().is_empty():
				end += 1
			return Vector2i(i, end)
	return Vector2i(-1, -1)


func _replace_lines(lines: PackedStringArray, start: int, end: int, block: PackedStringArray) -> void:
	for i in range(end - 1, start - 1, -1):
		lines.remove_at(i)
	for i in block.size():
		lines.insert(start + i, block[i])


func _find_sprite(root: Node) -> Sprite2D:
	if not _sprite_path.is_empty():
		return root.get_node_or_null(_sprite_path) as Sprite2D
	var found := root.find_children("*", "Sprite2D", true, false)
	return found[0] as Sprite2D if not found.is_empty() else null


func _frame_rect(sprite: Sprite2D) -> Rect2i:
	var tex_size := Vector2i(sprite.texture.get_size())
	if sprite.region_enabled:
		var region := Rect2i(sprite.region_rect)
		var cell := region.size / Vector2i(sprite.hframes, sprite.vframes)
		return Rect2i(region.position + sprite.frame_coords * cell, cell)
	var size := tex_size / Vector2i(sprite.hframes, sprite.vframes)
	return Rect2i(sprite.frame_coords * size, size)


func _opaque_rect(image: Image, frame: Rect2i) -> Rect2i:
	var min_p := Vector2i(frame.end)
	var max_p := Vector2i(frame.position) - Vector2i.ONE
	for y in range(frame.position.y, frame.end.y):
		for x in range(frame.position.x, frame.end.x):
			if image.get_pixel(x, y).a8 >= _alpha_min:
				min_p = min_p.min(Vector2i(x, y))
				max_p = max_p.max(Vector2i(x, y))
	if max_p.x < min_p.x:
		return Rect2i()
	return Rect2i(min_p, max_p - min_p + Vector2i.ONE)


## Keeps the band rows but replaces the horizontal extent with the median per-row span,
## so a root flare or a stray canopy pixel does not widen a trunk.
func _median_row_rect(image: Image, band: Rect2i) -> Rect2i:
	var lefts: Array[int] = []
	var rights: Array[int] = []
	for y in range(band.position.y, band.end.y):
		var row := _opaque_rect(image, Rect2i(band.position.x, y, band.size.x, 1))
		if row.has_area():
			lefts.append(row.position.x)
			rights.append(row.end.x)
	if lefts.is_empty():
		return band
	lefts.sort()
	rights.sort()
	var left := lefts[lefts.size() / 2]
	var right := rights[rights.size() / 2]
	return Rect2i(left, band.position.y, maxi(right - left, 1), band.size.y)


## Texture pixel position inside the current frame -> scene root space.
func _frame_to_root(sprite: Sprite2D, frame: Rect2i, pixel: Vector2) -> Vector2:
	var local := pixel - Vector2(frame.position) + sprite.offset
	if sprite.centered:
		local -= Vector2(frame.size) / 2.0
	if sprite.flip_h:
		local.x = -local.x
	if sprite.flip_v:
		local.y = -local.y
	return _to_root(sprite) * local


func _frame_rect_to_root(sprite: Sprite2D, frame: Rect2i, rect: Rect2i) -> Rect2:
	var a := _frame_to_root(sprite, frame, Vector2(rect.position))
	var b := _frame_to_root(sprite, frame, Vector2(rect.end))
	return Rect2(a.min(b), (a - b).abs())


func _to_root(node: Node) -> Transform2D:
	var xf := Transform2D.IDENTITY
	var current := node
	while current != null and current.owner != null:
		if current is Node2D:
			xf = (current as Node2D).transform * xf
		current = current.get_parent()
	return xf


func _fit_capsule(target: CollisionShape2D, rect_root: Rect2, min_radius: float) -> void:
	var vertical := rect_root.size.y >= rect_root.size.x
	if _orient == "vertical" or _orient == "horizontal":
		vertical = _orient == "vertical"
	var capsule := CapsuleShape2D.new()
	capsule.radius = snappedf(maxf((rect_root.size.x if vertical else rect_root.size.y) / 2.0 + _pad_radius,
			min_radius), 0.5)
	capsule.height = snappedf(maxf((rect_root.size.y if vertical else rect_root.size.x) + _pad_length * 2.0,
			capsule.radius * 2.0), 0.5)
	target.shape = capsule
	target.position = (_to_root(target.get_parent()).affine_inverse() * rect_root.get_center()).snapped(
			Vector2(0.5, 0.5))
	target.rotation = 0.0 if vertical else PI / 2.0


func _detect_base_points(sprite: Sprite2D, image: Image, frame: Rect2i, opaque: Rect2i) -> PackedVector2Array:
	var points := PackedVector2Array()
	var run := PackedVector2Array()
	var min_y := opaque.end.y - int(opaque.size.y * BASE_SCAN_FRACTION)
	for x in range(frame.position.x, frame.end.x):
		var bottom_y := -1
		for y in range(opaque.end.y - 1, min_y - 1, -1):
			if image.get_pixel(x, y).a8 >= _alpha_min:
				bottom_y = y
				break
		var supported := bottom_y >= min_y + BASE_SUPPORT_ROWS
		if supported:
			for y in range(bottom_y - BASE_SUPPORT_ROWS + 1, bottom_y + 1):
				if not _is_trunk_pixel(image.get_pixel(x, y)):
					supported = false
					break
		if not run.is_empty() and (not supported or absf(bottom_y + 1 - run[-1].y) > BASE_DEPTH_STEP):
			_append_base_run(points, run, sprite, frame)
			run.clear()
		if supported:
			run.append(Vector2(x, bottom_y + 1))
	_append_base_run(points, run, sprite, frame)
	return points


func _is_trunk_pixel(color: Color) -> bool:
	return color.a8 >= _alpha_min and color.r > color.g * 1.1 and color.g > color.b * 1.1


func _append_base_run(points: PackedVector2Array, run: PackedVector2Array, sprite: Sprite2D,
		frame: Rect2i) -> void:
	if run.size() < BASE_MIN_RUN_WIDTH or run.size() > BASE_MAX_RUN_WIDTH:
		return
	var run_points := PackedVector2Array()
	for point in run:
		run_points.append(_frame_to_root(sprite, frame, point))
		run_points.append(_frame_to_root(sprite, frame, point + Vector2.RIGHT))
	points.append_array(_open_hull(run_points))


func _fit_polygon(target: CollisionShape2D, bases: PackedVector2Array) -> bool:
	var hull := _open_hull(bases)
	if hull.size() < 3:
		return false
	if _polygon_pad > 0.0:
		var padded := Geometry2D.offset_polygon(hull, _polygon_pad, Geometry2D.JOIN_MITER)
		if padded.size() != 1:
			return false
		hull = _open_hull(padded[0])
	hull = _simplify_outer_hull(hull)
	if hull.size() < 3:
		return false
	target.position = Vector2.ZERO
	target.rotation = 0.0
	var root_to_shape := _to_root(target).affine_inverse()
	var local_points := PackedVector2Array()
	for point in hull:
		local_points.append((root_to_shape * point).snapped(POLYGON_SNAP))
	local_points = _open_hull(local_points)
	if local_points.size() < 3 or not _covers_points(local_points, root_to_shape * bases):
		return false
	var polygon := ConvexPolygonShape2D.new()
	polygon.points = local_points
	target.shape = polygon
	return true


func _open_hull(points: PackedVector2Array) -> PackedVector2Array:
	var hull := Geometry2D.convex_hull(points)
	if hull.size() > 1 and hull[0] == hull[-1]:
		hull.remove_at(hull.size() - 1)
	return hull


# Removing a vertex would cut off a base. Remove a supporting edge instead, intersecting
# its neighbours outside the hull. Prefer short extensions so acute corners do not become spikes.
func _simplify_outer_hull(hull: PackedVector2Array) -> PackedVector2Array:
	var original := hull
	while hull.size() > _max_vertices:
		var best := PackedVector2Array()
		var best_area := INF
		var best_extension := INF
		for i in hull.size():
			var prev := hull[posmod(i - 1, hull.size())]
			var a := hull[i]
			var b := hull[(i + 1) % hull.size()]
			var next := hull[(i + 2) % hull.size()]
			var intersection: Variant = Geometry2D.line_intersects_line(prev, a - prev, b, next - b)
			if not intersection is Vector2 or not (intersection as Vector2).is_finite():
				continue
			var candidate := PackedVector2Array([intersection])
			for j in hull.size():
				if j != i and j != (i + 1) % hull.size():
					candidate.append(hull[j])
			candidate = _open_hull(candidate)
			if candidate.size() < 3 or candidate.size() >= hull.size() or not _covers_points(candidate, hull):
				continue
			var area := _polygon_area(candidate)
			var extension := INF
			for j in original.size():
				var closest := Geometry2D.get_closest_point_to_segment(intersection, original[j],
						original[(j + 1) % original.size()])
				extension = minf(extension, closest.distance_squared_to(intersection))
			if extension < best_extension or (is_equal_approx(extension, best_extension) and area < best_area):
				best = candidate
				best_area = area
				best_extension = extension
		if best.is_empty():
			return PackedVector2Array()
		hull = best
	return hull


func _covers_points(polygon: PackedVector2Array, points: PackedVector2Array) -> bool:
	for point in points:
		if not Geometry2D.is_point_in_polygon(point, polygon):
			return false
	return true


func _polygon_area(points: PackedVector2Array) -> float:
	var twice_area := 0.0
	for i in points.size():
		twice_area += points[i].cross(points[(i + 1) % points.size()])
	return absf(twice_area) / 2.0


func _format_points(points: PackedVector2Array) -> String:
	var values := PackedStringArray()
	for point in points:
		values.append(var_to_str(point.x))
		values.append(var_to_str(point.y))
	return ", ".join(values)


func _contains(shape_node: CollisionShape2D, root_point: Vector2) -> bool:
	var p := _to_root(shape_node).affine_inverse() * root_point
	var shape := shape_node.shape
	if shape is CircleShape2D:
		return p.length() <= (shape as CircleShape2D).radius
	if shape is RectangleShape2D:
		return Rect2(-(shape as RectangleShape2D).size / 2.0, (shape as RectangleShape2D).size).has_point(p)
	if shape is CapsuleShape2D:
		var capsule := shape as CapsuleShape2D
		var half := maxf(capsule.height / 2.0 - capsule.radius, 0.0)
		return Vector2(p.x, p.y - clampf(p.y, -half, half)).length() <= capsule.radius
	if shape is ConvexPolygonShape2D:
		return Geometry2D.is_point_in_polygon(p, (shape as ConvexPolygonShape2D).points)
	return false


func _save_preview(path: String, root: Node, sprite: Sprite2D, image: Image, frame: Rect2i,
		opaque_root: Rect2, band_root: Rect2, target: CollisionShape2D, base_points: PackedVector2Array) -> void:
	var frame_root := _frame_rect_to_root(sprite, frame, frame)
	var view := frame_root.merge(Rect2(Vector2.ZERO, Vector2.ZERO)).grow(PREVIEW_PAD)
	if _polygon and target != null:
		view = view.merge(_to_root(target) * target.shape.get_rect()).grow(1.0)
	var size := Vector2i(view.size.ceil()) * PREVIEW_SCALE
	var out := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.85, 0.85, 0.85))
	var shapes: Array[CollisionShape2D] = []
	for node in root.find_children("*", "CollisionShape2D", true, false):
		if (node as CollisionShape2D).shape != null:
			shapes.append(node)
	var root_to_frame := _to_root(sprite).affine_inverse()
	var polygon_points := PackedVector2Array()
	if _polygon and target != null:
		polygon_points = _to_root(target) * (target.shape as ConvexPolygonShape2D).points
	for py in size.y:
		for px in size.x:
			var p := view.position + (Vector2(px, py) + Vector2(0.5, 0.5)) / PREVIEW_SCALE
			var color := out.get_pixel(px, py)
			var fp := root_to_frame * p
			if sprite.flip_h:
				fp.x = -fp.x
			if sprite.flip_v:
				fp.y = -fp.y
			fp = fp - sprite.offset + (Vector2(frame.size) / 2.0 if sprite.centered else Vector2.ZERO)
			var tp := Vector2i(fp.floor()) + frame.position
			if frame.has_point(tp):
				color = color.blend(image.get_pixelv(tp))
			for shape_node in shapes:
				if _contains(shape_node, p):
					var tint := Color(1, 0, 1, 0.45) if shape_node == target else Color(1, 0, 0, 0.45)
					color = color.blend(tint)
			if _on_edge(band_root, p):
				color = Color(0, 0.8, 1)
			elif _on_edge(opaque_root, p):
				color = Color(1, 0.85, 0)
			if absf(p.x) < 0.5 / PREVIEW_SCALE * 2 or absf(p.y) < 0.5 / PREVIEW_SCALE * 2:
				color = color.blend(Color(0, 0, 0, 0.35))
			if _polygon and target != null:
				if _on_polygon_edge(polygon_points, p):
					color = Color(1, 0, 1)
				for point in base_points:
					if point.distance_squared_to(p) <= 0.75 * 0.75:
						color = Color(0, 0.8, 1)
						break
			out.set_pixel(px, py, color)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var file := OUT_DIR + path.get_file().get_basename() + ".png"
	var error := out.save_png(file)
	if error != OK:
		_fail(path, "cannot save preview: %s" % error_string(error))
		return
	print("  preview %s" % file)


func _on_polygon_edge(points: PackedVector2Array, p: Vector2) -> bool:
	for i in points.size():
		var closest := Geometry2D.get_closest_point_to_segment(p, points[i], points[(i + 1) % points.size()])
		if closest.distance_squared_to(p) <= 0.25 * 0.25:
			return true
	return false


func _on_edge(rect: Rect2, p: Vector2) -> bool:
	var e := 0.5 / PREVIEW_SCALE * 2
	var inside := rect.grow(e).has_point(p)
	return inside and not rect.grow(-e).has_point(p)


func _fail(path: String, reason: String) -> void:
	_failures += 1
	push_error("%s: %s" % [path, reason])
