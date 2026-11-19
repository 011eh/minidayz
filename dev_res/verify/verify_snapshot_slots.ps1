param(
    [string]$GodotPath = 'D:\dev\godot\Godot_v4.7-stable_win64.exe',
    [string]$OutDir = 'dev_res/verify/out/snapshot_slots',
    [ValidateSet('core', 'loot', 'creature', 'events', 'scenes')]
    [string[]]$Tools = @('core', 'loot', 'creature', 'events', 'scenes'),
    [ValidateSet('existing', 'absent')]
    [string[]]$Scenarios = @('existing', 'absent')
)

$ErrorActionPreference = 'Stop'
$snapshotRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$snapshotOutput = if ([IO.Path]::IsPathRooted($OutDir)) { [IO.Path]::GetFullPath($OutDir) } else { [IO.Path]::GetFullPath((Join-Path $snapshotRoot $OutDir)) }
$allowedOutput = [IO.Path]::GetFullPath((Join-Path $snapshotRoot 'dev_res/verify/out')) + [IO.Path]::DirectorySeparatorChar
if (-not $snapshotOutput.StartsWith($allowedOutput, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Snapshot slot output must stay inside dev_res/verify/out.'
}
[void][IO.Directory]::CreateDirectory($snapshotOutput)
$projectText = [IO.File]::ReadAllText((Join-Path $snapshotRoot 'project.godot'))
if ($projectText -match '(?m)^config/use_custom_user_dir=true\s*$') {
    throw 'Snapshot slot verification needs the configured custom user directory.'
}
$nameMatch = [regex]::Match($projectText, '(?m)^config/name="([^"]+)"\s*$')
if (-not $nameMatch.Success) { throw 'Project name is missing.' }
$userSuffix = 'Godot/app_userdata/' + $nameMatch.Groups[1].Value
$realDefault = Join-Path ([Environment]::GetFolderPath('ApplicationData')) ($userSuffix + '/save_slot_0.json')
$utf8 = New-Object Text.UTF8Encoding($false)
$probeScript = Join-Path $snapshotOutput 'user_data_path.gd'
[IO.File]::WriteAllText($probeScript, @'
extends SceneTree
func _initialize() -> void:
    print("SNAPSHOT_USER_DIR=" + ProjectSettings.globalize_path("user://"))
    quit()
'@, $utf8)
$snapshotChecks = @()
$snapshotErrors = 0
$runIdentity = [Guid]::NewGuid().ToString('N')
$temporarySlot = 17008

function Get-SlotState([string]$Path) {
    $exists = [IO.File]::Exists($Path)
    return @{
        path = $Path; exists = $exists
        bytes_base64 = $(if ($exists) { [Convert]::ToBase64String([IO.File]::ReadAllBytes($Path)) } else { $null })
        utc_ticks = $(if ($exists) { ([IO.FileInfo]::new($Path)).LastWriteTimeUtc.Ticks.ToString() } else { $null })
    }
}

function Compare-SlotState($Before, $After) {
    return @{
        exists_unchanged = $Before.exists -eq $After.exists
        bytes_unchanged = $Before.bytes_base64 -ceq $After.bytes_base64
        utc_ticks_unchanged = $Before.utc_ticks -ceq $After.utc_ticks
    }
}

foreach ($tool in $Tools) {
    foreach ($scenario in $Scenarios) {
        $caseName = $tool + '-' + $scenario
        $prefix = Join-Path $snapshotOutput $caseName
        $appData = Join-Path $snapshotOutput ('appdata-' + $runIdentity + '-' + $caseName)
        $userDirectory = Join-Path $appData $userSuffix
        [void][IO.Directory]::CreateDirectory($userDirectory)
        $fixture = Join-Path $userDirectory 'save_slot_0.json'
        if ($scenario -eq 'existing') {
            [IO.File]::WriteAllText($fixture, '{"snapshot_slot_sentinel":"player default slot"}', $utf8)
            [IO.File]::SetLastWriteTimeUtc($fixture, [DateTime]::Parse('2024-01-02T03:04:05.1234567Z').ToUniversalTime())
        }
        $before = Get-SlotState $fixture
        $realBefore = Get-SlotState $realDefault
        $environmentBefore = [Environment]::GetEnvironmentVariable('APPDATA', 'Process')
        try {
            [Environment]::SetEnvironmentVariable('APPDATA', $appData, 'Process')
            $pathProbe = Start-Process -FilePath $GodotPath -ArgumentList @('--headless', '--path', '.', '-s', ('"' + $probeScript + '"')) -WorkingDirectory $snapshotRoot -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput ($prefix + '.path.stdout.log') -RedirectStandardError ($prefix + '.path.stderr.log')
            $pathOutput = [IO.File]::ReadAllText($prefix + '.path.stdout.log')
            $pathMatch = [regex]::Match($pathOutput, '(?m)^SNAPSHOT_USER_DIR=(.+)\r?$')
            if ($pathProbe.ExitCode -ne 0 -or -not $pathMatch.Success -or [IO.Path]::GetFullPath($pathMatch.Groups[1].Value.Trim()).TrimEnd('\', '/') -ne [IO.Path]::GetFullPath($userDirectory).TrimEnd('\', '/')) {
                throw 'Godot user directory is not isolated; snapshot was not started.'
            }
            $arguments = @('--path', '.', '-s', ('res://dev_res/verify/snapshot_' + $tool + '.gd'))
            if ($tool -eq 'creature') { $arguments += @('--', '--shots-only') }
            if ($tool -eq 'scenes') { $arguments = @('--headless', '--path', '.', '-s', 'res://dev_res/verify/verify_scenes.gd', '--', 'res://world.tscn') }
            $process = Start-Process -FilePath $GodotPath -ArgumentList $arguments -WorkingDirectory $snapshotRoot -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput ($prefix + '.stdout.log') -RedirectStandardError ($prefix + '.stderr.log')
        } finally {
            [Environment]::SetEnvironmentVariable('APPDATA', $environmentBefore, 'Process')
        }
        [IO.File]::WriteAllText(($prefix + '.exit'), [string]$process.ExitCode, $utf8)
        $after = Get-SlotState $fixture
        $comparison = Compare-SlotState $before $after
        $realAfter = Get-SlotState $realDefault
        $realComparison = Compare-SlotState $realBefore $realAfter
        $temporaryClean = -not [IO.File]::Exists((Join-Path $userDirectory ('save_slot_' + $temporarySlot + '.json'))) -and -not [IO.File]::Exists((Join-Path $userDirectory ('save_slot_' + $temporarySlot + '.json.tmp')))
        $stdout = [IO.File]::ReadAllText($prefix + '.stdout.log')
        $stderr = [IO.File]::ReadAllText($prefix + '.stderr.log')
        # Slot protection is judged independently; the tool's own screenshot assertions keep their exit code in tool_exit.
        $passed = $stdout -match '(?m)^(SNAPSHOTS=2 Y_SORT_PAIRS=3|LOOT_SNAPSHOTS=1|CREATURE_SURVEY|EVENT_CAPTURES=8|SCENES=1) ERRORS=\d+\r?$' -and $stderr.Length -eq 0 -and $temporaryClean
        foreach ($state in @($comparison, $realComparison)) {
            $passed = $passed -and $state.exists_unchanged -and $state.bytes_unchanged -and $state.utc_ticks_unchanged
        }
        $entry = @{ name = $caseName; child_exit = $process.ExitCode; passed = [bool]$passed; before = $before; after = $after; comparison = $comparison; real_before = $realBefore; real_after = $realAfter; real_comparison = $realComparison; temporary_clean = $temporaryClean; log_prefix = $prefix }
        $snapshotChecks += $entry
        $snapshotErrors += [int](-not $entry.passed)
        Write-Output ('SNAPSHOT_SLOT case={0} exists_unchanged={1} bytes_unchanged={2} utc_ticks_unchanged={3} temporary_clean={4} tool_exit={5} SLOT_RESULT={6}' -f $caseName, $comparison.exists_unchanged, $comparison.bytes_unchanged, $comparison.utc_ticks_unchanged, $temporaryClean, $process.ExitCode, $(if ($passed) { 'PASS' } else { 'FAIL' }))
        $snapshotChecks | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $snapshotOutput 'slot_checks.json') -Encoding UTF8
    }
}
$toolExitFailures = @($snapshotChecks | Where-Object { $_.child_exit -ne 0 }).Count
Write-Output ('SNAPSHOT_SLOT_CHECKS={0} ERRORS={1} TOOL_EXIT_FAILURES={2}' -f $snapshotChecks.Count, $snapshotErrors, $toolExitFailures)
exit ([int]($snapshotErrors -gt 0 -or $toolExitFailures -gt 0))
