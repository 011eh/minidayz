param(
    [string]$ProjectPath = (Join-Path $PSScriptRoot '../..'),
    [string]$GodotPath = 'D:\dev\godot\Godot_v4.7-stable_win64.exe',
    [string]$OutDir = 'dev_res/verify/out/save_contracts',
    [string]$DocumentsRoot = ''
)

$ErrorActionPreference = 'Stop'
$contractRoot = [IO.Path]::GetFullPath($ProjectPath)
$contractOutput = if ([IO.Path]::IsPathRooted($OutDir)) { [IO.Path]::GetFullPath($OutDir) } else { [IO.Path]::GetFullPath((Join-Path $contractRoot $OutDir)) }
$allowedOutput = [IO.Path]::GetFullPath((Join-Path $contractRoot 'dev_res/verify/out')) + [IO.Path]::DirectorySeparatorChar
if (-not $contractOutput.StartsWith($allowedOutput, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Contract output must stay inside dev_res/verify/out.'
}
$documentRoot = if (-not $DocumentsRoot) { $contractRoot } elseif ([IO.Path]::IsPathRooted($DocumentsRoot)) { [IO.Path]::GetFullPath($DocumentsRoot) } else { [IO.Path]::GetFullPath((Join-Path $contractRoot $DocumentsRoot)) }
[void][IO.Directory]::CreateDirectory($contractOutput)
$script:contractChecks = 0
$script:contractErrors = 0
$script:documents = @{}
$catalog = @{}
$catalogResults = @{}

function Test-Contract([bool]$Condition, [string]$Name) {
    $script:contractChecks++
    if (-not $Condition) {
        $script:contractErrors++
        [Console]::WriteLine('FAIL ' + $Name)
    }
}

function Get-Document([string]$RelativePath) {
    if (-not $script:documents.ContainsKey($RelativePath)) {
        $path = Join-Path $documentRoot $RelativePath
        Test-Contract ([IO.File]::Exists($path)) ('document exists: ' + $RelativePath)
        $script:documents[$RelativePath] = if ([IO.File]::Exists($path)) {
            [IO.File]::ReadAllText($path).Replace([string][char]96, '')
        } else { '' }
    }
    return $script:documents[$RelativePath]
}

function Test-Document([string]$RelativePath, [string]$Pattern, [bool]$Expected, [string]$Name) {
    $text = Get-Document $RelativePath
    Test-Contract ([regex]::IsMatch($text, $Pattern) -eq $Expected) ($Name + ': ' + $RelativePath)
}

foreach ($group in 'save', 'modes') {
    $prefix = Join-Path $contractOutput ('catalog-' + $group)
    $quotedRoot = '"' + $contractRoot + '"'
    $process = Start-Process -FilePath $GodotPath -ArgumentList @(
        '--headless', '--path', $quotedRoot, '-s', 'res://dev_res/verify/verify_gameplay.gd',
        '--', '--only', $group, '--list'
    ) -WorkingDirectory $contractRoot -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput ($prefix + '.stdout.log') -RedirectStandardError ($prefix + '.stderr.log')
    $stdout = [IO.File]::ReadAllText($prefix + '.stdout.log')
    $stderr = [IO.File]::ReadAllText($prefix + '.stderr.log')
    $names = @([regex]::Matches($stdout, '(?m)^REGISTERED_CASE=([^\r\n]+)') | ForEach-Object { $_.Groups[1].Value })
    $summary = [regex]::Match($stdout, '(?m)^CASES=(\d+) FAILED=0\s*$')
    Test-Contract ($process.ExitCode -eq 0 -and $stderr.Length -eq 0 -and $summary.Success -and $names.Count -gt 0) ('registered case catalog: ' + $group)
    Test-Contract ($summary.Success -and [int]$summary.Groups[1].Value -eq $names.Count -and @($names | Select-Object -Unique).Count -eq $names.Count) ('registered case catalog is complete and unique: ' + $group)
    $catalog[$group] = $names
    $catalogResults[$group] = @{ exit = $process.ExitCode; cases = $names.Count; stderr_bytes = ([IO.FileInfo]::new($prefix + '.stderr.log')).Length; names = $names }
    Write-Output ('SAVE_DOC_CATALOG group={0} cases={1} exit={2}' -f $group, $names.Count, $process.ExitCode)
}
[IO.File]::WriteAllText((Join-Path $contractOutput 'catalog.json'), ($catalogResults | ConvertTo-Json -Depth 8), (New-Object Text.UTF8Encoding($false)))

$flowDoc = 'todo/docs/存档与游戏流程.md'
$itemDoc = 'todo/docs/物品.md'
$listDoc = 'save/存档清单.md'
$designDoc = 'todo/12-存档与游戏模式.md'
$interfaceDoc = 'todo/00a-系统接口契约.md'
$obsolete = @{
    $flowDoc = 'node_for[^\r\n]*只返回[^\r\n]*PLAYER来源'
    $itemDoc = 'SERVICE物不进记录'
    $listDoc = 'SERVICE来源不保存，因此[^\r\n]*拒绝快照'
    $designDoc = 'SERVICE地面物重刷，不保存'
    $interfaceDoc = '生物和SERVICE地面物不保存'
}
foreach ($path in $flowDoc, $itemDoc, $listDoc, $designDoc, $interfaceDoc) {
    Test-Document $path 'action_items[^\r\n]*SERVICE|SERVICE[^\r\n]*action_items' $true 'necessary service action material record'
    Test-Document $path $obsolete[$path] $false 'obsolete unconditional service exclusion'
}
foreach ($path in $flowDoc, $itemDoc, $listDoc) {
    Test-Document $path 'node_for[^\r\n]*(捕获|恢复)[^\r\n]*PLAYER[^\r\n]*SERVICE[^\r\n]*source' $true 'identity lookup includes required service materials and explicit source query'
}

Test-Document $interfaceDoc '(?m)^\|\s*6\s*\|[^\r\n]*已完成（SaveSystem 槽聚合与恢复；生物不存，见 §6）' $true 'save aggregate overview is complete'
foreach ($path in $flowDoc, $interfaceDoc) {
    Test-Document $path 'deferred_start=true[^\r\n]*world_prepared[^\r\n]*Player.from_dict[^\r\n]*finish_start[^\r\n]*world_ready' $true 'deferred world switch restores the player before the first save'
}
Test-Document $flowDoc 'tree_exiting[^\r\n]*world_changed\(null\)' $true 'outgoing world is unbound when it exits the tree'
foreach ($path in 'todo/docs/校验与工具.md', 'dev_res/verify/README.md') {
    Test-Document $path '17008[^\r\n]*active_slot[^\r\n]*_finalize' $true 'snapshot tools isolate and clean their dedicated slot'
    Test-Document $path 'verify_snapshot_slots\.ps1[^\r\n]*LastWriteTimeUtc\.Ticks' $true 'independent snapshot slot verification preserves full modification time'
}

$subsets = @{
    casual = 'modes'; menu_ = 'modes'; character_ = 'modes'; spawn_mode = 'modes'; radiation = 'modes'
    stats_ = 'save'; work = 'save'; json_ = 'save'; json_nested_integer = 'save'
}
$subsetCounts = @{}
foreach ($name in $subsets.Keys) {
    $subsetCounts[$name] = @($catalog[$subsets[$name]] | Where-Object { $_.Contains($name) }).Count
}
Write-Output ('SAVE_DOC_SUBSETS ' + (($subsetCounts.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, $subsetCounts[$_] }) -join ' '))

function Test-DeclaredCount([string]$RelativePath, [int]$LineNumber, [string]$Line, [string]$Pattern, [int]$Expected, [string]$Scope) {
    $mentions = [regex]::Matches($Line, $Pattern)
    foreach ($mention in $mentions) {
        $declared = [int]$mention.Groups['declared'].Value
        Test-Contract ($declared -eq $Expected) ('case count: {0}:{1} scope={2} declared={3} expected={4}' -f $RelativePath, $LineNumber, $Scope, $declared, $Expected)
    }
    return $mentions.Count
}

$countDocs = @($flowDoc, 'todo/docs/README.md', 'todo/docs/校验与工具.md', 'dev_res/verify/README.md')
foreach ($path in $countDocs) {
    $saveMentions = 0
    $modeMentions = 0
    $lineNumber = 0
    foreach ($line in ((Get-Document $path) -split '\r?\n')) {
        $lineNumber++
        $savePattern = '(?:save\s*组\s*(?:当前|共)?\s*|--only save\s*[,，]?\s*(?:当前|共)\s*)(?<declared>\d+)\s*例|--only save\s*\|\s*CASES=(?<declared>\d+)'
        $saveMentions += Test-DeclaredCount $path $lineNumber $line $savePattern $catalog.save.Count 'save'
        if ($line.Contains('modes')) {
            $modePattern = '(?:(?:完整\s*)?modes\s*(?:组\s*)?(?:当前|共)?\s*|--only modes\s*[,，]?\s*当前\s*|完整组\s*)(?<declared>\d+)\s*例'
            $modeMentions += Test-DeclaredCount $path $lineNumber $line $modePattern $catalog.modes.Count 'modes'
        }
        foreach ($name in $subsets.Keys) {
            $pattern = '--case\s+' + [regex]::Escape($name) + '\s*[,，]?\s*(?:当前|共|覆盖)?\s*(?<declared>\d+)\s*(?:例|项)'
            [void](Test-DeclaredCount $path $lineNumber $line $pattern $subsetCounts[$name] $name)
        }
        if ($line.Contains('--case casual') -or $line.TrimStart().StartsWith('休闲')) {
            [void](Test-DeclaredCount $path $lineNumber $line '(?:当前|接口及|验收共|专项共)\s*(?<declared>\d+)\s*(?:项专项|例)' $subsetCounts.casual 'casual')
        }
    }
    Test-Contract ($saveMentions -gt 0 -and $modeMentions -gt 0) ('save and modes summary counts are documented: ' + $path)
    Write-Output ('SAVE_DOC_COUNTS file={0} save_mentions={1} modes_mentions={2}' -f $path, $saveMentions, $modeMentions)
}

$workDoc = 'todo/docs/建造部署与种植.md'
$workMentions = 0
$lineNumber = 0
foreach ($line in ((Get-Document $workDoc) -split '\r?\n')) {
    $lineNumber++
    $workPattern = '--only\s+save\s+--case\s+work\s*[,，]?\s*(?:当前|共|覆盖)?\s*(?<declared>\d+)\s*(?:例|项)'
    $workMentions += Test-DeclaredCount $workDoc $lineNumber $line $workPattern $subsetCounts.work 'work'
}
Test-Contract ($workMentions -gt 0) ('saved work count is documented: ' + $workDoc)
Write-Output ('SAVE_DOC_COUNTS file={0} work_mentions={1} work_cases={2}' -f $workDoc, $workMentions, $subsetCounts.work)

Write-Output ('SAVE_DOC_CONTRACTS checks={0} errors={1}' -f $script:contractChecks, $script:contractErrors)
exit $(if ($script:contractErrors -gt 0) { 1 } else { 0 })
