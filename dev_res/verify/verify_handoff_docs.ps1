[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
)

$projectPath = (Resolve-Path $ProjectRoot).Path
$failures = [System.Collections.Generic.List[string]]::new()
$checks = 0

function Check-Text {
    [CmdletBinding()]
    param(
        [string]$RelativePath,
        [string]$ExpectedText,
        [bool]$ShouldExist,
        [string]$Description,
        [string]$EntryLabel
    )

    $script:checks++
    $filePath = Join-Path $projectPath $RelativePath
    if (-not (Test-Path -LiteralPath $filePath)) {
        $script:failures.Add("MISSING $RelativePath")
        return
    }

    $content = Get-Content -LiteralPath $filePath -Raw -Encoding UTF8
    if ($EntryLabel) {
        $entryPrefix = "| $EntryLabel |"
        $content = ($content -split '\r?\n' | Where-Object { $_.StartsWith($entryPrefix) }) -join "`n"
    }
    $exists = $content.Contains($ExpectedText)
    if ($exists -ne $ShouldExist) {
        $expectation = 'present'
        if (-not $ShouldExist) {
            $expectation = 'absent'
        }
        $script:failures.Add("FAIL $Description expected=$expectation")
    }
}

$requiredText = @(
    @('todo/整项目规划/README.md', '制作落点由 `Recipe.drop_at_feet` 决定', 'execution contract uses recipe placement'),
    @('todo/00a-系统接口契约.md', 'SceneTree.change_scene_to_node', 'scene notification is named'),
    @('todo/00a-系统接口契约.md', '等待 `scene_changed`', 'scene initialization waits for completion'),
    @('todo/00a-系统接口契约.md', 'World 的 `tree_exiting` 同步解绑', 'world exit releases bindings'),
    @('todo/00a-系统接口契约.md', '存档绑定保持为空', 'manual scene reentry records empty save binding'),
    @('todo/00a-系统接口契约.md', '不会触发 `scene_changed`', 'manual scene mutation has no notification'),
    @('todo/00a-系统接口契约.md', '`Building.indoor_heat` 在就绪时写入根热源', 'building heat uses root configuration'),
    @('todo/00a-系统接口契约.md', '`InteriorZone` 与 `HeatSource` 共享各场景内的矩形形状资源和变换', 'building regions use scene shapes'),
    @('todo/00a-系统接口契约.md', '35 栋可进室内的建筑', 'building count is retained'),
    @('todo/07-僵尸与生物AI.md', '每个 World 持有独立的 `NoiseBus` 实例', 'creature noise belongs to its world'),
    @('todo/07-僵尸与生物AI.md', '`NoiseBus.find_for(node)` 查找最近祖先下的总线', 'creature noise lookup uses nearest owning ancestor'),
    @('todo/07-僵尸与生物AI.md', '返回 null 时跳过发声', 'creature noise lookup handles missing bus'),
    @('todo/07-僵尸与生物AI.md', 'noise_bus.emit_noise(position, radius)', 'noise example calls the instance method'),
    @('todo/07-僵尸与生物AI.md', 'if noise_bus != null:', 'noise example guards the missing instance'),
    @('todo/07-僵尸与生物AI.md', '仅接受有限坐标及有限正半径', 'noise emission validates coordinates and radius'),
    @('todo/07-僵尸与生物AI.md', '`CreatureBody.bind_services(spawner, noise_bus, voices)`', 'creatures receive their owning bus through injection'),
    @('todo/07-僵尸与生物AI.md', '生物每次入树连接、离树断开，重入恢复一次订阅', 'creature noise subscriptions follow tree lifetime'),
    @('todo/07-僵尸与生物AI.md', '已入树重绑时先断开旧总线', 'creature rebinding releases the old noise bus'),
    @('todo/07-僵尸与生物AI.md', '距离 ≤ radius + resource.hearing_margin', 'noise listeners own their hearing margin'),
    @('todo/00a-系统接口契约.md', '每个 World 持有独立的 `NoiseBus` 实例', 'noise contract uses world instances'),
    @('todo/00a-系统接口契约.md', '`NoiseBus.find_for(node)` 查找最近祖先下的总线', 'noise contract names the ownership lookup'),
    @('todo/00a-系统接口契约.md', '返回 null 时跳过发声', 'noise contract handles missing bus'),
    @('todo/00a-系统接口契约.md', '调用实例的 `emit_noise(position, radius)`', 'noise contract names the public emission method'),
    @('todo/00a-系统接口契约.md', '生物每次入树连接、离树断开，重入恢复一次订阅', 'noise contract retains subscription lifetime'),
    @('todo/00a-系统接口契约.md', '`CreatureBody.bind_services(spawner, noise_bus, voices)`', 'noise contract retains service injection'),
    @('todo/00a-系统接口契约.md', '制作落点由 `Recipe.drop_at_feet` 决定', 'crafting placement follows the recipe'),
    @('todo/00a-系统接口契约.md', '为 false 时先按 STORE 规则完整存放，容量不足落地', 'crafting placement describes storage fallback'),
    @('todo/00a-系统接口契约.md', '基础鱼竿（本项目物品 id 93，Basic Fishing Rod）的配方均为 true', 'crafting contract includes the named tool output'),
    @('todo/00a-系统接口契约.md', '基础鱼竿属于 tool，`Item.is_equipment()` 为 false，落点仍取配方标志', 'crafting placement covers a non-equipment output'),
    @('todo/00a-系统接口契约.md', '将 `recipe.drop_at_feet` 传给 `commit_action`', 'crafting contract preserves transactional placement'),
    @('todo/00a-系统接口契约.md', '所需落地点不可用时拒绝提交', 'crafting contract preserves unavailable drop rejection'),
    @('todo/整项目规划/02-架构定案.md', '制作落点由 `Recipe.drop_at_feet` 决定', 'crafting architecture follows the recipe'),
    @('todo/整项目规划/02-架构定案.md', '为 false 时先按 STORE 规则完整存放，容量不足落地', 'crafting architecture retains storage fallback'),
    @('todo/整项目规划/02-架构定案.md', '基础鱼竿（本项目物品 id 93，Basic Fishing Rod）的配方均为 true', 'crafting architecture includes the named tool output'),
    @('todo/整项目规划/02-架构定案.md', '基础鱼竿属于 tool，`Item.is_equipment()` 为 false，落点仍取配方标志', 'crafting architecture covers a non-equipment output'),
    @('todo/整项目规划/02-架构定案.md', '将 `recipe.drop_at_feet` 传给 `commit_action`', 'crafting architecture retains the transaction entry'),
    @('todo/docs/存档与游戏流程.md', '自动保存、退出保存及死亡删档缺少活动玩家', 'save and death behavior is documented'),
    @('todo/03a-模板槽位数据.md', '原版树簇外观码（`7`）', 'cluster appearance code seven is identified'),
    @('todo/03a-模板槽位数据.md', '原版树簇外观码（`8`）', 'cluster appearance code eight is identified'),
    @('todo/03a-模板槽位数据.md', '原版树簇外观码（`9`）', 'cluster appearance code nine is identified'),
    @('todo/03a-模板槽位数据.md', '原版树簇外观码（`10`）', 'cluster appearance code ten is identified'),
    @('todo/03a-模板槽位数据.md', '大型碰撞体形状帧 `17`', 'first collision shape frame is named'),
    @('todo/03a-模板槽位数据.md', '碰撞体形状帧 `21`', 'second collision shape frame is named'),
    @('todo/03a-模板槽位数据.md', '碰撞体形状帧 `22`', 'third collision shape frame is named'),
    @('todo/03a-模板槽位数据.md', '树簇帧 `3` 与碰撞体形状帧 `23`', 'fourth animation and shape frames are named'),
    @('todo/03a-模板槽位数据.md', 'map_generation.decoded.txt:4651', 'first source branch is cited'),
    @('todo/03a-模板槽位数据.md', ':4661', 'second source branch is cited'),
    @('todo/03a-模板槽位数据.md', ':4672', 'third source branch is cited'),
    @('todo/03a-模板槽位数据.md', ':4683', 'fourth source branch is cited'),
    @('todo/03a-模板槽位数据.md', 'tree_cluster_a.tscn', 'current tree candidate scene is named'),
    @('todo/03a-模板槽位数据.md', 'tree_cluster_d.tscn', 'current final tree candidate scene is named'),
    @('todo/整项目规划/遗留事项.md', '地堡天气与时钟归属', 'weather ownership is recorded'),
    @('todo/整项目规划/遗留事项.md', '并发长期暂停协调', 'pause ownership is recorded'),
    @('todo/整项目规划/遗留事项.md', '地堡被动经验桥接', 'progression bridge is recorded'),
    @('todo/整项目规划/遗留事项.md', '射击场近战桥接', 'melee bridge is recorded'),
    @('todo/整项目规划/遗留事项.md', '帐篷事件刷新点', 'tent refresh point is recorded'),
    @('todo/整项目规划/遗留事项.md', '投掷与手持照明', 'throwable and handheld flare entries are recorded'),
    @('todo/整项目规划/遗留事项.md', '隐藏储物物体', 'storage object work is recorded'),
    @('todo/整项目规划/遗留事项.md', '| 夜视设备 |', 'night vision device work is recorded'),
    @('todo/整项目规划/遗留事项.md', '`todo/08-体温昼夜天气.md:25`', 'night vision device has a current design location'),
    @('todo/整项目规划/遗留事项.md', '同文件 `:103`', 'night vision device retains its additional design location'),
    @('todo/整项目规划/遗留事项.md', '夜视设备尚无物品动作及视觉接入', 'night vision device action and visual boundaries are recorded'),
    @('todo/整项目规划/遗留事项.md', '当前仅有夜视天赋的普通夜幕强度同步', 'night vision perk and device support are distinguished'),
    @('todo/整项目规划/遗留事项.md', '本阶段禁止新增玩法，保留给后续夜视设备功能实现', 'night vision device deferral has a reason'),
    @('todo/整项目规划/遗留事项.md', '原版资料缺口索引', 'source uncertainty index is present'),
    @('todo/整项目规划/遗留事项.md', '| 物理层常量重复维护 |', 'physics layer duplication is recorded'),
    @('todo/整项目规划/遗留事项.md', '`combat/arrow_projectile.gd:7`', 'duplicated arrow layers have a source location'),
    @('todo/整项目规划/遗留事项.md', '`combat/bullet_hitbox.gd:6`', 'duplicated player hitbox layer has a source location'),
    @('todo/整项目规划/遗留事项.md', '`PhysicsLayers`', 'physics layer handoff names the shared declaration'),
    @('todo/整项目规划/遗留事项.md', '本阶段禁止重构，保留给后续战斗维护', 'physics layer deferral has a reason'),
    @('todo/整项目规划/遗留事项.md', '| 苏式背心容量和护甲 |', 'vest capacity and armor uncertainty is explicit'),
    @('todo/整项目规划/遗留事项.md', '| 玩家输入与交互细节 |', 'input source boundaries are indexed'),
    @('todo/整项目规划/遗留事项.md', '| 制作成本与采集呈现 |', 'crafting and harvest source boundaries are indexed'),
    @('todo/整项目规划/遗留事项.md', 'Trunk Digger 的实际后备箱概率规则仍缺可靠来源', 'trunk perk probability remains uncertain'),
    @('todo/整项目规划/遗留事项.md', 'Mushroom 蘑菇', 'ration and mushroom mapping source is linked'),
    @('todo/整项目规划/遗留事项.md', 'Morphine 吗啡', 'morphine effect source is linked'),
    @('todo/整项目规划/遗留事项.md', '战斗攻速、冷却与护甲', 'weapon data source is linked'),
    @('todo/整项目规划/遗留事项.md', '普通尸体寿命', 'vision data source is linked'),
    @('todo/整项目规划/遗留事项.md', '衣物保暖与天气素材', 'clothing and sound source is linked'),
    @('todo/整项目规划/遗留事项.md', '结构破坏淡出与材料计数来源', 'structure timing source is linked'),
    @('todo/整项目规划/遗留事项.md', '载具来源变量与接触边界', 'vehicle data source is linked'),
    @('todo/整项目规划/遗留事项.md', '空投、射击场与地堡来源边界', 'event data source is linked'),
    @('todo/整项目规划/遗留事项.md', '角色、模式与界面原资料', 'character and mode data source is linked'),
    @('todo/整项目规划/遗留事项.md', 'Mushroom 蘑菇（本项目物品 id 67', 'project item id and mushroom name are clear'),
    @('todo/整项目规划/遗留事项.md', 'MRE Ration 2 第二份口粮（本项目物品 id 79', 'project item id and ration name are clear'),
    @('todo/整项目规划/遗留事项.md', 'Morphine 吗啡（本项目物品 id 26，原版物品 id 45', 'project and original morphine ids are distinguished'),
    @('todo/整项目规划/遗留事项.md', '3500 秒', 'tent interval is described'),
    @('todo/整项目规划/遗留事项.md', '生物刷新点对象 `t207`', 'original spawn marker meaning is named'),
    @('todo/整项目规划/遗留事项.md', 'Mosin / SVD / SV-98', 'unknown firing data is retained in the index'),
    @('todo/整项目规划/遗留事项.md', '角色、模式与界面原资料', 'mode uncertainty is indexed'),
    @('todo/整项目规划/遗留事项.md', '模板与建筑码语义', 'unresolved template data is indexed'),
    @('todo/整项目规划/遗留事项.md', '原版建筑码 `6`（含义未知）', 'unknown building code six is named'),
    @('todo/整项目规划/遗留事项.md', '原版模板码 `7`（暂称车库排，正式名称未知）', 'unknown garage row template is named'),
    @('todo/整项目规划/遗留事项.md', '原版模板码 `41`（暂称秘密地点变体，内容含义未知）', 'unknown secret variant template is named')
)

foreach ($row in $requiredText) {
    Check-Text $row[0] $row[1] $true $row[2]
}

$weaponUnlockText = @(
    @('武器解锁进度（Breach 空投差异）', 'weapon unlock work is recorded'),
    @('当前没有独立武器解锁进度系统', 'weapon unlock support boundary is recorded'),
    @('Breach 空投将原版有解锁门的五把武器按已解锁处理', 'weapon unlock handoff states current drop behavior'),
    @('原版物品 id 179 MAC-10（本项目物品 id 194 MAC-10，`mac10_unlock`）', 'weapon unlock handoff maps MAC-10 and names its original unlock flag'),
    @('原版物品 id 185 VSS（本项目物品 id 189 VSS，`vss_unlock`）', 'weapon unlock handoff maps VSS and names its original unlock flag'),
    @('原版物品 id 177 AUG（本项目物品 id 170 AUG，`aug_unlock`）', 'weapon unlock handoff maps AUG and names its original unlock flag'),
    @('原版物品 id 178 Saiga 12k（本项目物品 id 183 Saiga-12，`saiga12_unlock`）', 'weapon unlock handoff maps Saiga-12 and names its original unlock flag'),
    @('原版物品 id 186 SV-98（本项目物品 id 186 SV-98，`sv98_unlock`）', 'weapon unlock handoff maps SV-98 and names its original unlock flag'),
    @('origin/others/文档/datajs_export/game_events.decoded.txt:26397', 'weapon unlock handoff gives the original events path'),
    @('`game_events.decoded.txt:26397`', 'MAC-10 unlock reroll has a source location'),
    @('`:26444`', 'VSS unlock reroll has a source location'),
    @('`:26454`', 'AUG unlock reroll has a source location'),
    @('`:26464`', 'Saiga-12 unlock reroll has a source location'),
    @('`:26474`', 'SV-98 unlock reroll has a source location'),
    @('后续独立武器解锁玩法需另行实现', 'weapon unlock deferral has a reason')
)

foreach ($row in $weaponUnlockText) {
    Check-Text 'todo/整项目规划/遗留事项.md' $row[0] $true $row[1] '武器解锁进度（Breach 空投差异）'
}

$rejectedText = @(
    @('todo/整项目规划/README.md', '合成产物是装备时', 'equipment-based execution contract'),
    @('todo/07-僵尸与生物AI.md', '全局 `NoiseBus`', 'global noise ownership claim'),
    @('todo/07-僵尸与生物AI.md', '全局信号 `NoiseBus`', 'global noise decision claim'),
    @('todo/07-僵尸与生物AI.md', '`NoiseBus` 全局信号', 'global noise checklist claim'),
    @('todo/07-僵尸与生物AI.md', 'NoiseBus.noise_emitted', 'static class signal example'),
    @('todo/00a-系统接口契约.md', 'NoiseBus.noise_emitted', 'static class signal contract'),
    @('todo/00a-系统接口契约.md', '合成产物为装备时', 'equipment-based crafting placement contract'),
    @('todo/整项目规划/02-架构定案.md', '合成产物是装备时', 'equipment-based crafting placement architecture'),
    @('todo/00a-系统接口契约.md', 'Inside/InteriorArea/HeatSource', 'obsolete nested heat source path'),
    @('todo/00a-系统接口契约.md', 'heat_rects', 'obsolete heat configuration field'),
    @('todo/03a-模板槽位数据.md', '不是码 `7–10`', 'obsolete merged appearance code claim'),
    @('todo/整项目规划/遗留事项.md', '| 消耗品恢复值 |', 'closed recovery value issue'),
    @('todo/整项目规划/遗留事项.md', '恢复值定案仍开放', 'obsolete open value status')
)

foreach ($row in $rejectedText) {
    Check-Text $row[0] $row[1] $false $row[2]
}

foreach ($failure in $failures) {
    $failure
}

if ($failures.Count -gt 0) {
    "HANDOFF_DOC_CHECKS=$checks FAILURES=$($failures.Count)"
    exit 1
}

"HANDOFF_DOC_CHECKS=$checks FAILURES=0"
exit 0


