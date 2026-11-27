param(
    [string]$VerifierPath = (Join-Path $PSScriptRoot 'verify_handoff_docs.ps1'),
    [string]$OutDir = 'dev_res/verify/out/weapon_unlock_handoff'
)

$ErrorActionPreference = 'Stop'
$projectPath = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$outputPath = if ([IO.Path]::IsPathRooted($OutDir)) {
    [IO.Path]::GetFullPath($OutDir)
} else {
    [IO.Path]::GetFullPath((Join-Path $projectPath $OutDir))
}
$verifier = (Resolve-Path -LiteralPath $VerifierPath).Path
$shellPath = (Get-Process -Id $PID).Path
$files = @(
    'todo/整项目规划/README.md', 'todo/00a-系统接口契约.md',
    'todo/07-僵尸与生物AI.md', 'todo/整项目规划/02-架构定案.md',
    'todo/docs/存档与游戏流程.md', 'todo/03a-模板槽位数据.md',
    'todo/整项目规划/遗留事项.md'
)
$cases = @(
    @{ Name = 'current'; ExpectedExit = 0 },
    @{ Name = 'missing_entry'; RemoveRow = $true; ExpectedExit = 1 },
    @{ Name = 'unindexed_entry'; UnindexRow = $true; ExpectedExit = 1 },
    @{ Name = 'missing_support_boundary'; Remove = '当前没有独立武器解锁进度系统'; ExpectedExit = 1 },
    @{ Name = 'missing_current_behavior'; Remove = 'Breach 空投将原版有解锁门的五把武器按已解锁处理'; ExpectedExit = 1 },
    @{ Name = 'missing_deferral_reason'; Remove = '后续独立武器解锁玩法需另行实现'; ExpectedExit = 1 },
    @{ Name = 'missing_source_path'; Remove = 'origin/others/文档/datajs_export/game_events.decoded.txt:26397'; ExpectedExit = 1 }
)
$weapons = @(
    @{ Name = 'mac10'; Original = '原版物品 id 179 MAC-10'; Project = '本项目物品 id 194 MAC-10'; Flag = '`mac10_unlock`'; Source = '`game_events.decoded.txt:26397`' },
    @{ Name = 'vss'; Original = '原版物品 id 185 VSS'; Project = '本项目物品 id 189 VSS'; Flag = '`vss_unlock`'; Source = '`:26444`' },
    @{ Name = 'aug'; Original = '原版物品 id 177 AUG'; Project = '本项目物品 id 170 AUG'; Flag = '`aug_unlock`'; Source = '`:26454`' },
    @{ Name = 'saiga12'; Original = '原版物品 id 178 Saiga 12k'; Project = '本项目物品 id 183 Saiga-12'; Flag = '`saiga12_unlock`'; Source = '`:26464`' },
    @{ Name = 'sv98'; Original = '原版物品 id 186 SV-98'; Project = '本项目物品 id 186 SV-98'; Flag = '`sv98_unlock`'; Source = '`:26474`' }
)
foreach ($weapon in $weapons) {
    foreach ($field in @('Original', 'Project', 'Flag', 'Source')) {
        $cases += @{ Name = "missing_$($weapon.Name)_$($field.ToLowerInvariant())"; Remove = $weapon[$field]; ExpectedExit = 1 }
    }
}

$failed = 0
foreach ($case in $cases) {
    $casePath = Join-Path $outputPath $case.Name
    foreach ($file in $files) {
        $destination = Join-Path $casePath $file
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $destination))
        Copy-Item -LiteralPath (Join-Path $projectPath $file) -Destination $destination
    }
    $ledger = Join-Path $casePath 'todo/整项目规划/遗留事项.md'
    $content = [IO.File]::ReadAllText($ledger)
    $entryPattern = '(?m)^\| 武器解锁进度（Breach 空投差异） \|[^\r\n]*'
    $entry = [regex]::Match($content, $entryPattern).Value
    if (-not $entry) { throw 'Missing weapon unlock handoff entry' }
    if ($case.ContainsKey('RemoveRow')) {
        $content = $content.Replace($entry, '')
    }
    if ($case.ContainsKey('UnindexRow')) {
        $content = $content.Replace($entry, $entry.Trim('|', ' '))
    }
    if ($case.ContainsKey('Remove')) {
        if (-not $entry.Contains($case.Remove)) { throw "Missing mutation target for $($case.Name)" }
        $content = $content.Replace($entry, $entry.Replace($case.Remove, ''))
    }
    [IO.File]::WriteAllText($ledger, $content, [Text.UTF8Encoding]::new($false))
    $stdout = Join-Path $casePath 'check.out'
    $stderr = Join-Path $casePath 'check.err'
    $process = Start-Process -FilePath $shellPath -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $verifier + '"'),
        '-ProjectRoot', ('"' + $casePath + '"')
    ) -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    $process.ExitCode | Set-Content -LiteralPath (Join-Path $casePath 'check.exit')
    $summary = Get-Content -LiteralPath $stdout -Encoding UTF8 | Select-Object -Last 1
    $stderrBytes = (Get-Item -LiteralPath $stderr).Length
    $validSummary = $summary -match '^HANDOFF_DOC_CHECKS=\d+ FAILURES=(\d+)$'
    $summaryFailures = if ($validSummary) { [int]$Matches[1] } else { -1 }
    $expectsFailure = $case.ExpectedExit -ne 0
    if ($process.ExitCode -ne $case.ExpectedExit -or $stderrBytes -ne 0 -or -not $validSummary -or (($summaryFailures -gt 0) -ne $expectsFailure)) {
        $failed++
    }
    "$($case.Name) exit=$($process.ExitCode) expected=$($case.ExpectedExit) stderr_bytes=$stderrBytes $summary"
}
"WEAPON_UNLOCK_HANDOFF_CASES=$($cases.Count) FAILED=$failed"
if ($failed) { exit 1 }
exit 0
