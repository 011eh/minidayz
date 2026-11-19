# 项目验证工具

`snapshot_core.gd`、`snapshot_loot.gd`、`snapshot_creature.gd`和`snapshot_events.gd`，以及`verify_scenes.gd`直接运行World的路径，在建World前要求专用验证槽17008及其.tmp不存在，再设置active_slot；收尾先释放World，删除该槽及.tmp并恢复原active_slot，_finalize兜底清理。`powershell -NoProfile -ExecutionPolicy Bypass -File dev_res/verify/verify_snapshot_slots.ps1`运行四截图工具与场景直跑工具的已有/缺失默认槽两种隔离APPDATA情形，先确认Godot用户目录完全匹配隔离路径；独立比较默认槽存在、完整字节和LastWriteTimeUtc.Ticks，并检查真实用户默认槽不变、专用槽已清理。工具自身退出码单列为tool_exit与TOOL_EXIT_FAILURES，不计入槽保护结果；任一工具退出非零仍使整条命令失败。输出SNAPSHOT_SLOT_CHECKS=10 ERRORS=0，默认日志out/snapshot_slots/；可用-Tools scenes单跑两项场景直跑检查。

菜单专项：`--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only modes --case menu_`，当前15例；完整modes组86例。实际按钮新局/保存回菜单/继续、所有选项/禁用原因/精确种子、覆盖取消、自动时钟暂停及控制锁、保存失败保护、独立死亡结算/休闲绕过、坏槽提示、显式绑定与声音设置保护。使用专用slot17005，结束后删除并恢复默认槽；声音文件与总线原值恢复。

角色说明覆盖十二项具名条件、装备组合、难度与黎明边界；全部十五身份可独立浏览，禁用开局项仍显示具体提示，浏览不修改开局身份。

`verify_scenes.gd -- --group main`从菜单开始种子1–3的新局，检查World就绪/玩家控制/种子，使用专用slot17006并结束后删除。每次开局使用`out/scenes/menu_account.json`独立角色账号，结束恢复原账号内存/路径/存储阻止态/提示，默认profile.json不参与偏好写盘；`gui`组当前20个场景。

`powershell -NoProfile -ExecutionPolicy Bypass -File dev_res/verify/verify_scene_accounts.ps1`为3项独立账号保护检查：已有账号保留Boxer解锁与暂不可选Aika偏好、缺失账号保持缺失、字面默认账号保持原状；每项执行种子1–3的实际main流程。完整字节与LastWriteTimeUtc.Ticks由PowerShell独立比较，不以哈希或秒级时间替代。默认日志/状态在`out/scene_accounts/`，可用`-OutDir`指定`dev_res/verify/out/`内目录；要求`SCENE_ACCOUNT_CHECKS=3 ERRORS=0`且各子Godot退出0。

辐射现有lifetime用例包含完整和分数周期在停用状态下512次0.1秒推进的精确冻结及恢复检查，共11项辐射专项。

休闲专项：`--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only modes --case casual`，当前12例，完整modes组86例。真实九槽根/嵌套物/份量/弹仓、失败原子性/重入、死亡边界/进度保留/两次死亡、实际槽两轮字节/下一出生、驾驶和三深度地堡、暂停/重入/解绑/非法记录；使用专用slot17004并结束后删除。

角色账号验收：`--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only modes`，当前86例，覆盖15角色名字/开放状态、可达门槛/难度/装备各部位、八种种子模式禁止解锁、未来人类/驾驶/karma条件、profile完整两轮文件/字节、坏档与版本保护、通知重入和真实World装备/统计/死亡/解绑/写失败重试。另覆盖三深度真实地堡的合并击杀/拳头计数、重复绑定、账号解锁、包扎/进食完成、两轮完整统计文件/字节和退出后地表续计。测试文件位于`out/modes/`；玩法校验与存档进程夹具先解绑生产CharacterRoster；模式组将菜单账号切到out/modes/menu_account.json独立空账号，结束恢复原内存与路径，菜单选项回归检查路径隔离。独立账号实例使用专用路径，人工计数不会修改用户profile.json。

存档进程验收：依次执行`--headless --path . -s res://dev_res/verify/verify_save_process.gd -- --operation <操作> --slot 17002`，操作顺序为create_quit、restore、create_close、restore、dead、absent。17002是独立验证槽号，最后两步删除槽并确认退出没有重建。每个独立进程应exit0且打印`PROCESS_SAVE operation=... RESULT=PASS`；比较独立期望的完整文件字节、同一JSON解码表示与玩家生命/口渴/速度。输出为`out/save/process_save_expected.json`及`process_save_actual.json`。

`node dev_res/verify/verify_survival_contracts.cjs` 提供55项文档契约检查，覆盖夜视天赋、共享暖区、正式热源、酸液入口、消费子资源、文件存档、注册组集合和计数合计，支持合法原JSON来源路径变体，拒绝旧接口与错误来源。汇总 `CONTRACT_DOCS_CHECKS=55 ERRORS=0`，错误退出1。`node dev_res/verify/verify_survival_contracts.cjs --self-test` 执行55例当前文档与破坏输入回归，汇总 `SURVIVAL_DOC_CASES=55 FAILED=0`，失败退出1。

`powershell -NoProfile -ExecutionPolicy Bypass -File dev_res/verify/verify_building_anchor_docs.ps1 -OutDir dev_res/verify/out/building_anchor_docs` 实例化35个建筑场景，核对5个偏移例外、其余场景每轴0.5 px容差、历史表范围与两份文档，共165项。支持 `-DocumentsRoot <目录>` 检查文档副本。汇总 `BUILDING_ANCHOR_DOCS scenes=35 exceptions=5 checks=165 errors=0 probe_exit=0 stderr_bytes=0`，失败退出1。

`& ./dev_res/verify/verify_player_contract_docs.ps1` 对当前文档执行 191 项契约检查，覆盖交互调用、武器 HUD、库存锁与归属、状态和生物入口、稳定对象登记及当前模块接口。计数检查遍历两份索引与工具页中的全部玩法聚合、具名组计数和验收表数量，任一矛盾均使退出码为 1。另检查实现文档中性措辞与本地及在线 API 资料引用，保留引用计数对象生命周期、墙钟帧间隔和调试构建静态内存说明，以及基础鱼竿制作落点、射手余弹上限配置、生物移动刷新 / 离屏运行及历史提案状态、战利品距离窗口。可用 `-ProjectPath <目录>` 对文档副本执行同样检查。

`pwsh -NoProfile -File dev_res/verify/verify_implementation_doc_sources.ps1` 在隔离文档副本执行 10 例检查，覆盖当前文档、本地与在线 API 资料引用、路径分隔符与大小写、其它模块同类引用、进度页豁免和生成输入路径。每例检查子进程退出码、汇总和 stderr。汇总为 `IMPLEMENTATION_DOC_SOURCES CASES=10 FAILED=0`，错误退出 1。可用 `-VerifierPath <脚本>` 检查指定校验器，`-OutDir <目录>` 指定日志与副本目录。

`pwsh -NoProfile -File dev_res/verify/verify_handoff_docs.ps1` 执行 107 项文档事实检查，覆盖 World 存档重入、建筑根热源、树簇数据、遗留资料索引、物理层常量维护、夜视设备边界与延后原因、所属世界噪声与配方落点。缺文件或缺契约退出 1，全部通过退出 0。可用 `-ProjectRoot <目录>` 检查隔离项目副本。

`pwsh -NoProfile -File dev_res/verify/verify_noise_recipe_docs.ps1` 在隔离文档副本执行 18 例检查，覆盖当前文档、所属世界噪声实例、空查找、服务注入与订阅生命周期，以及配方落点、基础鱼竿例外与制作事务。可选 `-ProjectRoot` / `-VerifierPath` / `-OutDir`，默认输出 `dev_res/verify/out/noise_recipe_docs/`。汇总为 `NOISE_RECIPE_DOC_CASES=18 FAILED=0`，失败退出 1。

`pwsh -NoProfile -File dev_res/verify/verify_creature_tour.ps1` 执行 10 例巡游采样回归，检查零计划、无有效落点、三类空样本、缺刷新检查和完整采样，以及检查早于最短停留、晚于最短停留和永不发生三种时序。脚本从 `snapshot_creature.gd` 提取当前巡游断言、等待条件与超时分支，在 Godot 中执行受控时序。可用 `-SourcePath <路径>` 选择被测脚本，`-OutDir <目录>` 指定日志目录，成功退出 0，失败退出 1。


PowerShell 工具 `verify_building_anchor_docs.ps1`、`verify_save_contract_docs.ps1` 的 `-DocumentsRoot` / `-OutDir`，`verify_creature_tour.ps1` 的 `-SourcePath` / `-OutDir`，以及 `verify_snapshot_slots.ps1`、`verify_scene_accounts.ps1`、`verify_noise_recipe_docs.ps1`、`verify_physics_layer_handoff.ps1` 和 `dev_res/export/export.ps1` 的 `-OutDir` 均接受绝对路径或相对项目根的路径。绝对路径直接规范化，相对路径先连接项目根。建筑、存档、截图槽、场景账号和导出的输出仍限定在 `dev_res/verify/out/` 内。

`pwsh -NoProfile -File dev_res/verify/verify_tool_paths.ps1` 执行26例路径回归，覆盖11个参数的相对与绝对路径，并让同一文档副本及同一巡游源文件各通过两种路径的真实入口。可选 `-ScriptsRoot` 指定脚本副本根目录、`-OutDir` 指定输出，汇总 `TOOL_PATH_CASES=26 FAILED=0`。`pwsh -NoProfile -File dev_res/verify/verify_night_vision_handoff.ps1` 执行7例交接回归，检查当前清单以及删除夜视设备整行、两处设计位置、动作与视觉边界、天赋边界和延后原因的输入，汇总 `NIGHT_VISION_HANDOFF_CASES=7 FAILED=0`。两入口失败退出1，成功退出0，默认分别输出到 `dev_res/verify/out/tool_paths/` 与 `dev_res/verify/out/night_vision_handoff/`。

`pwsh -NoProfile -File dev_res/verify/verify_physics_layer_handoff.ps1` 在隔离文档副本执行 10 例检查，覆盖当前清单、缺失物理层维护整行、缺失箭与命中盒位置、共同常量声明和延后原因，以及背心容量 / 护甲、输入、制作 / 采集与后备箱概率资料边界。可选 `-ProjectRoot` / `-VerifierPath` / `-OutDir`，默认输出 `out/physics_layer_handoff/`，汇总 `PHYSICS_LAYER_HANDOFF_CASES=10 FAILED=0`，失败退出 1。

以下命令在仓库根目录执行。新增脚本后先用 `Start-Process -Wait -PassThru -WindowStyle Hidden` 运行 `--headless --path . --import`，取退出码的示例见下文。

## 常规验收

常规验收先导入，再运行下表全部命令。参数交给 `D:\dev\godot\Godot_v4.7-stable_win64.exe`；Windows 使用 `Start-Process -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput … -RedirectStandardError …` 取退出码。要求每条命令退出 0，stderr 无 `SCRIPT ERROR`；配置与玩家受击接线的缺失诊断均是脚本逐条核对的预期反例，不屏蔽其它引擎错误。

| 完整参数 | 预期汇总 |
|---|---|
| `--headless --path . --import` | 退出 0，无脚本错误 |
| `--headless --path . -s res://dev_res/verify/verify_items.gd` | `ITEMS=202 ERRORS=0 WARNINGS=0` |
| `--headless --path . -s res://dev_res/verify/verify_world.gd` | `WORLDS=20 ERRORS=0 WARNINGS=4 DEV_EVENTS=0`，匹配既有基线 |
| `--headless --path . -s res://dev_res/verify/verify_templates.gd` | `TEMPLATES=44 ERRORS=0 WARNINGS=0 PLACEHOLDERS=0` |
| `--headless --path . -s res://dev_res/verify/verify_scenes.gd -- --group tests` | `SCENES=13 ERRORS=0` |
| `--headless --path . -s res://dev_res/verify/verify_scenes.gd -- --group gui` | `SCENES=20 ERRORS=0` |
| `--headless --path . -s res://dev_res/verify/verify_scenes.gd -- --group main` | `SCENES=3 ERRORS=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only player` | `CASES=33 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only core` | `CASES=143 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only items` | `CASES=227 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only loot` | `CASES=169 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only combat` | `CASES=142 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only creature` | `CASES=74 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only status_services` | `CASES=27 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only survival` | `CASES=264 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only progression` | `CASES=31 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only save` | `CASES=324 FAILED=0`，JSON/配置/时钟/天气、玩家与掉落字典、两轮份量与消费续等、世界稳定对象与延迟出货/服务计时、结构静默恢复、13个运行工厂两轮文件/位姿/归属/破片续流、车辆与驾驶两轮文件/重生随机续流、事件/地堡地表规范化两轮文件与精确浮点旁表、玩家掉落物整组恢复/来源/稳定身份/坏记录门禁、地表服务/海岸/部署随机流聚合与延迟Timer启用、完整世界两轮全字段/字节、失败隔离、驾驶/地堡和稳定动作来源续等 |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only buildings` | `CASES=111 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only harvest` | `CASES=910 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_loot_world.gd` | `LOOT_WORLD_CHECKS=1435 ERRORS=0`；纳入常规必跑验收 |

十六个玩法组共 4148 例：`player` 33、`core` 143、`items` 227、`loot` 169、`combat` 142、`creature` 74、`status_services` 27、`survival` 264（含 144 种体温组合）、`progression` 31、`buildings` 111、`harvest` 910、`deploy` 1071、`vehicle` 416、`events` 120、`save` 324、`modes` 86。

`--only harvest --case raw_food_` 单跑103例，其中87例生食 / 烹饪、16例来源拒绝与恢复：六原料菜单与全部产出映射、三秒 / 五秒等待和零成本取消、感染成功 / 失败及1000次统计、两鱼片独立营养、来源和权限变化，以及可注入篝火查询的完成复查。六生食及两鱼片核对完整纯黄固定确认句；两熟肉的完整句及普通消费权限另由 `--case food_confirmation_` 两例检查。缺少点燃篝火时Cook失败不扣成本；真实篝火的完整Cook和熄灭/移位/取消回归在deploy组。

`--case action_world_source_` 共28例，覆盖生食、制箭、灌装和钓鱼的跨世界恢复、玩家 / 地面节点迁移、异世界重复标识、离树、父链待删除与无服务的独立场景；`--case action_identity_` 26例保留同世界清场景后的装备 / 嵌套 / 地面恢复。`--case refresh_rebind_` 10例检查莓与水泵断旧服务、立即查询同步和只抽一次；水泵九候选各一例，使用独立字面期望。

输出目录按工具内容组织，均在忽略的 `dev_res/verify/out/` 下；写文件的工具会创建所需目录。

| 工具 | 默认输出目录 |
|---|---|
| `snapshot_core.gd` | `out/core/` |
| `snapshot_progression.gd` | `out/progression/` |
| `snapshot_items.gd` | `out/items/`，保存 `items_gallery.png` |
| `snapshot_harvest.gd` | `out/harvest/`，保存三色浆果采前 / 进度 / 采后、三种成熟作物、池塘鱼源 / 钓鱼进度 / 结果共 13 张 PNG |
| `snapshot_inventory.gd` 与库存序列化用例 | `out/inventory/` |
| 存档字典用例 | `out/save/` |
| `snapshot_combat.gd` | `out/combat/` |
| 战斗 HUD 截图用例 | `out/combat_hud/` |
| `snapshot_creature.gd` | `out/creature_survey/` |
| `snapshot_loot.gd`、`verify_loot_world.gd`、`setup_loot_scenes.gd` | `out/loot/` |
| `snapshot_status.gd` | `out/status/` |
| `snapshot_survival.gd` | `out/survival/`，可用 `-- --out <目录>` 修改 |
| `build_pan_texture.gd` 的撬棍对照图 | `out/textures/` |

`status_services` 组覆盖单一物理帧时钟、消费资源 / 份量、取消 / 替换、状态字典 JSON 往返与只在值变化时通知、同边界死亡、受击库存注入、耗尽容器落地、完整近战组件、图标资源与独立动画、地面分组、世界隔离、实际刷新 Timer、重入以及缩放 / 镜像区域边缘。长时饮水自动处理与暂停 / 时间倍率回归也在此组，重入例真实生成后比较随机状态和八次后续抽取序列。长时例以 60 Hz 运行 18000 个真实物理帧，每 150 帧使用两秒水瓶（本项目物品 id 82，Water Bottle），独立断言 300 秒 / 300 次更新 / 饥饿 24 / 口渴 99.78；默认命令约需五分钟。可额外加 `--fixed-fps 60` 快速执行同样的物理回调，常规验收仍运行表中的默认命令。直接步进的夹具禁用自动处理；自动消费 / 回血回归按完整物理时长、周期期限和独立恢复量断言。截图命令为 `--path . -s res://dev_res/verify/snapshot_status.gd`（非 headless）。

服务与边界回归覆盖：双动作类型的真实 Consume / Bandage 菜单各用独立时长且不交叉生效；缺失玩家受击接线必须报错；锚点注入替身真正生成、缓存与离树 / 跨世界失效；锚点字典去重和按树序刷新；无回调地面计数与峰值；刷新 Timer 跨帧余量；32 个种子下无服务也保持生物掉落随机序列；调试靶场实际箭飞行、回收与远处清理。缩放 / 镜像残骸边缘期望独立取两张 Sprite2D 的全局矩形与残骸原点，不读被测边界缓存。

生命周期回归检查死亡后恢复生命的真实自动时钟 / 周期 / 新物品等待；接线用例检查启动即诊断、重复受击只报错一次、状态 / 玩家 / 库存误接线和随机源非空 / 接线纠正后种子保留。该用例预期捕获 4 条接线诊断，其它错误继续失败。`creature` 组检查同帧群体播放尚未启动即离树的片段释放 / 单体停止 / 服务重入，World 重入例检查实际复音片段释放。语音生命周期检查命令为 `--headless --verbose --path . -s res://dev_res/verify/verify_gameplay.gd -- --only creature`，需核对退出码为 0 且无 ObjectDB 泄漏。

## 模板校验

- 检查模板结构、占位、候选偏移、边界、池引用、足迹配置、y-sort 和种子 1–5 的重复构建；当前 44 个模板，零占位。T12 另检查展开对象的战利品点，城堡为有依据的白名单。
- `& $G --headless --path . -s res://dev_res/verify/verify_templates.gd`
- 可选 `--only <路径子串>`、`--allow-placeholders <n>`；占位额度默认 0；警告仅打印。`SlotPool` 中的 `null` 表示本次留空，池不能全为 `null`。
- 退出码：0 通过；1 错误、无匹配模板或占位超过额度；构建中的引擎错误和警告计入错误。
- `& $G --headless --path . -s res://dev_res/verify/verify_template_bounds.gd`：T5 的七个变换边界回归，包含缩放候选偏移负例；预期 T5 警告数或实际落点不符时退出 1。
- `& $G --headless --path . -s res://dev_res/verify/verify_symmetry.gd -- --template <res 路径>`：打印固定槽位的视觉对称性诊断，偏差不影响退出码，缺参数、非模板或没有可实例化节点的场景资源退出 1；只释放有效实例。
- `& ./dev_res/verify/verify_symmetry_inputs.ps1`：七种命令行输入回归，包含可加载但没有节点的场景资源；核对实际退出码、诊断输出和空 stderr，不使用强制帧数退出。每例超时 30 秒即计失败并终止该子进程，日志与临时输入写到 `out/symmetry_inputs/`；汇总退出码 0 通过，1 回归失败。

## 整图校验

- 默认检查种子 1–5 × 关卡 0–3 的地点数量、全地块模板覆盖、路面、连接臂、道路布局、y-sort、同进程重复和六段摘要（含车辆及僵尸标记帧），打印耗时、节点数；秘密地点无可用候选时允许缺席并警告。
- `& $G --headless --path . -s res://dev_res/verify/verify_world.gd`；常规校验不传 `-- --write-baseline`。只有有意改变世界生成结果、核对不变量并说明差异后才重建基线。
- 可选 `--seeds 1,2,3`、`--levels 0,1,2,3`、`--sections grid,ground,water,pavement,decoration,objects`（均放在 `--` 后）。
- 退出码：0 通过；1 校验或摘要比较失败；2 基线文件缺失；写基线始终生成全部分段，仍需通过不变量。

## 截图

`--path . -s res://dev_res/verify/snapshot_harvest.gd` 非 headless 运行真实主场景，使用交互输入采集三色浆果，经鱼竿菜单上下文钓生成池塘中的鱼窝。作物由工具实例化并步进至成熟，使用农艺免疫保持样本。冻结生存自动计时和敌人，给玩家山地背包（本项目物品 id 147，Mountain Backpack）容纳样本；完成取共享时钟剩余量后再步进 1 ms，避免截图采样落在浮点期限之前。输出 `HARVEST_SCREENSHOTS=13 ERRORS=0`，失败退出 1。

- 非 headless 渲染，独立视口 1020×1020，输出到忽略的 `dev_res/verify/out/`；模板截图用草地色和半透明足迹示意。
- `& $G --path . -s res://dev_res/verify/snapshot.gd -- --template res://environment/location_template/village/village_17.tscn --seed 1`（村庄模板（17））。
- `& $G --path . -s res://dev_res/verify/snapshot.gd -- --world --seed 1 --level 0 --block 8,8 --blocks-wide 3`
- 可选 `--out <文件名.png>`；种子默认 1，世界关卡默认 0，视野宽度默认 3；退出码：0 保存成功；1 参数、加载、渲染或保存失败。

## 物品校验

- `verify_items.gd` 检查 V1–V10（V10 为战斗字段，见下文「战斗」）：类别覆盖、资源编号、造物类型、实际界面和浏览器图集区域、护具槽位、10 条配方数据、弹药引用、CSV 重生成的字段一致性 / 字节稳定性，以及映射与有效战利品池。V9 另检查未对应清单、源数据完整生成结果和四项独立映射期望。
- 可用物品的编号是本项目物品 id；当前 202 个资源覆盖全部区间，包括已补齐的平底锅（本项目物品 id 155；导入物品 id 210，Pan），没有编号空洞警告。
- Godot 是 GUI 子系统程序，使用以下方式取得真实退出码；日志位于忽略的 `dev_res/verify/out/`：

```powershell
$p = Start-Process 'D:\dev\godot\Godot_v4.7-stable_win64.exe' -ArgumentList '--headless','--path','.','-s','res://dev_res/verify/verify_items.gd' -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput dev_res/verify/out/items.log -RedirectStandardError dev_res/verify/out/items.err
$p.ExitCode
```

- 汇总 `ITEMS=<n> ERRORS=<n> WARNINGS=<n>`；有错误退出 1，通过退出 0。V6 只检查数据和产物造物，不调用合成回调。
- 可选 `-- --capture-baseline <路径>`、`-- --compare-baseline <路径>`：保存或对比字段及 UID，用于字段一致性与资源身份校验。
- 正式重生成使用 `generate_items.gd`（参数 `--headless --path . -s res://dev_res/verify/generate_items.gd`）。先运行 `--headless --path . --import` 注册新增脚本。
- 合并贴图使用 `build_pan_texture.gd`（参数 `--headless --path . -s res://dev_res/verify/build_pan_texture.gd`）；先验证撬棍（本项目物品 id 153）重建后的像素完全一致，再生成平底锅（本项目物品 id 155；导入物品 id 210，Pan）。
- 浏览器截图使用 `snapshot_items.gd`（参数 `--path . -s res://dev_res/verify/snapshot_items.gd`，非 headless），并排显示武器、护具，保存到 `items_gallery.png`。

## 场景、物品玩法与库存截图

以下参数均交给同一 Godot 可执行文件，通过 `Start-Process -Wait -PassThru -WindowStyle Hidden` 取得真实退出码。先运行 `--headless --path . --import`；stdout / stderr 分别写入 `dev_res/verify/out/`。

| 脚本 | 参数 | 校验与输出 |
|---|---|---|
| `verify_scenes.gd` | `--headless --path . -s res://dev_res/verify/verify_scenes.gd -- --group tests` | 递归收集 `test/` 的全部场景，目前 13 个；包括世界测试，只运行不修改 |
| `verify_scenes.gd` | `--headless --path . -s res://dev_res/verify/verify_scenes.gd -- --group gui` | 递归收集 `gui/` 可独立实例化的场景，目前 20 个 |
| `verify_gameplay.gd` | `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only items` | 物品组目前 227 个用例；汇总 `CASES=<n> FAILED=<n>` |
| `snapshot_inventory.gd` | `--path . -s res://dev_res/verify/snapshot_inventory.gd` | 非 headless 运行 `test/pickup_test.tscn`，打开背包并装备护具、主武器、手枪，保存 `inventory.png` |

```powershell
$sceneArgs = '--headless','--path','.','-s','res://dev_res/verify/verify_scenes.gd','--','--group','tests'
$sceneProcess = Start-Process -FilePath 'D:\dev\godot\Godot_v4.7-stable_win64.exe' -ArgumentList $sceneArgs -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput dev_res/verify/out/scenes_tests.log -RedirectStandardError dev_res/verify/out/scenes_tests.err
$sceneProcess.ExitCode
```

- `verify_scenes.gd` 也可直接传一个或多个场景路径，如 `-- res://test/inventory_test.tscn res://test/status_test.tscn`；可用 `--frames <正整数>`，默认每个场景等待 12 个完整物理步，再释放并等待处理帧清理。主世界的异步冷启动另有最多同等次数的处理帧就绪等待。`main` 组用种子 1–3 各运行 `world.tscn` 一次，检查就绪、输入启用与配置种子，并恢复原配置。引擎加载错误、普通错误和脚本错误计失败，汇总 `SCENES=<n> ERRORS=<n>`；失败退出 1。
- `verify_gameplay.gd` 按组延迟加载 `gameplay_items.gd` / `gameplay_core.gd` / `gameplay_loot.gd`。`items` 覆盖拾取、堆叠数量守恒、不可堆叠容器、查询与移除、拆分、交换、丢弃、装备贴图层、装弹退弹、十条配方、38 种状态消耗品、地面列表、输入隔离、实时拖放矩形、磨损接口和物品生命周期。可加 `--case <名称子串>` 定位用例；空匹配或失败退出 1。
- `verify_gameplay.gd -- --only buildings` 扫描建筑目录的全部 36 个场景，检查矩形室内 / 屋顶 / 暖区与逐个真实墙体形状的相交、热值与屋檐分类、占地、形状资源 / 唯一节点身份；22 扇门分别检查单 / 双扇有效几何、交互范围、碰撞开关与普通 / 金属开、关门的实际音频数据。另检查 35 栋室内建筑的门口 / 门外 / 边缘探测、同外接框非矩形区域、两种墙体间隙及其它缺失或错位区域反例、门静默恢复、多个玩家与离树重入、同坐标双世界与动态残骸隔离、消防站双矩形四扇门；44 个模板五个种子及两张世界的完整重复路径一致，并分别断言普通槽位、重复线、散布网格命名。建筑组共 111 例；汇总 `CASES=<n> FAILED=<n>`。开发截图脚本 `snapshot_core.gd` 保存室外 / 室内图和屋顶 / 地板像素样本。
- 库存截图脚本实例化实际沙盒，装备用本项目物品 id 与名称打印，输出 `SNAPSHOT=<路径> EQUIPMENT=<n> ERRORS=<n>`；保存或引擎错误退出 1。截图查看为验收步骤。
- 辅助校验：`build_pan_texture.gd` 可加 `-- --check-only`，只验证撬棍（本项目物品 id 153）合并图而不保存贴图；可加 `--reference <PNG 路径>` 注入对照图，尺寸或像素不同退出 1。

### 子槽堆叠、失效引用与界面重绑

`--only items --case item_references_` 筛选 11 条边界回归，预期 `CASES=11 FAILED=0`。覆盖指定子槽的堆叠上限、实际释放后的库存 / 卡片引用和六种动作参数失效情形、界面重新绑定玩家，以及同玩家多界面的显示 / 退出顺序。

### 玩家离树时的库存界面生命周期

`--only items --case inventory_ui_lifecycle_` 筛选 6 条组合回归，预期 `CASES=6 FAILED=0`。覆盖玩家已经初始化并暂时离树期间关闭、重新绑定或实际释放库存界面，各在单界面和双界面下执行；检查来源锁正确释放、另一份可见库存仍阻止战斗，以及回树后新的攻击 / 瞄准和释放事件生效。夹具先步进初始化回调，避免延迟同步掩盖残留锁。

### 嵌套容器字典往返

`--only items --case item_resource_` 单跑 7 例，预期 `CASES=7 FAILED=0`。其中 `item_resource_nested_containers_roundtrip` 对目录中全部 34 种有容量护具，只用 `put_to_inventory` 换穿与 `store_item` 存入旧容器构造 34 层库存树，经 JSON 文本往返后比较层数、完整字典文本和逐项实例记录；`item_resource_deep_container_chain_roundtrip` 用登山背包（本项目物品 id 147）构造 256 层链；`item_resource_rejects_cyclic_records` 检查引用自身或重复出现的子记录被拒绝。

### 装备合成、容量与物品容器

`--only items --case inventory_operations_` 筛选 25 条回归，预期 `CASES=25 FAILED=0`。覆盖已装备登山背包（本项目物品 id 147）与 AK-74（本项目物品 id 167）时的三条装备合成配方、`store_item` 与 `has_space_for` 的一致容量语义、八种备用装备的子槽图标、满库存拒绝与显式拾取替换、分堆与并堆守恒、不可堆叠容器、无效请求，以及同世界物品容器与回退警告。

`inventory_operations_drop_fallback_warning` 故意不提供本世界的 `entities_root` 容器，断言物品落在玩家父节点，且只产生一次缺少容器的警告。因此完整物品组与 `inventory_operations_` 筛选的 stderr 包含此用例的预期 `WARNING`；任何引擎错误仍让用例失败。其它正常夹具登记物品容器分组。

三条 `inventory_operations_craft_stored_inputs_` 用例与三条地面取料用例一起检查装备合成不替换现有装备。布袋（本项目物品 id 143，Bag）升级要求布袋已装备：子槽备用布袋与地面布袋均拒绝，登山背包（本项目物品 id 147，Mountain Backpack）及其它内容物保持。

### 世界边界、检测记录与备用装备拖放

铁丝网专项 `--only deploy --case barbed_wire` 当前72例，覆盖横竖场景的完成成本/取消/受击与来源失效、各选址规则/幽灵帧、12种生物与玩家真实接触/再接触/耐久归零、两来源计时/当前速度/跑者与能量饮料、两个玩家共用网/独立到期/换绑、运动与冲撞即时限速、通知重入及入树前状态恢复。

`--only items --case world_item_boundaries_` 筛选 16 条回归，预期 `CASES=16 FAILED=0`。覆盖同场景包装节点下的本世界缺容器、显式世界边界缺容器或指向其它世界 / 已释放节点、实际释放的检测记录与延迟交互参数，以及八类备用装备由真实子槽拖入装备区、空装备槽和普通物品 / 刀的限制。检查归属、一次回退警告、距离排序、数量、耐久、内容物、已装弹药、来源引用与玩家贴图层。

四条 `world_item_boundaries_drop_` 用例各故意缺少本世界容器，分别断言一次预期 `entities_root` 警告；完整物品组加上已有 `inventory_operations_drop_fallback_warning` 共五条预期警告，引擎错误仍计失败。跨分支容器夹具通过 `inventory.world_root` 提供世界边界，同时检查祖先 / 兄弟容器落点。

## 主场景与核心玩法

以下参数仍通过 `Start-Process -Wait -PassThru -WindowStyle Hidden` 运行，stdout / stderr 写在 `dev_res/verify/out/`。

| 脚本 | 参数 | 输出 |
|---|---|---|
| `verify_scenes.gd` | `--headless --path . -s res://dev_res/verify/verify_scenes.gd -- --group main` | `SCENES=3 ERRORS=0` |
| `verify_gameplay.gd` | `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only core` | `CASES=143 FAILED=0`；可加 `--case <子串>` |
| `snapshot_core.gd` | `--path . -s res://dev_res/verify/snapshot_core.gd` | 两张游戏截图、三类实体的六张前后遮挡采样图、静止性能记录；入室使用真实上移输入并等待区域确认，最多60个物理帧；`SNAPSHOTS=2 Y_SORT_PAIRS=3 ERRORS=0` |
| 项目直接运行 | `--headless --path . --quit-after 120` 或非 headless `--path . --quit-after 120` | 不指定场景，记录 `WORLD_READY` |

`core` 的最小夹具直接步进状态，覆盖三档衰减与回血、维生素期限结束、状态 / UI 重绑、伤害来源与一次死亡、消费等待与死亡取消、两界面实际执行拆分 / 退弹、库存归属及交接、批量制箭、已装备布袋升级、销毁锁来源、171 个环境场景的层审计、真实入室 / 开门 / 离室、种子 1–3 的出生合法性及地图 / 建筑 / 实体反例、主场景移动 / 拾取 / Tab。

四条 `consume_timer_phase_` 回归，覆盖水瓶（本项目物品 id 82）、军用水壶（本项目物品 id 83）、血袋（本项目物品 id 81）与盐水袋（本项目物品 id 80）。保留状态的自动物理处理，在状态周期剩余约 0.1 秒时从界面动作开始使用；以物理帧数检查完整等待之前无增益 / 解锁、完成最多延后一帧、周期饥渴衰减不被消费起始时机推迟。墙钟时长仅供观测。追加 `--case consume_timer_phase` 可单跑，预期 `CASES=4 FAILED=0`。

四条 `status_timing_lifecycle_` 核心回归中，两条维生素用例在状态周期剩余约 0.1 秒时开始 2 秒维生素，分别满足 / 不满足自然回血条件，检查完整期限与图标、不推迟原周期、到期不插入额外结算也不提前结算最后贡献、下一周期补齐且不重复，以及饥饿衰减保持原节奏。两条释放用例分别直接创建状态组件、实例化玩家，不加入场景树就释放，检查状态与受击组件及其子节点实际释放；夹具直接释放未入树的玩家。追加 `--only core --case status_timing_lifecycle_` 单跑，预期 `CASES=4 FAILED=0`。

### 消费、权限、递归归属与世界绑定

追加 `--only core --case gameplay_contract_` 单跑 93 例，预期 `CASES=93 FAILED=0`。细分筛选为 `gameplay_contract_consumption_`（消费 / 水量 / 两份口粮）、`gameplay_contract_permissions_`（全部物品操作权限与活动拖放）、`gameplay_contract_status_`（基础耗血与感染不误自愈）、`gameplay_contract_card_sources_`（真实卡片来源）、`gameplay_contract_ownership_`（递归归属 / 脱离与自带槽 / 弹仓）、`gameplay_contract_craft_tools_`（三把刀 × 四种耐久 × 库存 / 地面 / 装备，共 36 例）、`gameplay_contract_observers_`（观察者 / 双世界 / 调试世界）、`gameplay_contract_building_visibility_`（屋顶 / 地板 / 门）、`gameplay_contract_world_reentry_`（重入）、`gameplay_contract_unbinding_`（释放后解绑）。

30 种已确认消费的等待 / 增量使用独立期望表，不能从被测资源反推 expected。Mushroom（本项目物品 id 67）对应蘑菇（导入物品 id 97，🍄），消费值 / 等待保持现状；MRE Ration 2（本项目物品 id 79）的独立分支仍未知。四种生鱼与两种鱼片的营养已按独立期望校正，见 `todo/docs/物品.md` 的消费契约。权限回归执行保存选项、已打开对话框和真实卡片；嵌套回归验证对象身份、数量、完整交接及发送方释放。工具回归验证每箭扣 3 耐久：库存刀允许零耐久并保留，地面刀扣减后小于零销毁 / 恰好零保留，已装备断刀拒绝。

追加 `--only core --case world_interaction_` 单跑 10 条回归，预期 `CASES=10 FAILED=0`：所有关卡的随机出生、两个合法种子的第一岛出生不同、保存动作后工具位置改变、残骸区域生命周期和双世界重绑、非法绑定警告及同 World 子场景 UI / 挂点 / 相机。`CONTRACT_*` 的数值和布尔结果均来自运行时读数，场景名与位置类别仅用作日志标签。

`verify_items.gd` 是延迟入口，启动后加载 `items_data.gd`，共享引擎错误收集器；包含 V9 映射 / 池数据校验。V6 另检查三条刀配方的可用工具条件和每产物成本，输出 `usable_knife_costs=3`。编译 / 脚本错误即使伴随退出 0 也不能算通过，需检查完整 stderr。

世界表现截图脚本延迟加载 `res://world.tscn`，输出 `outdoor.png`、`indoor.png`、`y_sort_<类型>_<前后>.png` 与 `performance.json`。静止采样先等待 120 个物理帧，再记录 240 个处理帧；处理 / 物理监视器读数与帧间隔分开记录。采样像素包含视口伸缩变换；任一检查或引擎错误退出 1。新增脚本 / 资源后须再次运行 `--headless --path . --import`，保留 `.uid`。

## 战利品系统

所有 Godot 命令都使用 `Start-Process -Wait -PassThru -WindowStyle Hidden` 取得真实退出码。下表是完整参数；日志放在 `dev_res/verify/out/`。

| 参数 | 作用 / 预期 |
|---|---|
| `--headless --path . --import` | 新增脚本 / 资源后导入，生成 `.uid` 并注册类；退出 0、无引擎错误 |
| `--headless --path . -s res://dev_res/generate_loot.gd` | 校验既有 199 项映射，生成 29 个类型化池、128 项初始值规则；`dropped_entries=0`；连续运行应保留 UID 与字节 |
| `--headless --path . -s res://dev_res/verify/setup_loot_scenes.gd` | 从点位生成清单并补齐不存在的点；`LOOT_SCENES points=110 errors=0` |
| `--headless --path . -s res://dev_res/verify/verify_items.gd` | V1–V10；`ITEMS=202 ERRORS=0 WARNINGS=0` |
| `--headless --path . -s res://dev_res/verify/verify_scenes.gd -- --group tests` | `SCENES=13 ERRORS=0` |
| `--headless --path . -s res://dev_res/verify/verify_scenes.gd -- --group gui` | `SCENES=20 ERRORS=0` |
| `--headless --path . -s res://dev_res/verify/verify_scenes.gd -- --group main` | `SCENES=3 ERRORS=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only core` | `CASES=143 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only loot` | `CASES=169 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only items` | 物品回归；`CASES=227 FAILED=0` |
| `--headless --path . -s res://dev_res/verify/verify_templates.gd` | 含 T12；`TEMPLATES=44 ERRORS=0 WARNINGS=0 PLACEHOLDERS=0` |
| `--headless --path . -s res://dev_res/verify/verify_world.gd` | `WORLDS=20 ERRORS=0 WARNINGS=4`，比较原基线；不传 `--write-baseline` |
| `--path . -s res://dev_res/verify/snapshot_loot.gd` | 非 headless 实际搜车 / 拾取，`LOOT_SNAPSHOTS=1 ERRORS=0` |

```powershell
$lootArgs = '--headless','--path','.','-s','res://dev_res/verify/verify_gameplay.gd','--','--only','loot'
$lootProcess = Start-Process 'D:\dev\godot\Godot_v4.7-stable_win64.exe' -ArgumentList $lootArgs -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput dev_res/verify/out/loot.log -RedirectStandardError dev_res/verify/out/loot.err
$lootProcess.ExitCode
```

V9 校验 CSV / 资源的四列对应、导入名称 / 未对应清单 / 覆盖、目标资源和名称、全部非空有效池，并逐字段比较完整数据重新导入结果。两种简易背包容量与两个同名摩托头盔贴图区分使用四项独立期望，避免 CSV 与生成器一起保留错误映射。

`loot` 169 例覆盖 30 池各抽 1000 次的固定种子 / 权重分布、每池出货概率（固定种子二项分布 ±4σ，售货机 10000 次）、车辆 50% 空搜索与重置后再搜、五种常搜车辆全部变体的车尾胶囊形状 / 方向 / 偏移 / 物理查询、猎人棚一次性、全量回收与保护箱 / 帐篷分组豁免、初始值开关、农夫入口、稀有 / 区域重刷距离（`--case loot_rules_` 单跑 51 例）、13 种弹药数量和 37 种远程武器耐久 / 弹仓、三种地堡组合、份量、首次搜索与周期、距离边界、最近所属玩家、双世界 / 子场景 / 暂停、拾取 / 重丢 / 重入 / 释放、六种树与车色、真实卡片来源和权限锁、主场景搜车拾取。可追加 `--case <名称子串>`；空匹配退出 1。T12 的失败反例删除实际车辆的全部锚点，确认检查会拒绝。

锚点逐项清单为 `dev_res/data/loot_anchors.csv`，110 行、11 列包含车辆颜色变体、`periodic_respawn`以及 `source_file` / `source_line`；不能当作世界点总数。`--only loot --case anchor_manifest` 核对全部点位 / 池 / 搜索要求和真实来源行中的已命名数据对象，输出 `LOOT_ANCHOR_ROWS=110 SOURCE_ROWS=110 SOURCE_FILES=2`；坏行计失败。主场景种子 1、关卡零搜车截图工具输出为 `open_vehicle.png`，数量记录为 `snapshot_metrics.json`；完整点总数在主场景玩法日志中。点总数 624、登记 618、地面峰值 246；六个未登记点是禁用搜索的卡车 / BTR 继承点。

附加资源 / 范围审计：

```powershell
& ./dev_res/verify/verify_loot_artifacts.ps1
git diff --check
```

资源审计对照 HEAD 检查既有场景 / 资源 / 引用 UID 和节点 `unique_id`，全部新增 GDScript 的 `.uid`，以及世界基线字节不变。当前 `ARTIFACTS resources=18 preserved_uid_fields=71 preserved_node_ids=53 scripts_with_uid=33 baseline_unchanged=True errors=0`。厢式车使用基础场景的搜索区域；审计仍验证被移除引用的目标资源 UID 没有改变。

引擎类签名可通过 Godot 的 `--doctool` 导出为 XML 查询。

## 战斗

| 命令 | 预期 |
|---|---|
| `--headless --path . -s res://dev_res/verify/verify_items.gd` | V1–V10；V10 检查每把枪的射击模式、霰弹（12 号弹药）弹丸数大于 1 而其余为 1、弓弩只用箭、全自动有连发间隔、散布五参数、噪声 / 爆头加成 / 换弹 / 弹匣，以及近战伤害 / 暴击 / 格挡范围；`ITEMS=202 ERRORS=0 WARNINGS=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only combat` | 当前 `CASES=142 FAILED=0`；`--case ranged_receivers_` 单跑非玩家射手复用与僵尸专用爆头附加的 2 例 |
| `--headless --path . -s res://dev_res/verify/verify_scenes.gd -- --group tests` | 含调试靶场 `test/combat_test.tscn`；`SCENES=13 ERRORS=0` |
| `--headless --path . -s res://dev_res/verify/verify_scenes.gd -- --group gui` | 含 `gui/combat/weapon_hud.tscn`；`SCENES=20 ERRORS=0` |
| `--path . -s res://dev_res/verify/snapshot_combat.gd` | 非 headless；`melee_hit.png`、`pistol_shot.png`、`shotgun_shot.png`，`SNAPSHOT_ERRORS=0` |

`combat` 组（`gameplay_combat.gd`）：14 把近战与 37 把枪的数值对照独立的期望表（不读资源）；14 把近战与空手各 600 次固定种子挥击的伤害区间与暴击率（×2）；耐久归零按 15 结算；物理挥击一次只中一个目标、打墙扣 1 点耐久、冷却与状态机；35 把非弓弩枪对测试靶的伤害区间；精准 / 距离档位 / 武器加成的爆头率与爆头伤害，霰弹不爆头；M4 按住 2 秒 20 发、半自动按住一发与雷明顿冷却；霰弹 5 颗弹丸；墙后不中；换弹的立即入仓 / 2 秒锁 / 禁止切枪 / 找弹顺序 / 守恒；最后一发后同帧换弹并在释放帧后检查新弹匣与总量；散布的静止恢复、移动惩罚、每发增量与 0.2 秒夹取及准星档位；弩箭速度、伤害与两种箭的回收概率；武器磨损与归零；开火噪声（VSS 与近战无噪声）；三个难度 × 四组护甲的受击表（`HIT_TABLE` 行）；手持大锤 35% 格挡、持枪 / 空手 / 子弹不格挡；三种来源的出血概率；出血 5 秒耗 2.5、60 秒自止；绷带 3 秒 / 破布 5 秒止血；每次落实的命中约 5/7 磨损一件衣物（与出血无关，含未出血也磨损）及各来源磨损量、帐篷豁免；刀命中不磨损；非玩家射手复用 `RangedFirer`（层 3 目标、−5、墙挡）；爆头附加只计入代表僵尸的测试靶、玩家受击忽略；衣物归零掉落内容物、失去容量与护甲；死亡信号；武器界面文字与准星。随机均用固定种子 4404，统计断言带容差。可加 `--case <子串>`。

战斗用例验证伤害随机范围、散布夹取、子弹出血阈值、护甲范围、噪声、暴击倍率、衣物磨损、箭回收、冷却、精准射击条件、格挡、耗尽护具内容物落地、损坏近战伤害和同帧换弹。

## 生物

| 命令 | 预期 |
|---|---|
| `--headless --path . -s res://dev_res/build_creature_frames.gd` | 从数据对象定义生成 49 份 `creature/frames/*.tres`；`CREATURE_FRAMES=49 ERRORS=0`；随后 `--import` |
| `--headless --path . -s res://dev_res/build_creature_data_main.gd` | 生成 12 份 `creature/resources/*.tres` 的数值与 `creature/spawn_tables.tres`；保留已配置的场景、音效、碰撞 / 回收设置，不创建或覆盖场景，`--rebuild-scenes` 也不写场景；输出 `CREATURE_DATA saved=13 errors=0`。两个生成器保留 UID，重复运行文件字节不变；生成前须有对应资源及其场景配置 |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only creature` | 当前 `CASES=74 FAILED=0`；可加 `--case <子串>`，`--case creature_world_rules_` 筛选远距噪声、世界重入 / 重绑、射手掉落、森林乌鸦、尸群待机与标记子类的 7 例，`--case damage_spawn_` 筛选狼 / 普通僵尸三难度咬伤与四关军营坦克分支的 7 例 |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only combat` | 当前 `CASES=142 FAILED=0`；`--case reload_input_` 筛选 R 键换弹权限与空仓行为的 9 例 |
| `--path . -s res://dev_res/verify/snapshot_creature.gd` | 非 headless，种子 1、关卡 1；寻路统计（村庄 / 城市 / 军营 / 森林各 5 只、60 秒）、刷新器巡游与 150 只压力的帧耗时、三张截图；巡游每跳同时等待至少 1.1 秒墙钟和一次刷新检查，10 秒超时计失败，JSON 的 `tour.hop_samples` 逐跳保存实际 `elapsed_usec` / `checks` / `timed_out`；帧耗时为相邻处理帧之间的墙钟时间（`Time.get_ticks_usec`），压力段 150 只在视线内强制追击并记录状态直方图、玩家不死；每次运行写独立的 `survey_<时间>.json`（`--shots-only` 时为 `shots_<时间>.json`）并记录 CPU / GPU，输出目录位于 `dev_res/verify/out/` 下，可用 `-- --out <目录名>` 指定；`CREATURE_SURVEY ERRORS=0` |

`creature` 组的随机断言用固定种子与 ±4σ 二项容差；数值期望表写在用例里（附行号），不读被测资源。

### R 键换弹、咬伤与军营刷新分支

战斗组的 `reload_input_` 用例发送真实 R 键事件（`Input.parse_input_event`），检查待机 / 移动 / 瞄准、换弹锁、控制锁、损坏武器装弹、无备弹 / 满仓 / 键盘回声，以及半自动 / 全自动空仓只空响并显示 `EMPTY (R)`。`ammo_reload_lock_and_search_order` 用 R 发起换弹，验证找弹顺序和数量守恒。

生物组的 `damage_spawn_` 用例检查狼咬伤害 `wolf_dmg`（新手 / 普通 / 老兵 6 / 8 / 10）与普通僵尸伤害 `zed_dmg`（6 / 9 / 10）的实际载荷及玩家扣血；用独立的坦克分支概率区间寻找固定种子，核对军营子类 1 在关卡 0、1 生成军队僵尸，关卡 2、3 仍生成坦克。狼攻击间隔、军营低等级分布与普通点开局快速僵尸均有用例覆盖。

## 战利品与世界配置校验

命令均在仓库根目录运行，日志放在 `dev_res/verify/out/`。Godot 通过 `Start-Process -Wait -PassThru -WindowStyle Hidden` 并重定向 stdout / stderr 取真实退出码；不使用强制帧数退出。

```powershell
$worldConfigArgs = '--headless','--path','.','-s','res://dev_res/verify/verify_loot_world.gd'
$worldConfigProcess = Start-Process 'D:\dev\godot\Godot_v4.7-stable_win64.exe' -ArgumentList $worldConfigArgs -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput dev_res/verify/out/world_config.log -RedirectStandardError dev_res/verify/out/world_config.err
$worldConfigProcess.ExitCode
```

| 命令参数 / 脚本 | 覆盖 / 预期 |
|---|---|
| `--headless --path . -s res://dev_res/verify/verify_loot_world.gd` | 三档难度与四关具名地点字段的独立期望；缺模板 / 空模板 / 缺装饰 / 缺战利品登记与错键反例；21 个普通池缺来源分支反例；缺配置散布器明确报错；五类车辆变体与颜色数 / 贴图范围一致；外部池资源深复制隔离；624 个点、618 个登记点和全部容器 / 池引用；`LOOT_WORLD_CHECKS=1435 ERRORS=0` |
| `--path . -s res://dev_res/verify/verify_loot_world.gd -- --screenshot` | 非 headless 保存屋前 / 屋后 / 室内及独立相机的残骸远北侧四张截图；屋顶 alpha 1 / 0.25 / 0、门 alpha 1 / 1 / 0.25；残骸 alpha 0.4；`LOOT_WORLD_CHECKS=1444 ERRORS=0` |
| `--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only core --case spatial_bounds_` | 玩家实际胶囊范围核对、屋顶四边 / 两角及残骸前后 / 左右边缘内外 1 px 的实际 alpha；`CASES=3 FAILED=0`；完整 core 为 143 例 |
| `--headless --path . -s res://dev_res/generate_loot.gd -- --events <missing_food.txt 的生成路径>` | 先跑 `verify_loot_world` 生成反例文件，路径由该脚本的 `OUTPUT` 常量指定；缺食物饮料普通分支时退出 1，打印 `ERROR 普通分支缺少概率来源：食物饮料`，不写资源；`missing_gun_rack.txt` 同样覆盖无门的武器架池 |
| `node dev_res/verify/migrate_loot_scenes.cjs` | 旧池选择器、车色配置和标记候选的批量迁移；已迁移场景输出 `LOOT_SCENES_MIGRATED=0` |
| `--headless --path . -s res://dev_res/verify/migrate_world_resources.gd` | 通过引擎重新保存具名字段的关卡资源；为缺少 UID 的难度与装饰资源补 UID；已有 UID 不改 |
| `./dev_res/verify/verify_loot_artifacts.ps1` | 既有资源 / 引用 UID、节点身份、新脚本 UID 与世界基线不变 |

种子 1、关卡零的初始地面物品为 245 件，主场景用例在一次必出车辆搜索后测得峰值 246 件，拾取后回到 245 件。世界配置校验保留此测量过程和峰值断言；测试概率只在 `duplicate_deep(Resource.DEEP_DUPLICATE_ALL)` 得到的独立表中修改。校验不重建 `baseline/world_digest.json`，常规验收还运行 `core`、`loot`、`items`、`combat`、`creature`、`status_services` 和三组场景加载。

`verify_loot_world` 故意调用未注入配置的散布器，并要求只产生一条指定的 `push_error`，收集后计为预期反例；因此 stderr 有 `DecorationScatterer 缺少模板与装饰配置`，汇总仍为零错误。其它引擎错误不豁免。V9 同时核对池 / 套装列表每个物品编号旁的项目编号与名称说明。

## 时间、天气与环境生存校验

部署与结构用例入口：`--headless --path . -s res://dev_res/verify/verify_gameplay.gd -- --only deploy`。当前1071例覆盖双物品围栏菜单、方向/预览/建造/耗时/成本、取消与受击继续、100 像素边界、占位与暖区、真实建筑/地面、幽灵完整帧和原点、双玩家/旧界面/重绑、配置和来源失效、提交通知重入，以及模板/部署围栏、两种射手、全部生物的新接触/再次接触、冲撞、普通障碍挡弹、伤害倍率、恢复、破损/淡出/物理移除与完整父链。`--only deploy --case campfire_` 选取54例，覆盖篝火部署/点火/三次燃烧、热光音与动画、全部六种真实Cook、同帧移位复查、双玩家争用、世界绑定、通知和状态恢复。

`survival` 共 264 例，含三难度 × 昼夜 × 晴雨 × 屋檐 × 热源 × 三种衣物的 144 例独立公式期望，整日信号、天气 25% 与冷感染 44% 固定种子统计、五秒随机检查、冷热后果、特殊消费 / 维生素 / 四环素、稳定消费完成身份、建筑 / 光源 / 暂停 / 重入、音频补间、粒子与无备弹空仓提示。W13 先按变换后的矩形筛选，再把每个不透明像素单元变换到另一精灵的局部坐标，使用分离轴检查正面积交集；支持奇偶尺寸、亚像素、缩放 / 旋转 / 镜像 / 帧 / 图集，单纯边界相触和透明边缘不构成可见重叠，真实重叠反例继续失败。世界摘要基线保持不变。

`survival_regressions.gd` 增补 69 例，覆盖维生素分数期限 / 救命消费与生肉感染、零温中性感染、连续降水、分类热源、感染基础伤害顺序、同轨音量 / 中断交叉淡化、天数逐段提示 / 音效、完整天气包络、世界 null / 释放 / 重绑、10 种生物家族、35 栋建筑独立热值与角点表的脚部门内外 / 四边和加油岛。

`--path . -s res://dev_res/verify/snapshot_survival.gd` 非 headless 保存白天、夜晚、雨、暴风雪四图，同时用调试入口推进完整昼夜并检查室外降温 / 穿保暖衣物进入暖屋回升。`setup_survival_scenes.gd` 生成测试热源场景及缺失的引擎节点身份，保留已有资源和节点身份。

`survival_lifecycle_regressions.gd` 共 17 例，覆盖真实菜单的维生素声音及四次提示点击自然结束、远离原点的声音跟随 / 组件离树清理、无玩家 World 重入后晚绑定、实际时钟订阅下天气起止边界与大小步长等价、1/60 / 1/120 / 0.01 秒与单次 360 秒的手动 / 时钟天气边界、真实 World 停用 Entities 后重绑并恢复的完整订阅及停雨 / 昼夜表现、停用期间分别释放注入时钟 / 天气后恢复不访问失效来源且可注入替代来源、入树前绑定在首次入树后生效、分钟内天气边界、即时停雨 / 屋檐切音、死亡停钟、全树暂停 / 世界停用 / 玩家停用以及循环组件自身清理。可用 `--only survival --case survival_lifecycle_` 单跑；这些音频生命周期检查同时核对自然完成通知、全部声道停止和补间清理。

`harvest` 当前910例；世界动作边界238例的完整矩阵和筛选入口见 `todo/docs/校验与工具.md`“世界动作与完成通知边界”。所有模式检查完整成本/数量/状态/通知与真实恢复；完整组包含一条实际fallback的预期警告，可用性查询不打印警告。

帐篷专项 `--only deploy --case tent_` 当前40例：装备入口/耗时/取消/受击、来源/暖区、完整帧/原点/U形底座、300生命/150破损阈值、两类射线/全部生物接触、甜蜜家园/挡雨、两玩家屋顶透明与换绑、5秒噪声/<300边界/1000半径/重入、残骸及入树前生命恢复。`--only loot --case real_tent_` 当前7例检查真实保护区的完整/破损/屋顶外围/摧毁/删除/异世界/退组。

陷阱专项 "--only deploy --case trap_" 当前133例，覆盖三套件菜单/耗时/完成成本/取消/受击、各选址规则与幽灵帧、全部生物/NPC易感接口/玩家排除、布防与一次性、世界/父链/延迟目标失效/重入/双玩家旧界面、固定种子弹片批次/方向/射程/噪声、玩家三难度与两护甲、全部结构伤害、遮挡与状态恢复。

播种专项 --only deploy --case planting 当前279例，由 gameplay_planting.gd 注册到deploy组；覆盖六种来源、五秒完成成本/取消/受击、手持园艺工具、完整来源/代次/世界与提供者失效、真实土壤/路面/边缘/暖区/车内/特殊地点查询、种子包五次磨损和最后果实移除、农艺/成熟收获、两玩家/界面重绑，以及世界与成本同时发布。

部署截图入口为 `--path . -s res://dev_res/verify/snapshot_deploy.gd`（非 headless），由 `deployment_snapshot_runner.gd` 在真实主场景通过库存动作完成部署与播种。输出 `out/deployment/` 九张 PNG：合法/非法围栏预览、已建围栏、夜间篝火、初生/成熟作物、帐篷、僵尸接触捕兽夹前后。检查真实夜间时钟与夜幕、接触信号、TRAP 来源、独立固定为 200 的普通僵尸捕兽夹伤害、正生命损失、死亡和一次性删除，成功输出 `DEPLOYMENT_SCREENSHOTS=9 ERRORS=0`。指定引擎须用隐藏 `Start-Process -Wait -PassThru` 和 stdout/stderr 重定向取得真实退出码。

玩法和截图工具逐次等待 `SceneTree.physics_frame`，再用零时长、物理处理且忽略时间倍率的 `SceneTreeTimer` 等待该步节点回调完成，每步不追加渲染帧等待。GUI 拖动高亮、氛围停用后的恢复处理、节点释放和渲染采样另行等待。玩家切换武器保留 0.1 秒冷却，以及五步仍拒绝、再两步允许的断言；默认命令无需 `--fixed-fps`。

部署组当前1071例；公开入口契约43例筛选 contracts_，覆盖独立目录与六来源产物、合法磨损继续、固定流弹片分支、真实沙覆盖与脚下岸边例外、篝火保留节点重入、连续网、动作声/布防消息归属、触发提交及分批伤害、自身脚部预览占位。`--case projectile_` 为313例真实发射：三种子下两弓/两箭×五结构和移动结构的普通/致死固定伤害、非结构随机控制、AK-74/FNX-45/五颗Remington 870的真实装备枪弹及爆头分类，另有普通障碍和十种真实射手武器×五结构/玩家本体/玩家代理/NPC/测试目标的伤害分类。snapshot_deploy 对合法/非法幽灵的实际渲染像素断言；接口见 todo/docs/建造部署与种植.md。

`node dev_res/verify/verify_deployment_contract_docs.cjs` 检查56项公开契约，覆盖伤害分类、随机弹片、农艺、脚下岸边例外、分批伤害、篝火重入，以及篝火/铁丝网文件聚合、稳定目标与材料恢复、弹片可信工厂、调度、随机流、短线、清理余量和 `can_save()` 门禁。两份文档各六种沙岸许可变异要求AT_FEET子句明确允许，拒绝否定或借用PREVIEW句。支持 `--documents-root <目录>` 检查独立文档快照。汇总 `DEPLOYMENT_DOC_CONTRACTS checks=56 errors=0`，错误退出1。

## 载具验收

`verify_gameplay.gd -- --only vehicle` 当前416例，覆盖两车型运动、输入 / 互斥、真实碰撞、油料维护、生成与同型重生、HUD / 声音 / 灯 / 烟 / 爆炸 / 噪声。`snapshot_vehicle.gd` 非headless运行真实主场景，输出到 `out/vehicles/`，两车型分别包含找到车、上下车、实际输入驾驶、碰撞标准围栏、库存菜单加油与建筑 / 树前后遮挡截图。截图夹具冻结敌人和生存时钟，需要时补测试油料，在车前放一个标准围栏；遮挡对照停用车体物理并放到生成建筑 / 树的前后。常规世界模板及基线不变。

`--only vehicle --case motion_contract` 当前12例，独立核对两车型松油门与保留配置滑行、正反向速度比例转向、五秒左右转弯90°恢复边界、当前上限音高和油尽后曲线。`powershell -NoProfile -ExecutionPolicy Bypass -File dev_res/verify/verify_vehicle_contracts.ps1` 检查功能断言措辞、双参数碰撞通知文档、截图数值独立、来源枚举及保存记录完整性，当前12项，有错误退出1。

`--case input_contract` 当前4例，覆盖前后独立输入 / 双键油尽、真实World库存与天赋菜单的前进 / 倒车差异、普通锁与双玩家改绑。`--case surface_pause_contract` 当前2例，检查服务仍处理时地表Entities单独禁用的重生余量 / 随机状态与恢复期限；`--case fuel_warning_contract` 当前2例，检查两车型低油阈值上下 / 恰好、零油、损坏并存及加油清除。

`--case noise` 当前8例，检查独立车辆和地图服务的2秒期限：停放后首次高速立即发布、低速 / 倒车保留期限、0.04秒迟到重计时边界、长步长一次事件、半径300 / 位置 / 世界隔离、无人滑行、两车 / 换车 / 重生共享节拍、树 / 服务 / Entities暂停、通知重入及离树清理。

`--only save --case work` 当前238例：六种播种来源各自库存/PLAYER地面、完成/取消的两轮真实JSON文件与字节比较（24例）；七种部署条目、横竖变体与阔剑四朝向的完成/取消（24例）；两类坏动作描述/当前位置与来源拒绝、活动组件隔离/准备窗口门禁（3例）；真实完整世界种植/篝火部署各两轮文件（2例）；十种制作配方完成/取消（20例）、六种生食各生吃/烹饪完成/取消（24例）、水泵直饮与两种容器装水完成/取消（6例）、两种鱼竿各池塘/海岸完成/取消（8例）均走完整World双轮真实文件，比较全部章节与字节，独立验证营养/感染、库存与PLAYER地面材料、剩余水量、产物/鱼种、耐久成本、随机续流与完成仅一次。独立验证剩余时间之前零成本、到期一次发布/扣料、取消零成本、手持工具不磨损、装备帐篷保留合法耐久、恢复不播放首音及建筑幽灵姿态。角度按最短弧差比较，涵盖半圈朝向的正负边界。

`--only save --case stats_`覆盖14项统计专项：九个计数和目标/武器/消费/驾驶细分两轮真实文件与字节，非法字段和同步通知重入，全部十二生物类型、当前玩家致死归属及旧玩家解绑，实际装备的近战/飞箭/枪弹武器身份，开始/取消/直接效果与完成计数隔离，包扎完成，karma夹取顺序及八模式限制，装备同步查询和两车型驾驶，以及实际user槽中消费/包扎恢复一次与两轮字节不变。独立程序验收还比较完整非默认统计和独立僵尸17/拳头11/止血6/karma42。统计另覆盖坦克枪/拳致死与Boxer十次边界、四种具名霰弹枪对十一可受击类型的三难度矩阵、非致死霰弹和混合致死负例，以及旧/当前记录纠正后两轮文件与字节。三深度真实地堡先验证五次拳杀不解锁Redneck，再验证五次霰弹致死单次写账号，最后用坦克拳杀跨Boxer边界；退出后仍续计。

`--only modes --case character_`当前22例（18个初装用例及4个角色偏好/重复死亡/菜单用例），检查十五角色独立初装/弹仓/口袋/份量/免费天赋/皮肤/初始持有槽、两轮完整玩家文件与字节、身份/重复初始化/通知重入与失败落地，六个可用角色实际新局→自动槽→两轮World读档与字节相同；专用角色槽17003最后删除，账号夹具只临时修改内存并还原。

`--only modes --case spawn_mode`当前12例，完整modes组86例：实际射手与狼/鹿/兔刷新、全部源军队子型转换、狼4/鹿1/兔1的独立六候选抽样、2/5秒密度精确边界与大步切分、180/3000/5000秒密度/暴风雪差异、等待中与已转换的四种完整World两轮文件/字节、控制器坏记录/不匹配模式拒绝、暂停/地表切换/离树重入/死亡不推进。生成的出生点实际frame/subtype持久化，生物仍重刷。


`--only modes --case radiation`当前11例：独立最近区/边缘/舍入/分档与衣物耐久保护，五秒伤害/衰减和死亡先于消费，Blood Bag（本项目物品id81）/Saline Bag（本项目物品id80）/Whiskey（本项目物品id53）的完成/取消/份量，非空地表区域及进行中治疗的两次完整世界文件与字节，三层地堡各四区及两次地表规范化完整文件，非法状态/区域与暂停/解绑/重入。完整modes组86例。


菜单与存退截图入口：非headless `--path . -s res://dev_res/verify/snapshot_menu.gd -- --operation capture/create/restore`。capture输出主菜单、新局、角色解锁说明、暂停、死亡；create默认真实游玩180秒（可用--play-seconds指定不超过180的秒数），保存退出并记录真实槽金样；另一个进程restore从菜单继续，比较完整运行期JSON字段与金样字节，保存世界/背包前后图，结束删专用槽17007。输出out/menu；每个图形进程使用out/menu/character_account.json独立空账号，启动时检查账号路径隔离。截图在布局处理后通过RenderingServer.force_draw强制重绘，使Windows隐藏进程在暂停画面下也能采样。diag操作diagnose只用于从既有金样重建孤立诊断槽，不替代真实退出/继续验收。失败保留槽与actual记录。

独立程序的刷新材料点火检查使用专用槽17004，依次执行create_service_close、restore_service：真实LootService生成Matches（本项目物品id20，Matches），三秒点火推进一秒后发送窗口关闭通知；独立重启比较全部字段和文件字节，验证两秒余量、截止前不扣料、完成只扣一份且篝火燃烧180秒。动作材料子记录检查覆盖15类非法数据，包括缺失/非数组/错误来源/份量/身份、重复和跨组共享；全部先验失败保持节点、计数、注册表与随机流。

SERVICE材料专项共127例：六类种植来源完成/取消12例；六种允许地面材料的部署条目全部方向完成/取消22例，另有帐篷须装备拒绝对照1例；十配方的第一/第二/双SERVICE来源完成/取消56例（布袋升级保留已装备第二源）；六种生食生吃/烹饪完成/取消24例；两种水容器装水完成/取消4例；两种鱼竿池塘/海岸完成/取消8例。所有合法进行中材料保存准确身份与份量，完成或取消后新档排除临时action_items；完整World专项比较两轮全部章节与文件字节。

`--only save --case json_nested_integer` 当前1例，直接对混合整数/整数值浮点、JSON安全整数两端、嵌套与typed容器三轮文件逐字节比较，保持原调用方类型/共享容器；同时核精确正负补偿、Unicode、64位随机文本和非法写入保护。`--only save --case json_` 当前7例，包含海岸JSON状态；普通数字先在独立无类型容器编码为float。

`verify_save_contract_docs.ps1`检查必要SERVICE动作材料的存档与公开身份查询说明，并核对save/modes及各专项的注册数量。`verify_gameplay.gd -- --only save --list`或`--only modes --list`仅列出真实注册用例，不执行玩法或写账号；文档检查从该清单计算期望，输出SAVE_DOC_CONTRACTS checks/errors，有错误退出1。可用DocumentsRoot检查独立文档快照，日志默认在dev_res/verify/out/save_contracts。
