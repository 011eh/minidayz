param(
    [string]$ScriptsRoot = (Join-Path $PSScriptRoot '../..'),
    [string]$OutDir = 'dev_res/verify/out/tool_paths'
)

$ErrorActionPreference = 'Stop'
$projectRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$scriptsPath = [IO.Path]::GetFullPath($ScriptsRoot)
$outputPath = if ([IO.Path]::IsPathRooted($OutDir)) {
    [IO.Path]::GetFullPath($OutDir)
} else {
    [IO.Path]::GetFullPath((Join-Path $projectRoot $OutDir))
}
[void][IO.Directory]::CreateDirectory($outputPath)
$cases = 0
$failed = 0
$parameters = @(
    @('verify/verify_building_anchor_docs.ps1', 'anchorOutput', 'anchorRoot', 'OutDir'),
    @('verify/verify_building_anchor_docs.ps1', 'documentRoot', 'anchorRoot', 'DocumentsRoot'),
    @('verify/verify_creature_tour.ps1', 'sourceFile', 'projectPath', 'SourcePath'),
    @('verify/verify_creature_tour.ps1', 'outputPath', 'projectPath', 'OutDir'),
    @('export/export.ps1', 'outputBase', 'projectRoot', 'OutDir'),
    @('verify/verify_save_contract_docs.ps1', 'contractOutput', 'contractRoot', 'OutDir'),
    @('verify/verify_save_contract_docs.ps1', 'documentRoot', 'contractRoot', 'DocumentsRoot'),
    @('verify/verify_snapshot_slots.ps1', 'snapshotOutput', 'snapshotRoot', 'OutDir'),
    @('verify/verify_scene_accounts.ps1', 'sceneOutput', 'sceneRoot', 'OutDir'),
    @('verify/verify_physics_layer_handoff.ps1', 'outputPath', 'projectPath', 'OutDir'),
    @('verify/verify_noise_recipe_docs.ps1', 'outputPath', 'projectPath', 'OutDir')
)

foreach ($entry in $parameters) {
    $scriptFile = Join-Path $scriptsPath ('dev_res/' + $entry[0])
    $tokens = $null
    $parseErrors = $null
    $ast = [Management.Automation.Language.Parser]::ParseFile($scriptFile, [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors.Count) { throw "Invalid PowerShell script: $scriptFile" }
    $assignment = $ast.Find({
        param($node)
        $node -is [Management.Automation.Language.AssignmentStatementAst] -and
            $node.Left.Extent.Text -eq ('$' + $entry[1])
    }, $true)
    if ($null -eq $assignment) { throw "Missing path assignment: $scriptFile $($entry[1])" }
    $relative = 'dev_res/verify/out/path input/../path input'
    $expected = [IO.Path]::GetFullPath((Join-Path $projectRoot $relative))
    foreach ($form in @('relative', 'absolute')) {
        $cases++
        $inputPath = if ($form -eq 'relative') { $relative } else { $expected }
        $actual = $null
        try {
            $actual = & {
                Set-Variable -Name $entry[2] -Value $projectRoot
                Set-Variable -Name $entry[3] -Value $inputPath
                Invoke-Expression $assignment.Right.Extent.Text
            }
        } catch {
            "PATH_EXCEPTION $($entry[0]) $($entry[3]) $form $($_.Exception.Message)"
        }
        if ($actual -ne $expected) { $failed++ }
        "PATH_CASE $($entry[0]) $($entry[3]) $form matches=$($actual -eq $expected)"
    }
}

$fixture = Join-Path $outputPath 'documents'
[void][IO.Directory]::CreateDirectory((Join-Path $fixture 'todo'))
foreach ($name in @('02a-建筑锚点统一.md', '03-地块模板设计.md')) {
    Copy-Item -LiteralPath (Join-Path $projectRoot ('todo/' + $name)) -Destination (Join-Path $fixture ('todo/' + $name))
}
$shellPath = (Get-Process -Id $PID).Path
foreach ($tool in @('verify_building_anchor_docs', 'verify_creature_tour')) {
    $scriptFile = Join-Path $scriptsPath ('dev_res/verify/' + $tool + '.ps1')
    $executableScript = Join-Path $outputPath ($tool + '.ps1')
    $originalDirectory = (Join-Path $projectRoot 'dev_res/verify').Replace("'", "''")
    $source = [IO.File]::ReadAllText($scriptFile).Replace('$PSScriptRoot', ("'" + $originalDirectory + "'"))
    [IO.File]::WriteAllText($executableScript, $source, [Text.UTF8Encoding]::new($true))
    foreach ($form in @('relative', 'absolute')) {
        $cases++
        $inputPath = if ($tool -eq 'verify_building_anchor_docs') { $fixture } else { Join-Path $projectRoot 'dev_res/verify/snapshot_creature.gd' }
        if ($form -eq 'relative') { $inputPath = $inputPath.Substring($projectRoot.Length + 1) }
        $parameter = if ($tool -eq 'verify_building_anchor_docs') { '-DocumentsRoot' } else { '-SourcePath' }
        $prefix = Join-Path $outputPath ($tool + '-' + $form)
        $toolOutput = $prefix.Substring($projectRoot.Length + 1)
        $process = Start-Process -FilePath $shellPath -ArgumentList @(
            '-NoProfile', '-File', ('"' + $executableScript + '"'),
            $parameter, ('"' + $inputPath + '"'), '-OutDir', ('"' + $toolOutput + '"')
        ) -WorkingDirectory $projectRoot -Wait -PassThru -WindowStyle Hidden `
            -RedirectStandardOutput ($prefix + '.log') -RedirectStandardError ($prefix + '.err')
        $log = [IO.File]::ReadAllText($prefix + '.log')
        $summary = if ($tool -eq 'verify_building_anchor_docs') {
            'BUILDING_ANCHOR_DOCS scenes=35 exceptions=5 checks=165 errors=0 probe_exit=0 stderr_bytes=0'
        } else { 'TOUR_CONTRACT CASES=10 FAILED=0' }
        $stderrBytes = (Get-Item -LiteralPath ($prefix + '.err')).Length
        if ($process.ExitCode -ne 0 -or $stderrBytes -ne 0 -or -not $log.Contains($summary)) { $failed++ }
        "TOOL_ENTRY $tool $form exit=$($process.ExitCode) stderr_bytes=$stderrBytes"
    }
}
"TOOL_PATH_CASES=$cases FAILED=$failed"
if ($failed) { exit 1 }
exit 0
