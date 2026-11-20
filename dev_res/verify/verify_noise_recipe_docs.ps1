[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path,
    [string]$VerifierPath = (Join-Path $PSScriptRoot 'verify_handoff_docs.ps1'),
    [string]$OutDir = 'dev_res/verify/out/noise_recipe_docs'
)

$ErrorActionPreference = 'Stop'
$projectPath = (Resolve-Path $ProjectRoot).Path
$outputPath = if ([IO.Path]::IsPathRooted($OutDir)) { [IO.Path]::GetFullPath($OutDir) } else { [IO.Path]::GetFullPath((Join-Path $projectPath $OutDir)) }
New-Item -ItemType Directory -Force -Path $outputPath | Out-Null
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
$cases = @(
    @{ Name = 'current'; ExpectedExit = 0 },
    @{ Name = 'recipe_equipment_execution'; File = $files[6]; Append = '- 合成产物是装备时落脚下，其它产物存放。'; ExpectedExit = 1 },
    @{ Name = 'noise_global_owner'; File = $files[0]; Append = '- 全局 `NoiseBus`（autoload 或 `WorldEvents` 信号）'; ExpectedExit = 1 },
    @{ Name = 'noise_static_example'; File = $files[0]; Append = 'NoiseBus.noise_emitted.emit(pos, radius)'; ExpectedExit = 1 },
    @{ Name = 'noise_global_decision'; File = $files[0]; Append = '- 噪声采用全局信号 `NoiseBus`'; ExpectedExit = 1 },
    @{ Name = 'noise_global_checklist'; File = $files[0]; Append = '- [x] `NoiseBus` 全局信号'; ExpectedExit = 1 },
    @{ Name = 'noise_missing_guard'; File = $files[0]; Remove = '    if noise_bus != null:'; ExpectedExit = 1 },
    @{ Name = 'noise_missing_lifetime'; File = $files[0]; Remove = '生物每次入树连接、离树断开，重入恢复一次订阅'; ExpectedExit = 1 },
    @{ Name = 'noise_missing_injection'; File = $files[0]; Remove = '`CreatureBody.bind_services(spawner, noise_bus, voices)`'; ExpectedExit = 1 },
    @{ Name = 'noise_static_contract'; File = $files[1]; Append = 'NoiseBus.noise_emitted(position, radius)'; ExpectedExit = 1 },
    @{ Name = 'noise_missing_contract_guard'; File = $files[1]; Remove = '返回 null 时跳过发声'; ExpectedExit = 1 },
    @{ Name = 'recipe_equipment_contract'; File = $files[1]; Append = '- 合成产物为装备时直接落脚下，其它合成产物采用标准存放链路。'; ExpectedExit = 1 },
    @{ Name = 'recipe_equipment_architecture'; File = $files[2]; Append = '- 合成产物是装备时调用 drop_to_world，其它产物调用 store_item。'; ExpectedExit = 1 },
    @{ Name = 'recipe_missing_contract_flag'; File = $files[1]; Remove = '制作落点由 `Recipe.drop_at_feet` 决定'; ExpectedExit = 1 },
    @{ Name = 'recipe_missing_architecture_flag'; File = $files[2]; Remove = '制作落点由 `Recipe.drop_at_feet` 决定'; ExpectedExit = 1 },
    @{ Name = 'recipe_missing_contract_tool'; File = $files[1]; Remove = '基础鱼竿（本项目物品 id 93，Basic Fishing Rod）的配方均为 true'; ExpectedExit = 1 },
    @{ Name = 'recipe_missing_architecture_tool'; File = $files[2]; Remove = '基础鱼竿（本项目物品 id 93，Basic Fishing Rod）的配方均为 true'; ExpectedExit = 1 },
    @{ Name = 'recipe_missing_transaction'; File = $files[1]; Remove = '将 `recipe.drop_at_feet` 传给 `commit_action`'; ExpectedExit = 1 }
)
$failed = 0

foreach ($case in $cases) {
    $casePath = Join-Path $outputPath $case.Name
    foreach ($file in $files) {
        $destination = Join-Path $casePath $file
        New-Item -ItemType Directory -Force -Path (Split-Path $destination) | Out-Null
        Copy-Item -LiteralPath (Join-Path $projectPath $file) -Destination $destination
    }
    if ($case.ContainsKey('File')) {
        $target = Join-Path $casePath $case.File
        $content = Get-Content -LiteralPath $target -Raw -Encoding UTF8
        if ($case.ContainsKey('Remove')) {
            if (-not $content.Contains($case.Remove)) {
                throw "Missing mutation target for $($case.Name)"
            }
            $content = $content.Replace($case.Remove, '')
        } else {
            $content += "`n$($case.Append)`n"
        }
        Set-Content -LiteralPath $target -Value $content -Encoding UTF8
    }
    $stdout = Join-Path $casePath 'check.log'
    $stderr = Join-Path $casePath 'check.err'
    $process = Start-Process -FilePath $pwsh -ArgumentList @(
        '-NoProfile', '-File', ('"' + $verifier + '"'),
        '-ProjectRoot', ('"' + $casePath + '"')
    ) -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    $summary = Get-Content -LiteralPath $stdout -Encoding UTF8 | Select-Object -Last 1
    $errors = (Get-Item -LiteralPath $stderr).Length
    if ($process.ExitCode -ne $case.ExpectedExit -or $errors -ne 0 -or $summary -notmatch '^HANDOFF_DOC_CHECKS=\d+ FAILURES=\d+$') {
        $failed++
    }
    "$($case.Name) exit=$($process.ExitCode) expected=$($case.ExpectedExit) stderr_bytes=$errors $summary"
}

"NOISE_RECIPE_DOC_CASES=$($cases.Count) FAILED=$failed"
if ($failed -gt 0) { exit 1 }
exit 0
