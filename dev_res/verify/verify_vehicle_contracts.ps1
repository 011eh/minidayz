$ErrorActionPreference = 'Stop'
$repositoryPath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$cases = [System.IO.File]::ReadAllText((Join-Path $repositoryPath 'dev_res/verify/gameplay_vehicle.gd'))
$documentation = [System.IO.File]::ReadAllText((Join-Path $repositoryPath 'todo/docs/可驾驶载具.md'))
$vehicleSource = [System.IO.File]::ReadAllText((Join-Path $repositoryPath 'vehicle/drivable_vehicle.gd'))
$snapshotSource = [System.IO.File]::ReadAllText((Join-Path $repositoryPath 'dev_res/verify/vehicle_snapshot_runner.gd'))
$errorsFound = 0
$checks = 0

foreach ($phrase in @('original longitudinal road offsets', 'independent original action duration',
        'independent original gain and capacity', 'restored completion applies original amount')) {
    $checks++
    if ($cases.Contains($phrase)) {
        $errorsFound++
        Write-Output 'FAIL vehicle assertions must use feature descriptions'
    }
}

$checks++
if ($vehicleSource -notmatch 'signal impact_occurred\(position: Vector2, target: Node\)' -or
        $documentation -notmatch '`impact_occurred\(position,\s*target\)`' -or
        $documentation -match 'obstacle\s*=\s*true') {
    $errorsFound++
    Write-Output 'FAIL impact notification documentation must describe its two arguments'
}

foreach ($expectation in @('health_before - 15.0', 'before + 50.0')) {
    $checks++
    if (-not $snapshotSource.Contains($expectation)) {
        $errorsFound++
        Write-Output 'FAIL screenshot damage and fuel expectations must use independent amounts'
    }
}

foreach ($dependentEnumeration in @('var project_ids := \[WaterPump\.PROJECT_',
        'for project_id in RawFoodProvider\.COOKED_ITEMS', 'for source in PlantController\.CROPS',
        'for entry in catalog\.entries')) {
    $checks++
    if ($cases -match $dependentEnumeration) {
        $errorsFound++
        Write-Output 'FAIL world action coverage must enumerate independent source lists'
    }
}

$checks++
if ($cases -match 'resolve_action\(\{"kind": kind\}\)') {
    $errorsFound++
    Write-Output 'FAIL saved action checks must use complete records with valid outside restoration'
}

Write-Output "VEHICLE_CONTRACTS checks=$checks errors=$errorsFound"
exit ([int]($errorsFound -gt 0))
