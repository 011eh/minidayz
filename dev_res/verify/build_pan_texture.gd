extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const SPRITE_ANIMATIONS := 7
const ANIMATION_NAME := 0
const ANIMATION_FRAMES := 7
const FRAME_SHEET := 0
const FRAME_X := 2
const FRAME_Y := 3
const FRAME_WIDTH := 4
const FRAME_HEIGHT := 5
const FIRST_FRAME := 0
const SWING_START := 0
const SWING_MIDPOINT := 1
const CELL_SIZE := 32
const COLUMNS := 4
const ROWS := 17
const SHEET_BORDER := 1
const PISTOL_IDLE_ROW := 7
const DOWN_COLUMN := 1
const CROWBAR_DATA := "res://origin/others/文档/datajs_export/objects/object_093.json"
const PAN_DATA := "res://origin/others/文档/datajs_export/objects/object_796.json"
const PAN_PATH := "res://asset/images/equipment/weapon/melee/pan.png"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--reference"], ["--check-only"])
	if args.has("error"):
		print("ERROR " + args.error)
		quit(1)
		return
	var reference := _merge(CROWBAR_DATA, false)
	var expected := _read_image(args.get("--reference", "res://asset/images/equipment/weapon/melee/crowbar.png"))
	if reference.get_size() != expected.get_size():
		print("ERROR 撬棍（本项目物品 id 153）贴图尺寸不同：重建=%s 对照=%s" % [reference.get_size(), expected.get_size()])
		quit(1)
		return
	var different_pixels := 0
	for y in range(expected.get_height()):
		for x in range(expected.get_width()):
			if reference.get_pixel(x, y) != expected.get_pixel(x, y):
				different_pixels += 1
	print("MELEE_REBUILD item=撬棍（本项目物品 id 153） pixels=%d different=%d" % [expected.get_width() * expected.get_height(), different_pixels])
	if different_pixels > 0:
		quit(1)
		return
	if args.has("--check-only"):
		quit(0)
		return
	DirAccess.make_dir_recursive_absolute("res://dev_res/verify/out/textures")
	var reference_error := reference.save_png("res://dev_res/verify/out/textures/crowbar_recreated.png")
	var pan := _merge(PAN_DATA, true)
	var pan_error := pan.save_png(PAN_PATH)
	print("PAN_TEXTURE item=平底锅（本项目物品 id 155；导入物品 id 210） size=%s save=%s" % [pan.get_size(), error_string(pan_error)])
	quit(0 if reference_error == OK and pan_error == OK else 1)

func _merge(data_path: String, use_project_pan_sheets: bool) -> Image:
	var data: Array = JSON.parse_string(FileAccess.get_file_as_string(data_path))
	var animations := {}
	for animation in data[SPRITE_ANIMATIONS]:
		animations[animation[ANIMATION_NAME]] = animation[ANIMATION_FRAMES]
	var cells := [
		["h_twohand_down", FIRST_FRAME], ["h_twohand_up", FIRST_FRAME], ["h_twohand_right", FIRST_FRAME], ["h_twohand_left", FIRST_FRAME],
	]
	for direction in ["down", "up", "right", "left"]:
		for frame in range(COLUMNS):
			cells.append(["h_run_" + direction, frame])
	cells.append_array([
		["h_pistol_up", FIRST_FRAME], ["h_pistol_up", FIRST_FRAME], ["h_twohand_down", FIRST_FRAME], ["h_twohand_down", FIRST_FRAME],
		["h_pistol_left", FIRST_FRAME], ["h_pistol_left", FIRST_FRAME], ["h_twohand_right", FIRST_FRAME], ["h_twohand_right", FIRST_FRAME],
		["h_pistol_up", FIRST_FRAME], ["h_pistol_down", FIRST_FRAME], ["h_pistol_left", FIRST_FRAME], ["h_pistol_right", FIRST_FRAME],
		["h_pistol_up", FIRST_FRAME], ["h_pistol_down", FIRST_FRAME], ["h_pistol_left", FIRST_FRAME], ["h_pistol_right", FIRST_FRAME],
		["using_item", FIRST_FRAME], ["using_item", FIRST_FRAME], ["using_item", FIRST_FRAME], ["on_ground", FIRST_FRAME],
		["idle_down", FIRST_FRAME], ["idle_up", FIRST_FRAME], ["idle_right", FIRST_FRAME], ["idle_left", FIRST_FRAME],
	])
	for direction in ["down", "up", "right", "left"]:
		for frame in range(COLUMNS):
			cells.append(["run_" + direction, frame])
	for direction in ["up", "down", "left", "right"]:
		cells.append_array([["axe_" + direction, SWING_START], ["axe_" + direction, SWING_MIDPOINT]])
	var merged := Image.create_empty(COLUMNS * CELL_SIZE, ROWS * CELL_SIZE, false, Image.FORMAT_RGBA8)
	var sheets := {}
	for index in range(cells.size()):
		var cell: Array = cells[index]
		var frame: Array = animations[cell[0]][cell[1]]
		var sheet_path: String = frame[FRAME_SHEET]
		if not sheets.has(sheet_path):
			var path := "res://origin/original_docs/" + sheet_path
			if use_project_pan_sheets and sheet_path.get_file().begins_with("pan-sheet"):
				path = "res://asset/images/equipment/weapon/pan/" + sheet_path.get_file()
			sheets[sheet_path] = _read_image(path)
		var size := Vector2i(frame[FRAME_WIDTH], frame[FRAME_HEIGHT])
		var source := Rect2i(Vector2i(frame[FRAME_X], frame[FRAME_Y]) - Vector2i.ONE * SHEET_BORDER, size + Vector2i.ONE * SHEET_BORDER * 2)
		var destination := Vector2i(index % COLUMNS, index / COLUMNS) * CELL_SIZE
		# Existing atlases retain the sheets' extruded border and center the small ground frame.
		if cell[0] == "on_ground":
			destination += Vector2i(ceil((CELL_SIZE - size.x) / 2.0), ceil((CELL_SIZE - size.y) / 2.0)) - Vector2i.ONE * SHEET_BORDER
		elif index == PISTOL_IDLE_ROW * COLUMNS + DOWN_COLUMN:
			destination.x += 1
		merged.blit_rect(sheets[sheet_path], source, destination)
	return merged

func _read_image(path: String) -> Image:
	var image := Image.new()
	var error := image.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
	assert(error == OK, "无法读取贴图 " + path)
	image.convert(Image.FORMAT_RGBA8)
	return image
