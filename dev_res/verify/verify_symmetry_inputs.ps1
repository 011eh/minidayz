param(
    [string]$GodotPath = 'D:\dev\godot\Godot_v4.7-stable_win64.exe',
    [ValidateRange(1, 60)]
    [int]$TimeoutSeconds = 30
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$projectRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$outputDirectory = Join-Path $PSScriptRoot 'out/symmetry_inputs'
$null = New-Item -ItemType Directory -Path $outputDirectory -Force

@'
[gd_resource type="PackedScene" format=3]

[resource]
'@ | Set-Content -LiteralPath (Join-Path $outputDirectory 'empty.tres') -Encoding UTF8

@'
[gd_resource type="Resource" format=3]

[resource]
'@ | Set-Content -LiteralPath (Join-Path $outputDirectory 'non_scene.tres') -Encoding UTF8

$cases = @(
    @{
        Name = 'village'
        UserArguments = @('--template', 'res://environment/location_template/village/village_17.tscn')
        ExpectedExitCode = 0
        ExpectedText = 'TEMPLATE=res://environment/location_template/village/village_17.tscn'
    },
    @{
        Name = 'city'
        UserArguments = @('--template', 'res://environment/location_template/city/city_21.tscn')
        ExpectedExitCode = 0
        ExpectedText = 'TEMPLATE=res://environment/location_template/city/city_21.tscn'
    },
    @{
        Name = 'missing_template'
        UserArguments = @()
        ExpectedExitCode = 1
        ExpectedText = 'ERROR 必须指定 --template <res 路径>。'
    },
    @{
        Name = 'missing_template_value'
        UserArguments = @('--template')
        ExpectedExitCode = 1
        ExpectedText = 'ERROR 参数缺少值：--template'
    },
    @{
        Name = 'non_scene'
        UserArguments = @('--template', 'res://dev_res/verify/out/symmetry_inputs/non_scene.tres')
        ExpectedExitCode = 1
        ExpectedText = 'ERROR 无法加载模板：'
    },
    @{
        Name = 'empty_scene'
        UserArguments = @('--template', 'res://dev_res/verify/out/symmetry_inputs/empty.tres')
        ExpectedExitCode = 1
        ExpectedText = 'ERROR 模板场景没有可实例化的节点：'
    },
    @{
        Name = 'non_template'
        UserArguments = @('--template', 'res://environment/objects/obstacle.tscn')
        ExpectedExitCode = 1
        ExpectedText = 'ERROR 模板必须是带 Slots 的 LocationTemplate：'
    }
)

$errors = 0
$results = @()
foreach ($case in $cases) {
    $stdoutPath = Join-Path $outputDirectory "$($case.Name).stdout.log"
    $stderrPath = Join-Path $outputDirectory "$($case.Name).stderr.log"
    $godotArguments = @('--headless', '--path', '.', '-s', 'res://dev_res/verify/verify_symmetry.gd', '--') + $case.UserArguments
    $caseProcess = Start-Process -FilePath $GodotPath -ArgumentList $godotArguments -WorkingDirectory $projectRoot -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
    try {
        # Cache the handle before waiting so Windows PowerShell retains the exit code.
        $null = $caseProcess.Handle
        $timedOut = -not $caseProcess.WaitForExit($TimeoutSeconds * 1000)
        if ($timedOut) {
            $caseProcess.Kill()
        }
        $caseProcess.WaitForExit()
        $exitCode = $caseProcess.ExitCode
    }
    finally {
        $caseProcess.Dispose()
    }
    $stdout = [System.IO.File]::ReadAllText($stdoutPath)
    $stderrBytes = (Get-Item -LiteralPath $stderrPath).Length
    $passed = -not $timedOut -and $exitCode -eq $case.ExpectedExitCode -and $stderrBytes -eq 0 -and $stdout.Contains($case.ExpectedText)
    if (-not $passed) {
        $errors += 1
    }
    $results += [pscustomobject]@{
        Case = $case.Name
        ExitCode = $exitCode
        ExpectedExitCode = $case.ExpectedExitCode
        TimedOut = $timedOut
        StderrBytes = $stderrBytes
        Passed = $passed
    }
    Write-Output "CASE=$($case.Name) EXIT_CODE=$exitCode EXPECTED=$($case.ExpectedExitCode) TIMED_OUT=$timedOut STDERR_BYTES=$stderrBytes"
}

$results | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $outputDirectory 'results.json') -Encoding UTF8
Write-Output "SYMMETRY_INPUT_CASES=$($cases.Count) ERRORS=$errors"
if ($errors -gt 0) {
    exit 1
}
exit 0
