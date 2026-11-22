param(
    [string]$VerifierPath = (Join-Path $PSScriptRoot 'verify_handoff_docs.ps1'),
    [string]$OutDir = 'dev_res/verify/out/night_vision_handoff'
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
    @{ Name = 'missing_device'; RemoveRow = $true; ExpectedExit = 1 },
    @{ Name = 'missing_design_location'; Remove = '`todo/08-体温昼夜天气.md:25`'; ExpectedExit = 1 },
    @{ Name = 'missing_additional_design_location'; Remove = '同文件 `:103`'; ExpectedExit = 1 },
    @{ Name = 'missing_action_and_visual_boundary'; Remove = '夜视设备尚无物品动作及视觉接入'; ExpectedExit = 1 },
    @{ Name = 'missing_perk_boundary'; Remove = '当前仅有夜视天赋的普通夜幕强度同步'; ExpectedExit = 1 },
    @{ Name = 'missing_deferral_reason'; Remove = '本阶段禁止新增玩法，保留给后续夜视设备功能实现'; ExpectedExit = 1 }
)
$failed = 0
foreach ($case in $cases) {
    $casePath = Join-Path $outputPath $case.Name
    foreach ($file in $files) {
        $destination = Join-Path $casePath $file
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $destination))
        Copy-Item -LiteralPath (Join-Path $projectPath $file) -Destination $destination
    }
    $ledger = Join-Path $casePath 'todo/整项目规划/遗留事项.md'
    $text = [IO.File]::ReadAllText($ledger)
    if ($case.ContainsKey('RemoveRow')) {
        $text = [regex]::Replace($text, '(?m)^\| 夜视设备 \|[^\r\n]*\r?\n', '')
    }
    if ($case.ContainsKey('Remove')) {
        if (-not $text.Contains($case.Remove)) { throw "Missing mutation target: $($case.Name)" }
        $text = $text.Replace($case.Remove, '')
    }
    [IO.File]::WriteAllText($ledger, $text, [Text.UTF8Encoding]::new($false))
    $stdout = Join-Path $casePath 'check.log'
    $stderr = Join-Path $casePath 'check.err'
    $process = Start-Process -FilePath $shellPath -ArgumentList @(
        '-NoProfile', '-File', ('"' + $verifier + '"'), '-ProjectRoot', ('"' + $casePath + '"')
    ) -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    $summary = Get-Content -LiteralPath $stdout -Encoding utf8 | Select-Object -Last 1
    $stderrBytes = (Get-Item -LiteralPath $stderr).Length
    if ($process.ExitCode -ne $case.ExpectedExit -or $stderrBytes -ne 0 -or $summary -notmatch '^HANDOFF_DOC_CHECKS=\d+ FAILURES=\d+$') {
        $failed++
    }
    "$($case.Name) exit=$($process.ExitCode) expected=$($case.ExpectedExit) stderr_bytes=$stderrBytes $summary"
}
"NIGHT_VISION_HANDOFF_CASES=$($cases.Count) FAILED=$failed"
if ($failed) { exit 1 }
exit 0
