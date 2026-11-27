param([string]$ProjectPath = (Join-Path $PSScriptRoot '../..'))

$ErrorActionPreference = 'Stop'
$repoPath = [System.IO.Path]::GetFullPath($ProjectPath)
$script:failures = 0
$checks = 0

function Test-DocumentPattern([string]$RelativePath, [string]$Pattern, [bool]$Expected, [string]$Name) {
    $script:checks++
    $path = Join-Path $repoPath $RelativePath
    if (-not (Test-Path -LiteralPath $path)) {
        $script:failures++
        Write-Output ('FAIL missing document: ' + $RelativePath)
        return
    }
    $text = [System.IO.File]::ReadAllText($path)
    $found = [regex]::IsMatch($text, $Pattern)
    if ($found -ne $Expected) {
        $script:failures++
        Write-Output ('FAIL ' + $Name + ': ' + $RelativePath)
    }
}

$interactionDocs = @(
    'todo/04-植物采集.md',
    'todo/11-可驾驶载具.md',
    'todo/13-钓鱼系统.md'
)
foreach ($feature in '采集与钓鱼', '可驾驶载具') {
    $paths = @([System.IO.Directory]::EnumerateFiles((Join-Path $repoPath 'todo/整项目规划'), "*-$feature.md"))
    if ($paths.Count -ne 1) {
        throw ('Expected one planning document for ' + $feature)
    }
    $interactionDocs += Join-Path 'todo/整项目规划' ([System.IO.Path]::GetFileName($paths[0]))
}
foreach ($path in $interactionDocs) {
    if ($path -eq 'todo/13-钓鱼系统.md') {
        Test-DocumentPattern $path 'FishNest\.fish\(actor,\s*rod,\s*rng\)' $true 'actor-aware fishing call'
        Test-DocumentPattern $path '`FishingProvider`' $true 'fishing item provider entry'
    } else {
        Test-DocumentPattern $path '(?<!_)\binteract\(actor\)' $true 'actor-aware interaction call'
        Test-DocumentPattern $path '_on_interact\(actor\)' $true 'actor-aware interaction override'
    }
    Test-DocumentPattern $path '`_?interact\(\)`' $false 'obsolete zero-argument interaction example'
}

$battleDoc = 'todo/docs/战斗.md'
Test-DocumentPattern 'todo/13-钓鱼系统.md' 'Cook / Eat raw.*允许 Esc 取消' $true 'raw food explicit user cancellation'
Test-DocumentPattern 'todo/13-钓鱼系统.md' '按键权限沿用普通消费' $false 'obsolete raw food cancellation permission'
Test-DocumentPattern 'todo/13-钓鱼系统.md' '取消不扣原料、不应用营养或感染、不发食用统计' $true 'raw food cancellation has no effects'
Test-DocumentPattern 'todo/13-钓鱼系统.md' '鱼片.*普通.*Consume.*不开放用户取消' $true 'fillets keep ordinary consume permissions'
Test-DocumentPattern $battleDoc 'WeaponHands\.held_weapon_changed' $true 'held-weapon change signal'
Test-DocumentPattern $battleDoc 'player\.weapon_hands\.held_item\(\)' $true 'held weapon source'
Test-DocumentPattern $battleDoc 'WeaponSwitchTimer|没有武器切换信号|RangedFirer\.current_weapon\(\) 读取 `player\.weapon_state`' $false 'obsolete weapon HUD description'
Test-DocumentPattern $battleDoc 'set_state\(' $false 'obsolete player set_state entry'
Test-DocumentPattern $battleDoc 'transition_to\(PlayerState\.MELEE_ATTACK\)' $true 'melee entry through transition_to'
Test-DocumentPattern $battleDoc '运行时添加|玩家就绪时挂上' $false 'obsolete runtime bullet hitbox'
Test-DocumentPattern $battleDoc 'BulletHitbox.*场景预置' $true 'scene-authored bullet hitbox'

Test-DocumentPattern 'todo/docs/README.md' '当前 `player` 共 33 例、`items` 共 227 例、`core` 共 143 例' $true 'module case counts'
$aggregateCasePattern = '十八个玩法组共 4172 例：`player` 33、`core` 143、`items` 227、`loot` 169、`combat` 142、`creature` 74、`status_services` 27、`survival` 264.*`progression` 31、`buildings` 113、`harvest` 910、`deploy` 1071、`vehicle` 416、`events` 120、`save` 324、`modes` 104、`level_change` 1.*`map_boundary` 6'
Test-DocumentPattern 'todo/docs/README.md' $aggregateCasePattern $true 'aggregate case counts'
Test-DocumentPattern 'todo/docs/校验与工具.md' '`player`（33 例）' $true 'tooling player case count'
Test-DocumentPattern 'dev_res/verify/README.md' '--only player` \| `CASES=33 FAILED=0`' $true 'verification player case count'
Test-DocumentPattern 'dev_res/verify/README.md' $aggregateCasePattern $true 'verification aggregate case counts'
Test-DocumentPattern 'dev_res/verify/README.md' '--group tests[^\r\n]*SCENES=13 ERRORS=0' $true 'verification test scene count'
Test-DocumentPattern 'dev_res/verify/README.md' '--group tests[^\r\n]*SCENES=14' $false 'obsolete test scene count'
Test-DocumentPattern 'dev_res/verify/README.md' '--group gui[^\r\n]*目前\s+25\s+个' $true 'GUI scene listing count'
Test-DocumentPattern 'dev_res/verify/README.md' '--group gui[^\r\n]*(?:SCENES=|目前\s+)(?!25(?:\D|$))\d+' $false 'conflicting GUI scene count'

$gameplayCaseCounts = [ordered]@{
    player = 33
    core = 143
    items = 227
    loot = 169
    combat = 142
    creature = 74
    status_services = 27
    survival = 264
    progression = 31
    buildings = 113
    harvest = 910
    deploy = 1071
    vehicle = 416
    events = 120
    save = 324
    modes = 86
    map_boundary = 6
}
$gameplayTotal = ($gameplayCaseCounts.Values | Measure-Object -Sum).Sum
foreach ($path in 'todo/docs/README.md', 'todo/docs/校验与工具.md', 'dev_res/verify/README.md') {
    $document = [System.IO.File]::ReadAllText((Join-Path $repoPath $path))
    $summaries = [regex]::Matches($document, '(?<groups>[一二三四五六七八九十百\d]+)(?:个)?(?:玩法)?组(?:(?:当前)?共\s*(?<total>\d+)\s*例|[^\r\n]{0,60}?共\s*(?<total_after>\d+)\s*例)')
    foreach ($summary in $summaries) {
        $checks++
        $groupCount = $summary.Groups['groups'].Value
        $actualTotal = $summary.Groups['total'].Value
        if ($summary.Groups['total_after'].Success) {
            $actualTotal = $summary.Groups['total_after'].Value
        }
        if ($groupCount -notin @('十七', '17') -or [int]$actualTotal -ne $gameplayTotal) {
            $script:failures++
            Write-Output ('FAIL gameplay aggregate count: ' + $path + ' [' + $summary.Value + ']')
        }
    }
    foreach ($summary in [regex]::Matches($document, '合计\s*(?<total>\d+)\s*例')) {
        $checks++
        if ([int]$summary.Groups['total'].Value -ne $gameplayTotal) {
            $script:failures++
            Write-Output ('FAIL gameplay combined count: ' + $path + ' [' + $summary.Value + ']')
        }
    }
    foreach ($group in $gameplayCaseCounts.Keys) {
        $pattern = '`' + [regex]::Escape($group) + '`(?:\s|（)*(?:当前)?(?:共)?\s*(?<count>\d+)'
        foreach ($entry in [regex]::Matches($document, $pattern)) {
            $checks++
            if ([int]$entry.Groups['count'].Value -ne $gameplayCaseCounts[$group]) {
                $script:failures++
                Write-Output ('FAIL gameplay group count: ' + $path + ' [' + $entry.Value + ']')
            }
        }
    }
    $caseRows = [regex]::Matches($document, '--only\s+(?<group>\w+)`[^\r\n|]*\|\s*`CASES=(?<count>\d+)')
    foreach ($entry in $caseRows) {
        $checks++
        $group = $entry.Groups['group'].Value
        if (-not $gameplayCaseCounts.Contains($group) -or [int]$entry.Groups['count'].Value -ne $gameplayCaseCounts[$group]) {
            $script:failures++
            Write-Output ('FAIL gameplay command case count: ' + $path + ' [' + $entry.Value + ']')
        }
    }
}

$neutralityTerms = @(
    ('原' + '版')
    ('原' + '作')
    ('复' + '刻')
    ('重' + '制')
)
$neutralityPattern = '(?:' + (($neutralityTerms | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')'
$apiSourcePattern = '(?i)(?:\bgodot_docs[/\\]|\bclass_[a-z0-9_]+\.md\b|https?://docs\.godotengine\.org(?:[/\s:#?]|$))'
foreach ($path in [System.IO.Directory]::EnumerateFiles((Join-Path $repoPath 'todo/docs'), '*.md')) {
    if ([System.IO.Path]::GetFileName($path) -ne '进度.md') {
        $relativePath = Join-Path 'todo/docs' ([System.IO.Path]::GetFileName($path))
        Test-DocumentPattern $relativePath $neutralityPattern $false 'implementation document wording'
        Test-DocumentPattern $relativePath $apiSourcePattern $false 'implementation API source citation'
    }
}

Test-DocumentPattern 'todo/00-总览路线图.md' '基础鱼竿（本项目物品 id 93，Basic Fishing Rod）.*drop_at_feet = true.*落在玩家脚下' $true 'fishing rod craft placement'
$creaturePlan = 'todo/07-僵尸与生物AI.md'
Test-DocumentPattern $creaturePlan '弹匣余弹上限按枪械型号配置.*ShooterWeapon\.mag_drop_max' $true 'shooter magazine drop limit'
Test-DocumentPattern $creaturePlan 'round\(random\(7\)\)' $false 'fixed shooter magazine drop limit'
Test-DocumentPattern $creaturePlan '每秒轮询.*首次检查后.*移动超过 400 px.*run_check' $true 'movement-triggered creature checks'
Test-DocumentPattern $creaturePlan '离开视口后.*物理帧步进.*响应噪声' $true 'offscreen creature processing'
Test-DocumentPattern $creaturePlan 'VisibleOnScreenEnabler2D|VisEnabler|60s 重生|60 秒重生|门控只暂停 process' $false 'removed creature processing proposal'
Test-DocumentPattern $creaturePlan '历史场景提案.*家族继承场景.*取代' $true 'creature scene proposal status'
Test-DocumentPattern $creaturePlan '历史寻路方案.*直线追击.*取代' $true 'creature navigation proposal status'
Test-DocumentPattern $creaturePlan 'CreatureStateMachine\.tick\(delta\).*共享状态机的 `physics_update\(delta\)`.*当前状态的 `physics_update\(delta\)`' $true 'creature planning state update entry'
Test-DocumentPattern $creaturePlan '(?m)^- \*\*复用[^\r\n]*finished\.connect\(set_state\)[^\r\n]*current_state\.run\(\)|^> 复用基类[^\r\n]*start\(\)/run\(\)/end\(\)' $false 'obsolete creature planning state update entry'
Test-DocumentPattern $creaturePlan '(?m)^> 复用基类[^\r\n]*enter\(params\)/physics_update\(delta\)/exit\(\)' $true 'creature state base signatures'
Test-DocumentPattern $creaturePlan '(?m)^### 4\.2 历史状态机提案\r?$' $true 'historical creature state proposal'
Test-DocumentPattern $creaturePlan '(?m)^## 4\. 历史生物场景与状态机提案\r?\n[\s\S]*?^### 4\.1 历史节点结构\r?$' $true 'historical creature node diagram'
Test-DocumentPattern $creaturePlan '(?m)^> 历史射手资源提案[^\r\n]*CreatureSkin\.weapons[^\r\n]*ShooterWeapon' $true 'shooter candidate resource ownership'
$lootPlan = 'todo/15-首个可玩切片实施计划.md'
Test-DocumentPattern $lootPlan '稀有军事池点按点位置距最近所属玩家 >1000 px' $true 'rare loot refresh distance'
Test-DocumentPattern $lootPlan '其它点按地点容器位置 >2000 px' $true 'regional loot refresh distance'
Test-DocumentPattern $lootPlan '车辆搜索区 >2000 px 时重置' $true 'vehicle search reset distance'
Test-DocumentPattern $lootPlan '超过 1000 px 的已揭示点可重刷' $false 'generic loot refresh distance'

$creatureDoc = 'todo/docs/生物.md'
Test-DocumentPattern $creatureDoc 'Time\.get_ticks_usec\(\).*相邻处理帧的墙钟间隔' $true 'performance wall-clock frame intervals'
Test-DocumentPattern $creatureDoc 'OS\.get_static_memory_usage\(\).*仅在调试构建有效' $true 'performance static memory build constraint'
Test-DocumentPattern $creatureDoc 'CreatureStateMachine\.tick\(delta\).*包装方法.*physics_update\(delta\)' $true 'creature wrapper and state entry'
Test-DocumentPattern $creatureDoc 'Fly 状态的 `physics_update\(delta\)` 调用 `custom_step\(delta\)`' $true 'crow state update'
Test-DocumentPattern $creatureDoc '在状态 `tick`|`tick\(delta\)` 执行动作' $false 'obsolete creature state tick'
Test-DocumentPattern $creatureDoc '玩家场景预置子节点.*body = self' $true 'scene-authored bullet hitbox'
Test-DocumentPattern $creatureDoc '玩家就绪时自动挂上' $false 'obsolete runtime hitbox assembly'
$playerDoc = 'todo/docs/玩家与交互.md'
Test-DocumentPattern $playerDoc '任何使用标记、交互信号或预丢弃前.*can_accept_item\(\)' $true 'pickup preflight before side effects'
Test-DocumentPattern $playerDoc 'MOVE` 禁止位移.*状态机继续更新.*COMBAT`.*仍允许移动' $true 'independent lock scheduling'
Test-DocumentPattern $playerDoc '零值在移动前清除存量 `velocity`' $true 'zero speed clears stored velocity'
Test-DocumentPattern $playerDoc '`player`（33 例' $true 'player module case count'
Test-DocumentPattern $playerDoc '同步信号返回后.*交互者已释放.*不调用' $true 'actor revalidated after synchronous signal'
Test-DocumentPattern $playerDoc '仅 `INTERACT` 锁.*手动移动.*不受影响' $true 'interact lock keeps manual motion'
Test-DocumentPattern $playerDoc 'PlayerState` 另持有注入的所属 `machine' $true 'player states read their owning machine'
Test-DocumentPattern $playerDoc 'instance_taken' $true 'pickup follows world item instance changes'
Test-DocumentPattern 'todo/docs/物品.md' 'instance_taken\(item\)' $true 'world item taken forwarding signal'
Test-DocumentPattern $playerDoc 'InventoryUI\.opened_changed.*World 订阅.*COMBAT' $true 'inventory combat lock wired by the world'
Test-DocumentPattern $playerDoc '只在 `WeaponHands` 中判断.*equip / move.*replace_data' $true 'held-slot rules live in weapon hands for inventory commands'
Test-DocumentPattern 'todo/docs/库存与界面.md' '缓存为 `split_dialog`' $true 'split dialog cached for teardown callbacks'
foreach ($path in $playerDoc, 'todo/docs/库存与界面.md', 'todo/docs/README.md', 'todo/docs/校验与工具.md') {
    Test-DocumentPattern $path 'ui_(equip_item|put_item_to_slot|swap_item|split_item|equip_knife|drop_item)|update_inventory_ui\(\)|set_combat_input_enabled|InventoryUI\.item_dropped' $false 'removed inventory UI entry points'
}

$environmentDoc = 'todo/docs/地点模板与环境物体.md'
Test-DocumentPattern $environmentDoc '世界文件聚合尚未接线' $false 'world object aggregation is connected'
Test-DocumentPattern $environmentDoc '新增持久类型.*_kind.*_encode.*_valid_state.*_decode' $true 'persistent object registration and validation entries'
Test-DocumentPattern $environmentDoc '现有车辆为静态车壳，可驾驶玩法尚未实现' $false 'drivable vehicle implementation is described'
Test-DocumentPattern $environmentDoc 'UAZ / Volga.*驾驶.*同型重生.*可驾驶载具\.md' $true 'driving and respawn module entry'
$worldDoc = 'todo/docs/主场景与基础设施.md'
Test-DocumentPattern $worldDoc 'DamageInfo` 是引用计数对象，业务代码无持有时会自动释放' $true 'damage record reference-counted lifetime'
Test-DocumentPattern $worldDoc '当前只登记模式，尚无专属玩法' $false 'implemented mode rules are described'
Test-DocumentPattern $worldDoc '持枪僵尸.*野生动物.*僵尸大增.*潜行者.*休闲.*存档与游戏流程\.md' $true 'mode gameplay module entry'

Write-Output ('PLAYER_DOC_CONTRACTS checks={0} errors={1}' -f $checks, $script:failures)
exit $(if ($script:failures -gt 0) { 1 } else { 0 })
