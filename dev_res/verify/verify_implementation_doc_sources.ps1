param(
    [string]$ProjectPath = (Join-Path $PSScriptRoot '../..'),
    [string]$VerifierPath = (Join-Path $PSScriptRoot 'verify_player_contract_docs.ps1'),
    [string]$OutDir = (Join-Path $PSScriptRoot 'out/implementation_doc_sources')
)

$ErrorActionPreference = 'Stop'
$repoPath = [System.IO.Path]::GetFullPath($ProjectPath)
$verifier = (Resolve-Path -LiteralPath $VerifierPath).Path
$outputPath = [System.IO.Path]::GetFullPath($OutDir)
$fixturePath = Join-Path $outputPath ('fixture-' + [guid]::NewGuid().ToString('N'))
$shellPath = (Get-Process -Id $PID).Path
$failures = 0
$cases = 0

foreach ($relativeDir in 'todo', 'todo/docs', 'todo/整项目规划', 'dev_res/verify') {
    $destination = Join-Path $fixturePath $relativeDir
    New-Item -ItemType Directory -Force -Path $destination | Out-Null
    Copy-Item -Path (Join-Path $repoPath "$relativeDir/*.md") -Destination $destination
}

$worldDoc = 'todo/docs/主场景与基础设施.md'
$creatureDoc = 'todo/docs/生物.md'
$unrelatedDoc = 'todo/docs/库存与界面.md'
$casesToRun = @(
    @{ Name = 'current_documents'; Path = $worldDoc; Text = ''; Reject = $false },
    @{ Name = 'damage_api_source'; Path = $worldDoc; Text = '依据 `godot_docs/classes/class_refcounted.md:11`。'; Reject = $true },
    @{ Name = 'performance_api_sources'; Path = $creatureDoc; Text = 'API 依据 `godot_docs/classes/class_time.md:230`、`godot_docs/classes/class_os.md:773`。'; Reject = $true },
    @{ Name = 'other_module_source'; Path = $unrelatedDoc; Text = '依据 `godot_docs/classes/class_node.md:1`。'; Reject = $true },
    @{ Name = 'windows_source_path'; Path = $unrelatedDoc; Text = '依据 `godot_docs\classes\class_node.md:1`。'; Reject = $true },
    @{ Name = 'uppercase_source_path'; Path = $unrelatedDoc; Text = '依据 `GODOT_DOCS/CLASSES/CLASS_NODE.MD:1`。'; Reject = $true },
    @{ Name = 'bare_api_document'; Path = $unrelatedDoc; Text = '依据 `class_refcounted.md:13`。'; Reject = $true },
    @{ Name = 'online_api_document'; Path = $unrelatedDoc; Text = '依据 https://docs.godotengine.org/en/stable/classes/class_refcounted.html 。'; Reject = $true },
    @{ Name = 'progress_document_exemption'; Path = 'todo/docs/进度.md'; Text = '依据 `godot_docs/classes/class_node.md:1`。'; Reject = $false },
    @{ Name = 'data_input_path'; Path = $unrelatedDoc; Text = '生成工具输入为 `origin/others/input.json`。'; Reject = $false }
)

foreach ($case in $casesToRun) {
    $cases++
    $documentPath = Join-Path $fixturePath $case.Path
    $original = [System.IO.File]::ReadAllBytes($documentPath)
    try {
        [System.IO.File]::AppendAllText($documentPath, "`n" + $case.Text + "`n")
        $logPath = Join-Path $outputPath ($case.Name + '.log')
        $errorPath = Join-Path $outputPath ($case.Name + '.err')
        $process = Start-Process -FilePath $shellPath -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $verifier + '"'),
            '-ProjectPath', ('"' + $fixturePath + '"')
        ) -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput $logPath -RedirectStandardError $errorPath
        $output = [System.IO.File]::ReadAllText($logPath)
        $expectedExit = 0
        $expectedSummary = 'PLAYER_DOC_CONTRACTS checks=\d+ errors=0'
        if ($case.Reject) {
            $expectedExit = 1
            $expectedSummary = 'PLAYER_DOC_CONTRACTS checks=\d+ errors=1'
        }
        $passed = $process.ExitCode -eq $expectedExit -and $output -match $expectedSummary -and
            (Get-Item -LiteralPath $errorPath).Length -eq 0
        if ($case.Reject) {
            $passed = $passed -and $output.Contains('FAIL implementation API source citation: ')
        }
        if (-not $passed) {
            $failures++
        }
        Write-Output ('CASE={0} exit={1} expected={2} passed={3}' -f $case.Name, $process.ExitCode, $expectedExit, $passed)
    } finally {
        [System.IO.File]::WriteAllBytes($documentPath, $original)
    }
}

Write-Output ('IMPLEMENTATION_DOC_SOURCES CASES={0} FAILED={1}' -f $cases, $failures)
exit $(if ($failures -gt 0) { 1 } else { 0 })
