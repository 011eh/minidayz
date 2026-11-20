[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path,
    [string]$VerifierPath = (Join-Path $PSScriptRoot 'verify_handoff_docs.ps1'),
    [string]$OutDir = 'dev_res/verify/out/physics_layer_handoff'
)

$ErrorActionPreference = 'Stop'
$projectPath = (Resolve-Path $ProjectRoot).Path
$outputPath = if ([IO.Path]::IsPathRooted($OutDir)) { [IO.Path]::GetFullPath($OutDir) } else { [IO.Path]::GetFullPath((Join-Path $projectPath $OutDir)) }
$verifier = (Resolve-Path $VerifierPath).Path
$pwsh = (Get-Process -Id $PID).Path
$files = @(
    'todo/07-僵尸与生物AI.md',
    'todo/00a-系统接口契约.md',
    'todo/整项目规划/02-架构定案.md',
    'todo/docs/存档与游戏流程.md',
    'todo/03a-模板槽位数据.md',
    'todo/整项目规划/遗留事项.md',
    'todo/整项目规划/README.md'
)
$ledgerPath = $files[5]
$cases = @(
    @{ Name = 'current'; ExpectedExit = 0 },
    @{ Name = 'missing_layer_handoff'; RemoveRow = $true; ExpectedExit = 1 },
    @{ Name = 'missing_arrow_location'; Remove = '`combat/arrow_projectile.gd:7`'; ExpectedExit = 1 },
    @{ Name = 'missing_hitbox_location'; Remove = '`combat/bullet_hitbox.gd:6`'; ExpectedExit = 1 },
    @{ Name = 'missing_shared_declaration'; Remove = '`PhysicsLayers`'; ExpectedExit = 1 },
    @{ Name = 'missing_deferral_reason'; Remove = '本阶段禁止重构，保留给后续战斗维护'; ExpectedExit = 1 },
    @{ Name = 'missing_vest_capacity'; Remove = '| 苏式背心容量和护甲 |'; ExpectedExit = 1 },
    @{ Name = 'missing_input_boundary'; Remove = '| 玩家输入与交互细节 |'; ExpectedExit = 1 },
    @{ Name = 'missing_crafting_boundary'; Remove = '| 制作成本与采集呈现 |'; ExpectedExit = 1 },
    @{ Name = 'missing_trunk_probability'; Remove = 'Trunk Digger 的实际后备箱概率规则仍缺可靠来源'; ExpectedExit = 1 }
)
$failed = 0
foreach ($case in $cases) {
    $casePath = Join-Path $outputPath $case.Name
    foreach ($file in $files) {
        $destination = Join-Path $casePath $file
        New-Item -ItemType Directory -Force -Path (Split-Path $destination) | Out-Null
        Copy-Item -LiteralPath (Join-Path $projectPath $file) -Destination $destination
    }
    $target = Join-Path $casePath $ledgerPath
    $content = Get-Content -LiteralPath $target -Raw -Encoding utf8
    if ($case.ContainsKey('RemoveRow')) {
        $content = [regex]::Replace($content, '(?m)^\| 物理层常量重复维护 \|[^\r\n]*\r?\n', '')
    }
    if ($case.ContainsKey('Remove')) {
        if (-not $content.Contains($case.Remove)) {
            throw "Missing mutation target for $($case.Name)"
        }
        $content = $content.Replace($case.Remove, '')
    }
    Set-Content -LiteralPath $target -Value $content -Encoding utf8
    $stdout = Join-Path $casePath 'check.log'
    $stderr = Join-Path $casePath 'check.err'
    $process = Start-Process -FilePath $pwsh -ArgumentList @(
        '-NoProfile', '-File', ('"' + $verifier + '"'),
        '-ProjectRoot', ('"' + $casePath + '"')
    ) -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    $summary = Get-Content -LiteralPath $stdout -Encoding utf8 | Select-Object -Last 1
    $stderrBytes = (Get-Item -LiteralPath $stderr).Length
    if ($process.ExitCode -ne $case.ExpectedExit -or $stderrBytes -ne 0 -or $summary -notmatch '^HANDOFF_DOC_CHECKS=\d+ FAILURES=\d+$') {
        $failed++
    }
    "$($case.Name) exit=$($process.ExitCode) expected=$($case.ExpectedExit) stderr_bytes=$stderrBytes $summary"
}
"PHYSICS_LAYER_HANDOFF_CASES=$($cases.Count) FAILED=$failed"
if ($failed -gt 0) { exit 1 }
exit 0
