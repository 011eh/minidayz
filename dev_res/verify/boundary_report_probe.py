from pathlib import Path
import json
import re
import sys


mode = sys.argv[1]

if mode == "evidence":
    project = json.loads(Path("origin/original_docs/data.js").read_text(encoding="utf-8-sig"))["project"]
    object_types = project[3]
    runtime_source = Path("origin/original_docs/c2runtime.js").read_text(encoding="utf-8-sig")
    water_tilemap_object_id = 199
    forest_tilemap_object_id = 202
    sand_tilemap_object_id = 411
    zombie_skin_family_object_id = 941
    tank_skin_object_id = 847
    screamer_skin_object_id = 710
    wolf_skin_object_id = 469
    deer_skin_object_id = 472
    rabbit_skin_object_id = 609
    tile_objects = {
        water_tilemap_object_id: ("water_tilemap", 5),
        forest_tilemap_object_id: ("forest_tilemap", 20),
        sand_tilemap_object_id: ("sand_tilemap", 12),
    }
    for object_id, (name, polygon_count) in tile_objects.items():
        exported = json.loads(Path(f"origin/others/文档/datajs_export/objects/object_{object_id}.json").read_text(encoding="utf-8-sig"))
        assert exported == object_types[object_id]
        polygons = [polygon for polygon in exported[13] if polygon is not None]
        assert len(polygons) == polygon_count
        assert all(len(polygon) >= 6 and len(polygon) % 2 == 0 for polygon in polygons)
        print("COLLISION_POLYGONS", name, "count", len(polygons))
    assert "if (p)" in runtime_source
    assert "this.tile_polys.push(null);" in runtime_source
    assert "tilepoly = this.inst.type.getTilePoly(t);" in runtime_source
    assert "cur_rect.poly = tilepoly ? tilepoly : null;" in runtime_source
    print("TILE_COLLISION_FALLBACK", "custom_polygon_or_full_cell_rectangle", "PASS")
    coastal_fish_nest_object_id = 833
    fish_shadow_animation_object_id = 834
    player_object_id = 172
    west_coast_player_threshold_x = 1000
    east_coast_player_threshold_x = 16500
    west_coastal_nest_x = 500
    east_coastal_nest_x = 17283
    coastal_nest_vertical_offsets = (-100, 0, 100)
    assert "images/fish_nest-sheet0.png" in str(object_types[coastal_fish_nest_object_id])
    assert "images/fish_sprite-sheet1.png" in str(object_types[fish_shadow_animation_object_id])
    events = Path("origin/others/文档/datajs_export/game_events.decoded.txt").read_text(encoding="utf-8-sig").splitlines()
    coast_events = "\n".join(events[22916:22926])
    assert "Every(20)" in coast_events
    assert coast_events.count(f"CreateObject(t{coastal_fish_nest_object_id},") == 2
    assert f"t{coastal_fish_nest_object_id}.Sprite:act.Destroy()" in coast_events
    assert f'CompareX(<, {west_coast_player_threshold_x})' in coast_events
    assert f'CompareX(>, {east_coast_player_threshold_x})' in coast_events
    vertical_offsets_expression = ', '.join(str(offset) for offset in coastal_nest_vertical_offsets)
    for coastal_nest_x in (west_coastal_nest_x, east_coastal_nest_x):
        assert f'CreateObject(t{coastal_fish_nest_object_id}, "zed_resp", {coastal_nest_x}, (t{player_object_id}.Sprite:exp.Y() + System:exp.choose({vertical_offsets_expression})))' in coast_events
    fishing_actions = "\n".join(events[19380:19420])
    assert f"t{coastal_fish_nest_object_id}.Sprite:act.Destroy()" in fishing_actions
    print("COASTAL_NEST_IDENTITY", "asset_and_periodic_create_and_fishing_consume", "PASS")
    creature_objects = {
        zombie_skin_family_object_id: "zombie_skin_family",
        tank_skin_object_id: "tank_skin",
        screamer_skin_object_id: "screamer_skin",
        wolf_skin_object_id: "wolf_skin",
        deer_skin_object_id: "deer_skin",
        rabbit_skin_object_id: "rabbit_skin",
    }
    west_cleanup_x = 500
    east_cleanup_x = 17277
    outside_layout_condition_id = 379
    compare_horizontal_position_condition_id = 96
    less_than_operator = 2
    greater_than_operator = 4
    cleanup_blocks = {}

    def walk_events(node):
        if not isinstance(node, list):
            return
        if len(node) >= 7 and type(node[0]) is int and node[0] == 0 and isinstance(node[2], bool) and isinstance(node[5], list):
            conditions = node[5]
            if len(conditions) == 3 and str(east_cleanup_x) in str(conditions):
                cleanup_blocks[conditions[0][0]] = node
            if len(node) > 7:
                walk_events(node[7])
            return
        for child in node:
            walk_events(child)

    for sheet in project[6]:
        if sheet[0] == "Game_events":
            walk_events(sheet[1])
    assert set(cleanup_blocks) == set(creature_objects)
    for object_id, name in creature_objects.items():
        block = cleanup_blocks[object_id]
        assert block[2] is True
        assert len(block[5]) == 3
        assert block[5][0][1] == outside_layout_condition_id
        assert block[5][1][1] == compare_horizontal_position_condition_id
        assert block[5][2][1] == compare_horizontal_position_condition_id
        assert block[5][1][-1][0][-1] == less_than_operator
        assert block[5][2][-1][0][-1] == greater_than_operator
        assert block[5][1][-1][-1][-1][-1] == west_cleanup_x
        assert block[5][2][-1][-1][-1][-1] == east_cleanup_x
        assert block[6][0][0] == object_id
        assert block[6][0][-1][-1][-1][-1] == 0
        print("CREATURE_CLEANUP", name, "OR", block[2], "conditions", len(block[5]))
    assert "this.orblock = m[2];" in runtime_source
    assert "return this.orblock ? any_true : true;" in runtime_source
    print("CLEANUP_OR_EVALUATION", "any_true_condition_matches", "PASS")
    for outside, x, expected in [(False, 499, True), (False, 500, False), (False, 17277, False), (False, 17278, True), (True, 8000, True)]:
        actual = any([outside, x < west_cleanup_x, x > east_cleanup_x])
        assert actual == expected
        print("CLEANUP_COUNTEREXAMPLE", "outside", outside, "x", x, "clear", actual)
    print("REFERENCE_EVIDENCE", "PASS")
    raise SystemExit(0)

if mode == "prepare":
    source = Path(sys.argv[2]).read_text(encoding="utf-8-sig").splitlines()
    fragment = Path(sys.argv[3]).read_text(encoding="utf-8-sig")
    replacements = re.findall(r"#### 主报告第 (\d+) 行\n\n```markdown\n(.*?)\n```", fragment, re.S)
    assert len(replacements) == 9, len(replacements)
    source_markers = {
        30: "| 西侧 |",
        37: "Tilemap 对象编号",
        46: "- 运行期生物清除",
        47: "- 另有边缘刷新",
        64: "| 沙地碰撞 |",
        68: "| 生物越界 |",
        74: "- `t199`（水域 Tilemap）",
        78: "- 原版是否允许玩家",
        231: "- `t941` 是僵尸皮肤族",
    }
    for line_number, replacement in sorted(replacements, key=lambda pair: int(pair[0]), reverse=True):
        assert source[int(line_number) - 1].startswith(source_markers[int(line_number)])
        source[int(line_number) - 1] = replacement
    Path(sys.argv[4]).write_text("\n".join(source) + "\n", encoding="utf-8")
    print("REPORT_REPLACEMENTS", len(replacements))
    raise SystemExit(0)

report = Path(sys.argv[2]).read_text(encoding="utf-8-sig")
stale = [
    "具体碰撞形状由导出 Tilemap 插件数据承载，原版查不到逐格形状表",
    "t199`（水域 Tilemap）和 `t202`（森林 Tilemap）内部每个非负 Tilemap 单元索引的逐格碰撞形状，原版查不到。只能确认对象级 `Solid` 行为。",
    "玩家 X 小于 1000 时在 X=500 创建一个边缘僵尸刷新点",
    "均在布局外且 X 小于 500 或大于 17277 时被清除",
    "并额外要求 `IsOutsideLayout`",
    "原版资料没有逐格沙地碰撞表",
    "原版是否允许玩家在没有 `Solid` 的 `t411` 沙带上正常行走，原版查不到",
]
corrected = [
    "导出数据还提供逐格多边形表",
    "二十秒事件先销毁带海岸标记的旧鱼窝",
    "任一条件成立便清零相应实例状态",
    "三个条件连接为 OR",
]

if mode == "corrected":
    bad = [item for item in stale if item in report]
    missing = [item for item in corrected if item not in report]
    if bad or missing:
        print("REPORT_CHECK_FAILED", "inaccurate", len(bad), "missing", len(missing))
        raise SystemExit(1)
    print("CORRECTED_ASSERTIONS", len(corrected), "STALE_REJECTED", len(stale))
    raise SystemExit(0)

raise SystemExit(2)
