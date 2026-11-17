extends SceneTree


const StableSave = preload("res://dev_res/stable_save.gd")
const OBJECTS_DIR := "res://origin/others/文档/datajs_export/objects/"
const SHEETS_DIR := "res://asset/images/creature/"
const OUT_DIR := "res://creature/frames/"

const OBJECTS := {
	593: "zed_normal_skin_6", 197: "zed_normal_skin_1", 575: "zed_normal_skin_2", 576: "zed_normal_skin_3",
	579: "zed_normal_skin_4", 580: "zed_normal_skin_5", 712: "zed_normal_skin_acid",
	594: "zed_normal_dead_6", 210: "zed_normal_dead_1", 591: "zed_normal_dead_2", 592: "zed_normal_dead_3",
	587: "zed_normal_dead_4", 589: "zed_normal_dead_5", 711: "zed_normal_dead_acid",
	212: "zed_army_skin_1", 577: "zed_army_skin_2", 578: "zed_army_skin_3",
	213: "zed_army_dead_1", 588: "zed_army_dead_2", 585: "zed_army_dead_3",
	394: "zed_fast_skin_1", 581: "zed_fast_skin_2", 582: "zed_fast_skin_3", 778: "zed_fast_skin_acid",
	396: "zed_fast_dead_1", 599: "zed_fast_dead_2", 600: "zed_fast_dead_3", 777: "zed_fast_dead_acid",
	716: "zed_buried_skin", 715: "zed_buried_dead", 717: "zed_buried_hidden",
	723: "zed_shooter_skin_pistol", 726: "zed_shooter_skin_rifle", 885: "zed_shooter_skin_puncher",
	725: "zed_shooter_dead_pistol", 727: "zed_shooter_dead_rifle", 886: "zed_shooter_dead_puncher",
	710: "zed_screamer_skin", 722: "zed_screamer_dead",
	847: "zed_tank_skin", 849: "zed_tank_dead",
	469: "wolf_skin", 470: "wolf_dead", 472: "deer_skin", 473: "deer_dead", 609: "rabbit_skin", 610: "rabbit_dead",
	687: "crow_skin", 718: "acid_puddle",
}

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var errors := 0
	for object_id in OBJECTS:
		var path := ProjectSettings.globalize_path(OBJECTS_DIR + "object_%03d.json" % object_id)
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not data is Array or data.size() < 8:
			push_error("无法读取数据对象 %d" % object_id)
			errors += 1
			continue
		var frames := SpriteFrames.new()
		frames.remove_animation(&"default")
		for animation in data[7]:
			var anim_name := StringName(animation[0])
			frames.add_animation(anim_name)
			frames.set_animation_speed(anim_name, float(animation[1]))
			frames.set_animation_loop(anim_name, bool(animation[2]))
			for frame in animation[7]:
				var sheet := load(SHEETS_DIR + String(frame[0]).get_file()) as Texture2D
				if sheet == null:
					push_error("缺少贴图 %s" % frame[0])
					errors += 1
					continue
				var atlas := AtlasTexture.new()
				atlas.atlas = sheet
				atlas.region = Rect2(frame[2], frame[3], frame[4], frame[5])
				frames.add_frame(anim_name, atlas)
		var out: String = OUT_DIR + OBJECTS[object_id] + ".tres"
		if StableSave.save(frames, out) != OK:
			errors += 1
		print("FRAMES t%d -> %s animations=%s" % [object_id, out, frames.get_animation_names()])
	print("CREATURE_FRAMES=%d ERRORS=%d" % [OBJECTS.size(), errors])
	quit(1 if errors > 0 else 0)
