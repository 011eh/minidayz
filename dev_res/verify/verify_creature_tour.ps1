param(
    [string]$SourcePath = 'dev_res/verify/snapshot_creature.gd',
    [string]$OutDir = 'dev_res/verify/out/creature_tour_contract'
)

$ErrorActionPreference = 'Stop'
$projectPath = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$sourceFile = if ([IO.Path]::IsPathRooted($SourcePath)) { [IO.Path]::GetFullPath($SourcePath) } else { [IO.Path]::GetFullPath((Join-Path $projectPath $SourcePath)) }
$outputPath = if ([IO.Path]::IsPathRooted($OutDir)) { [IO.Path]::GetFullPath($OutDir) } else { [IO.Path]::GetFullPath((Join-Path $projectPath $OutDir)) }
New-Item -ItemType Directory -Path $outputPath -Force | Out-Null
$source = Get-Content -Raw -LiteralPath $sourceFile -Encoding utf8

# Execute the survey's assertion block with controlled counters and samples.
$checkPattern = '(?m)^\tvar checks_during_tour:[^\r\n]*\r?\n(?<checks>(?:\t_check\([^\r\n]*\)\r?\n)+)\tvar tour :='
$checkMatch = [regex]::Match($source, $checkPattern)
if (-not $checkMatch.Success) {
    throw 'Creature tour assertions could not be located.'
}
$checks = ($checkMatch.Groups['checks'].Value.TrimEnd() -split '\r?\n' |
    ForEach-Object { "`t$_" }) -join "`n"
$waitMatch = [regex]::Match($source,
    '(?m)^\t{3}while (?<condition>Time\.get_ticks_usec\(\) - hop_started[^\r\n]+):\r?\n(?<timeout>\t{4}if Time\.get_ticks_usec\(\) - hop_started >= TOUR_HOP_TIMEOUT_USEC:\r?\n\t{5}break\r?\n)?')
if (-not $waitMatch.Success) {
    throw 'Creature tour wait loop could not be located.'
}
$constants = [regex]::Matches($source, '(?m)^const TOUR_HOP(?:_TIMEOUT)?_USEC := [\d_]+') |
    ForEach-Object { $_.Value }
$waitCondition = $waitMatch.Groups['condition'].Value.Replace(
    'Time.get_ticks_usec() - hop_started', 'elapsed_usec').Replace(
    'spawner.metrics().checks', 'observed_checks')
$timeout = $waitMatch.Groups['timeout'].Value.Replace(
    'Time.get_ticks_usec() - hop_started', 'elapsed_usec').Replace("`t`t`t`t", "`t`t")

$probe = @'
extends SceneTree

__TOUR_CONSTANTS__

var _errors := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var cases := [
		{"name": "empty_tour_plan", "planned": 0, "hops": 0, "checks": 0,
			"tour": [], "peak": [], "visible": [], "expected_errors": 5},
		{"name": "invalid_tour_destinations", "planned": 1, "hops": 0, "checks": 0,
			"tour": [], "peak": [], "visible": [], "expected_errors": 4},
		{"name": "empty_tour_frames", "planned": 1, "hops": 1, "checks": 1,
			"tour": [], "peak": [], "visible": [], "expected_errors": 3},
		{"name": "empty_alive_peak_frames", "planned": 1, "hops": 1, "checks": 1,
			"tour": [1.0], "peak": [], "visible": [1.0], "expected_errors": 1},
		{"name": "empty_visible_peak_frames", "planned": 1, "hops": 1, "checks": 1,
			"tour": [1.0], "peak": [1.0], "visible": [], "expected_errors": 1},
		{"name": "missing_tour_refresh_checks", "planned": 1, "hops": 1, "checks": 0,
			"tour": [1.0], "peak": [1.0], "visible": [1.0], "expected_errors": 1},
		{"name": "populated_tour", "planned": 1, "hops": 1, "checks": 1,
			"tour": [1.0], "peak": [1.0], "visible": [1.0], "expected_errors": 0}
	]
	var failed := 0
	for entry in cases:
		_errors = 0
		var planned_hops: int = entry.planned
		var hops: int = entry.hops
		var hops_with_checks: int = entry.checks
		var tour_frames: Array = entry.tour
		var peak_frames: Array = entry.peak
		var visible_peak_frames: Array = entry.visible
__TOUR_CHECKS__
		print("TOUR_CASE %s actual_errors=%d expected_errors=%d" % [
			entry.name, _errors, entry.expected_errors])
		if _errors != entry.expected_errors:
			failed += 1
	var waits := [
		{"name": "refresh_before_minimum_wall_time", "poll_at": 100_000, "elapsed": 1_100_000, "checks": 1},
		{"name": "refresh_after_minimum_wall_time", "poll_at": 2_000_000, "elapsed": 2_000_000, "checks": 1},
		{"name": "refresh_never_arrives", "poll_at": -1, "elapsed": 10_000_000, "checks": 0}
	]
	for entry in waits:
		var result := _simulate_hop(entry.poll_at)
		var passed: bool = result.elapsed_usec == entry.elapsed and result.checks == entry.checks
		print("TOUR_WAIT %s elapsed_usec=%d checks=%d passed=%s" % [
			entry.name, result.elapsed_usec, result.checks, passed])
		if not passed:
			failed += 1
	print("TOUR_CONTRACT CASES=%d FAILED=%d" % [cases.size() + waits.size(), failed])
	quit(1 if failed > 0 else 0)

func _simulate_hop(poll_at: int) -> Dictionary:
	var elapsed_usec := 0
	var observed_checks := 0
	var previous_checks := 0
	while __TOUR_WAIT_CONDITION__:
__TOUR_TIMEOUT__
		elapsed_usec += 100_000
		if poll_at >= 0 and elapsed_usec >= poll_at:
			observed_checks = 1
		if elapsed_usec > 20_000_000:
			break
	return {"elapsed_usec": elapsed_usec, "checks": observed_checks}

func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		print("FAIL " + message)
'@
$probe = $probe.Replace('__TOUR_CHECKS__', $checks)
$probe = $probe.Replace('__TOUR_CONSTANTS__', ($constants -join "`n"))
$probe = $probe.Replace('__TOUR_WAIT_CONDITION__', $waitCondition)
$probe = $probe.Replace('__TOUR_TIMEOUT__', $timeout.TrimEnd())
$probePath = Join-Path $outputPath 'creature_tour_contract.gd'
Set-Content -LiteralPath $probePath -Value $probe -Encoding utf8
$stdoutPath = Join-Path $outputPath 'contract.log'
$stderrPath = Join-Path $outputPath 'contract.err'
$process = Start-Process -FilePath 'D:\dev\godot\Godot_v4.7-stable_win64.exe' `
    -ArgumentList @('--headless', '--path', ('"' + $projectPath + '"'),
        '-s', ('"' + $probePath + '"')) `
    -WorkingDirectory $projectPath -Wait -PassThru -WindowStyle Hidden `
    -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
Get-Content -LiteralPath $stdoutPath -Encoding utf8
$stderrBytes = (Get-Item -LiteralPath $stderrPath).Length
Write-Output "TOUR_CONTRACT_EXIT=$($process.ExitCode) STDERR_BYTES=$stderrBytes"
if ($process.ExitCode -ne 0) {
    exit $process.ExitCode
}
if ($stderrBytes -gt 0) {
    Get-Content -LiteralPath $stderrPath -Encoding utf8
    exit 1
}
exit 0
