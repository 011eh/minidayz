param(
    [string]$ProjectPath = (Join-Path $PSScriptRoot '../..'),
    [string]$GodotPath = 'D:\dev\godot\Godot_v4.7-stable_win64.exe',
    [string]$OutDir = 'dev_res/verify/out/building_anchor_docs',
    [string]$DocumentsRoot = ''
)

$ErrorActionPreference = 'Stop'
$anchorRoot = [IO.Path]::GetFullPath($ProjectPath)
$anchorOutput = if ([IO.Path]::IsPathRooted($OutDir)) { [IO.Path]::GetFullPath($OutDir) } else { [IO.Path]::GetFullPath((Join-Path $anchorRoot $OutDir)) }
$allowedOutput = [IO.Path]::GetFullPath((Join-Path $anchorRoot 'dev_res/verify/out')) + [IO.Path]::DirectorySeparatorChar
if (-not $anchorOutput.StartsWith($allowedOutput, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Anchor output must stay inside dev_res/verify/out.'
}
$documentRoot = if (-not $DocumentsRoot) { $anchorRoot } elseif ([IO.Path]::IsPathRooted($DocumentsRoot)) { [IO.Path]::GetFullPath($DocumentsRoot) } else { [IO.Path]::GetFullPath((Join-Path $anchorRoot $DocumentsRoot)) }
[void][IO.Directory]::CreateDirectory($anchorOutput)
$script:anchorChecks = 0
$script:anchorErrors = 0

function Test-Anchor([bool]$Condition, [string]$Name) {
    $script:anchorChecks++
    if (-not $Condition) {
        $script:anchorErrors++
        [Console]::WriteLine('FAIL ' + $Name)
    }
}

function Get-Section([string]$Document, [string]$Heading) {
    $match = [regex]::Match($Document, '(?ms)^## ' + [regex]::Escape($Heading) + '\r?\n(.*?)(?=^## |\z)')
    Test-Anchor $match.Success ('section exists ' + $Heading)
    return $match.Groups[1].Value
}

function Get-SceneCoordinates([string]$Section) {
    $coordinates = @{}
    foreach ($match in [regex]::Matches($Section, '(?m)^\|\s*(\w+\.tscn)\s*\|\s*\((-?[\d.]+),\s*(-?[\d.]+)\)\s*\|')) {
        $name = $match.Groups[1].Value
        Test-Anchor (-not $coordinates.ContainsKey($name)) ('unique scene row ' + $name)
        $coordinates[$name] = @(
            [double]::Parse($match.Groups[2].Value, [Globalization.CultureInfo]::InvariantCulture),
            [double]::Parse($match.Groups[3].Value, [Globalization.CultureInfo]::InvariantCulture)
        )
    }
    return $coordinates
}

$probePath = Join-Path $anchorOutput 'building_anchor_probe.gd'
$probe = @'
extends SceneTree

func _initialize() -> void:
	var records: Array[Dictionary] = []
	var errors := 0
	for file in DirAccess.get_files_at("res://environment/building"):
		if not file.ends_with(".tscn") or file in ["building.tscn", "door.tscn", "door_double.tscn", "dot.tscn"]:
			continue
		var packed := load("res://environment/building/" + file) as PackedScene
		if packed == null:
			push_error("Building scene could not be loaded: " + file)
			errors += 1
			continue
		var building := packed.instantiate() as Building
		if building == null:
			push_error("Expected a Building scene: " + file)
			errors += 1
			continue
		var inside := building.get_node("Inside") as Sprite2D
		var bounds := inside.transform * inside.get_rect()
		var bottom_center := Vector2(bounds.get_center().x, bounds.end.y)
		records.append({"scene": file, "x": bottom_center.x, "y": bottom_center.y,
			"footprint_matches": bounds.is_equal_approx(building.footprint_rect())})
		building.free()
	print("BUILDING_ANCHOR_GEOMETRY=" + JSON.stringify(records))
	quit(0 if errors == 0 else 1)
'@
[IO.File]::WriteAllText($probePath, $probe, [Text.UTF8Encoding]::new($false))
$stdoutPath = Join-Path $anchorOutput 'geometry.stdout.log'
$stderrPath = Join-Path $anchorOutput 'geometry.stderr.log'
$process = Start-Process -FilePath $GodotPath -ArgumentList @(
    '--headless', '--path', ('"' + $anchorRoot + '"'), '-s', ('"' + $probePath + '"')
) -WorkingDirectory $anchorRoot -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
$stdout = [IO.File]::ReadAllText($stdoutPath)
$stderr = [IO.File]::ReadAllText($stderrPath)
$geometryLine = [regex]::Match($stdout, '(?m)^BUILDING_ANCHOR_GEOMETRY=(.+)$')
Test-Anchor ($process.ExitCode -eq 0 -and $stderr.Length -eq 0 -and $geometryLine.Success) 'scene geometry probe succeeds without diagnostics'
if (-not $geometryLine.Success) {
    Write-Output $stdout
    Write-Output $stderr
    exit 1
}
$geometry = ConvertFrom-Json -InputObject $geometryLine.Groups[1].Value
[IO.File]::WriteAllText((Join-Path $anchorOutput 'geometry.json'), ($geometry | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))
Test-Anchor ($geometry.Count -eq 35) 'all documented concrete building scenes are inspected'

$anchorDoc = [IO.File]::ReadAllText((Join-Path $documentRoot 'todo/02a-建筑锚点统一.md')).Replace([string][char]96, '').Replace('**', '')
$templateDoc = [IO.File]::ReadAllText((Join-Path $documentRoot 'todo/03-地块模板设计.md')).Replace([string][char]96, '').Replace('**', '')
$currentSection = Get-Section $anchorDoc '当前几何'
$currentOffsets = Get-SceneCoordinates $currentSection
$historySection = Get-Section $anchorDoc '历史 shift 表'
$historyOffsets = Get-SceneCoordinates $historySection
Test-Anchor ($historyOffsets.Count -eq $geometry.Count) 'historical shift table covers the inspected scene set'
Test-Anchor ($anchorDoc -match '历史 shift 表只[^\r\n]*旧项目[^\r\n]*再锚定') 'shift table describes historical project migration'
Test-Anchor ($anchorDoc -match '当前[^\r\n]*槽位[^\r\n]*不得重复加 shift') 'current slots must not apply historical shift again'
Test-Anchor ($anchorDoc -match '新[^\r\n]*候选[^\r\n]*实际[^\r\n]*几何') 'new candidates use actual geometry'
Test-Anchor ($currentSection -match '其余 30[^\r\n]*0\.5\s*px') 'remaining scene tolerance is documented'
Test-Anchor ($anchorDoc -match 'Inside\.transform\s*\*\s*Inside\.get_rect\(\)') 'anchor geometry includes the sprite transform'

$actualExceptions = @($geometry | Where-Object { [Math]::Abs($_.x) -gt 0.5 -or [Math]::Abs($_.y) -gt 0.5 })
Test-Anchor ($currentOffsets.Count -eq $actualExceptions.Count -and $currentOffsets.Count -eq 5) 'every noncentral scene has an explicit offset row'
foreach ($record in $geometry) {
    Test-Anchor ($historyOffsets.ContainsKey($record.scene)) ('historical scene set contains ' + $record.scene)
    Test-Anchor $record.footprint_matches ('documented bounds match footprint_rect ' + $record.scene)
    if ($currentOffsets.ContainsKey($record.scene)) {
        $expected = $currentOffsets[$record.scene]
        Test-Anchor ([Math]::Abs($record.x - $expected[0]) -lt 0.001 -and [Math]::Abs($record.y - $expected[1]) -lt 0.001) ('documented offset matches scene ' + $record.scene)
    } else {
        Test-Anchor ([Math]::Abs($record.x) -le 0.5 -and [Math]::Abs($record.y) -le 0.5) ('unlisted scene is within the documented tolerance ' + $record.scene)
    }
}
foreach ($scene in $currentOffsets.Keys) {
    Test-Anchor ($scene -in $actualExceptions.scene) ('offset row represents a noncentral scene ' + $scene)
}
foreach ($entry in @(@{ name = 'anchor'; text = $anchorDoc }, @{ name = 'template'; text = $templateDoc })) {
    Test-Anchor ($entry.text -notmatch '根节点原点\s*=\s*Inside|Inside\s*矩形底边中心均为|使\s*Inside[^\r\n]*底边中心落在根原点') ('no universal sprite center assertion in ' + $entry.name)
}
Test-Anchor ($templateDoc -match '五个[^\r\n]*偏移[^\r\n]*02a-建筑锚点统一\.md') 'template placement points to current offset exceptions'
Test-Anchor ($templateDoc -match '历史 shift[^\r\n]*旧项目[^\r\n]*当前[^\r\n]*不得重复') 'template placement limits historical shift application'
Write-Output ('BUILDING_ANCHOR_DOCS scenes={0} exceptions={1} checks={2} errors={3} probe_exit={4} stderr_bytes={5}' -f $geometry.Count, $actualExceptions.Count, $script:anchorChecks, $script:anchorErrors, $process.ExitCode, ([IO.FileInfo]::new($stderrPath)).Length)
exit ([int]($script:anchorErrors -gt 0))
