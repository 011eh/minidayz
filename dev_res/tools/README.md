# 精灵碰撞形状拟合（`fit_sprite_shapes.gd`）

按 `Sprite2D` 当前帧（考虑 `hframes` / `vframes` / `frame` / `region` / `offset` / `centered` / 翻转与节点变换）的不透明像素，给指定 `CollisionShape2D` 拟合一个 `CapsuleShape2D`；`--polygon` 切换为树干基部的 `ConvexPolygonShape2D`。默认只打印量得的范围和拟合结果，不改文件。

```powershell
$G = 'D:\dev\godot\Godot_v4.7-stable_win64.exe'
& $G --headless --path . -s res://dev_res/tools/fit_sprite_shapes.gd -- --scene res://environment/objects/tree_pine_1.tscn --shape InteractionArea/CollisionShape2D --preview
```

| 参数 | 含义 |
|---|---|
| `--scene <res 路径>` | 可重复；或用 `--dir <res 目录>` + 可选 `--match <文件名子串>` |
| `--sprite <节点路径>` | 默认取第一个 `Sprite2D` |
| `--shape <节点路径>` | 要拟合的 `CollisionShape2D`；不给则只打印范围 |
| `--alpha <0–255>` | 不透明阈值，默认 250，可排除半透明阴影 |
| `--bottom <px>` | 只取不透明区域最底部若干行（树干、底座）；0 为整个不透明区域 |
| `--median` | 横向范围取每行跨度的中位数，避免根部外扩或零星树冠像素撑宽 |
| `--polygon` | 按树干基部点拟合凸多边形；必须指定 `--shape`，不与胶囊拟合参数组合 |
| `--points "x1,y1 x2,y2 ..."` | 多边形模式的手工基部点，使用场景根节点坐标；至少三个非共线点，只允许一个 `--scene`，覆盖自动检测 |
| `--pad <px>` | 多边形外扩，默认 1.5；必须非负 |
| `--max-vertices <3–8>` | 多边形顶点上限，默认 8；向外合并支撑边，不切掉基部点，优先避免尖角延长 |
| `--orient auto\|vertical\|horizontal` | 胶囊方向；`auto` 按范围宽高决定。俯视地面脚印用 `horizontal` |
| `--length <px>` | 竖向时从范围底部向上的长度，代替量得的高度 |
| `--cover <节点路径>` | 让胶囊包住另一个形状（如物理碰撞）：横向时以它的中心为中心，半径不小于它的半高 + `--pad-radius` |
| `--pad-radius <px>` / `--pad-length <px>` | 半径与长度的外扩，默认 1 / 3（长度两端各加） |
| `--align-x` | 平移 `Sprite.position.x`，使量得范围的中心落在根节点 x = 0 |
| `--preview` | 写 `dev_res/tools/out/<场景名>.png`（4 倍）：黄框为不透明范围，青框为拟合范围，品红为目标形状，红为其它碰撞形状，灰十字为根节点；多边形另画品红边线和青色基部点（自动或手工） |
| `--apply` | 写回 `.tscn` |

`--apply` 只修补文本：替换目标节点的 `position` / `rotation` / `shape` 行，替换只被该节点使用的旧 sub_resource，其余内容（场景与外部资源 UID、导出值、`unique_id`）不动。场景里还没有覆盖该继承节点时，会追加一个最小的节点覆盖段。位置与尺寸吸附到 0.5 px。

多边形顶点使用目标节点局部坐标，`position` 与 `rotation` 显式归零，保留其缩放。先在根节点坐标中求凸包、外扩和简化，再转换到节点坐标并吸附到 0.5 px，重新求凸包；写入前检查所有基部点仍在形状内。简化与吸附可能让局部外扩量略大于 `--pad`。旧形状有其它使用者时保留旧资源，为目标建立独立资源；资源 id 冲突时使用未占用的后缀。

单树当前形状由两次运行生成（先树干，再以树干为基准放大交互区域）：

```powershell
$scenes = 'leaves_1','leaves_2','leaves_3','leaves_4','pine_1','pine_2' | ForEach-Object { '--scene', "res://environment/objects/tree_$_.tscn" }
& $G --headless --path . -s res://dev_res/tools/fit_sprite_shapes.gd -- @scenes --shape Trunk/TrunkShape --bottom 8 --median --orient horizontal --pad-radius 0 --pad-length 0 --align-x --apply
& $G --headless --path . -s res://dev_res/tools/fit_sprite_shapes.gd -- @scenes --shape InteractionArea/CollisionShape2D --cover Trunk/TrunkShape --bottom 8 --median --orient horizontal --pad-radius 3 --pad-length 4 --apply --preview
```

当前 `--align-x` 对中位范围中心为负半像素的场景存在重复运行漂移：上述树干命令移除 `--apply` 后，`tree_leaves_2`、`tree_leaves_4`、`tree_pine_2` 的贴图与树干中心会向右偏移 1 px；尺寸仍与场景一致。交互命令移除 `--apply` 后全部匹配现有形状。胶囊算法保留此行为。

多边形自动检测按列取最低的达标不透明像素，检查底部连续 4 行的暖色树干像素；只接受不透明范围底部 40% 内、宽度 2–16 px、相邻底部深度差不超过 3 px 的窄段。每段保留其基部点凸包。这是候选检测：重叠树木可能遮住后排基部，暖色树冠也可能产生候选；必须查看预览，必要时使用 `--points`。

四种树簇均使用手工基部点：A、B 补上可见后排基部；C 排除暖色树冠候选；D 包住根部两侧外扩。点只取可见树干与地面的接触边界，未沿树冠或半透明阴影外缘取点。每个簇使用继承的 `Shape`，以一个凸实体保持整张贴图的遮挡顺序。

以下是生成当前四个树簇形状和预览的完整命令。在仓库根目录执行；Windows 的 `Start-Process` 合并参数时，需要为含空格的 `--points` 值保留双引号：

```powershell
$G = 'D:\dev\godot\Godot_v4.7-stable_win64.exe'
$treeShapeLogDir = 'dev_res/verify/out/tree-cluster-shape'
New-Item -ItemType Directory -Force -Path $treeShapeLogDir | Out-Null
$treeShapeImport = Start-Process $G -ArgumentList '--headless','--path','.','--import' `
  -Wait -PassThru -WindowStyle Hidden `
  -RedirectStandardOutput "$treeShapeLogDir/import.log" -RedirectStandardError "$treeShapeLogDir/import.err"
if ($treeShapeImport.ExitCode -ne 0) { throw "Import failed: $($treeShapeImport.ExitCode)" }
$treeShapeBasePoints = [ordered]@{
  a = '-61,-53 -49,-50 -39,-53 -28,-37 -18,-34 -10,-38 -2,-6 8,-2 17,-6 29,-31 38,-27 47,-32 48,-73 54,-69 63,-73'
  b = '-66,-18 -53,-15 -46,-18 -48,-25 -43,-23 -34,-26 -43,-8 -24,-5 -15,-8 -4,-20 7,-15 16,-20 23,-14 36,-12 43,-15 41,-25 53,-22 61,-25'
  c = '-46,-44 -35,-41 -28,-44 -19,-22 -9,-18 0,-22 1,-11 17,-9 28,-12 31,-32 48,-29 55,-32'
  d = '-48,-18 -27,-14 -20,-18 -20,-31 -10,-28 -2,-31 -1,-26 15,-24 24,-27 31,-18 43,-15 52,-19'
}
foreach ($treeShapeKey in $treeShapeBasePoints.Keys) {
  $treeShapeArgs = '--headless','--path','.','-s','res://dev_res/tools/fit_sprite_shapes.gd','--',
    '--scene',"res://environment/objects/tree_cluster_$treeShapeKey.tscn",'--shape','Shape',
    '--polygon','--pad','1.5','--max-vertices','8',
    '--points',('"' + $treeShapeBasePoints[$treeShapeKey] + '"'),'--apply','--preview'
  $treeShapeFit = Start-Process $G -ArgumentList $treeShapeArgs -Wait -PassThru -WindowStyle Hidden `
    -RedirectStandardOutput "$treeShapeLogDir/apply-$treeShapeKey.log" `
    -RedirectStandardError "$treeShapeLogDir/apply-$treeShapeKey.err"
  "tree_cluster_${treeShapeKey}: exit=$($treeShapeFit.ExitCode)"
  if ($treeShapeFit.ExitCode -ne 0) { throw "Shape fitting failed: $treeShapeKey" }
}
```

预览为 `dev_res/tools/out/tree_cluster_a.png`、`tree_cluster_b.png`、`tree_cluster_c.png`、`tree_cluster_d.png`。去掉 `--apply` 可复算而不写场景。去掉 `--points` 及其值可查看自动检测结果。

退出码：0 全部成功；1 有参数、场景读取、节点查找、拟合、预览保存或写入失败。
