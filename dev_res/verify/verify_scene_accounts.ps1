param(
    [string]$GodotPath = 'D:\dev\godot\Godot_v4.7-stable_win64.exe',
    [string]$OutDir = 'dev_res/verify/out/scene_accounts'
)

$ErrorActionPreference = 'Stop'
$sceneRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$sceneOutput = if ([IO.Path]::IsPathRooted($OutDir)) { [IO.Path]::GetFullPath($OutDir) } else { [IO.Path]::GetFullPath((Join-Path $sceneRoot $OutDir)) }
$allowedOutput = [IO.Path]::GetFullPath((Join-Path $sceneRoot 'dev_res/verify/out')) + [IO.Path]::DirectorySeparatorChar
if (-not $sceneOutput.StartsWith($allowedOutput, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Scene account output must stay inside dev_res/verify/out.'
}
[void][IO.Directory]::CreateDirectory($sceneOutput)
$projectText = [IO.File]::ReadAllText((Join-Path $sceneRoot 'project.godot'))
if ($projectText -match '(?m)^config/use_custom_user_dir=true\s*$') {
    throw 'Scene account verification needs the configured custom user directory.'
}
$nameMatch = [regex]::Match($projectText, '(?m)^config/name="([^"]+)"\s*$')
if (-not $nameMatch.Success) { throw 'Project name is missing.' }
$defaultAccount = Join-Path ([Environment]::GetFolderPath('ApplicationData')) ('Godot/app_userdata/' + $nameMatch.Groups[1].Value + '/profile.json')
$utf8 = New-Object Text.UTF8Encoding($false)
$sceneChecks = @()
$sceneErrors = 0

function Get-AccountState([string]$Path) {
    $exists = [IO.File]::Exists($Path)
    $bytes = if ($exists) { [Convert]::ToBase64String([IO.File]::ReadAllBytes($Path)) } else { $null }
    $ticks = if ($exists) { ([IO.FileInfo]::new($Path)).LastWriteTimeUtc.Ticks.ToString() } else { $null }
    return @{ path = $Path; exists = $exists; bytes_base64 = $bytes; utc_ticks = $ticks }
}

function Compare-AccountState($Before, $After) {
    return @{
        exists_unchanged = $Before.exists -eq $After.exists
        bytes_unchanged = $Before.bytes_base64 -ceq $After.bytes_base64
        utc_ticks_unchanged = $Before.utc_ticks -ceq $After.utc_ticks
    }
}

function Invoke-SceneCheck([string]$Name, [string]$Script, [string]$Fixture) {
    $prefix = Join-Path $sceneOutput $Name
    $defaultBefore = Get-AccountState $defaultAccount
    $fixtureBefore = if ($Fixture) { Get-AccountState $Fixture } else { $null }
    $environmentBefore = [Environment]::GetEnvironmentVariable('VERIFY_SCENE_ACCOUNT', 'Process')
    try {
        [Environment]::SetEnvironmentVariable('VERIFY_SCENE_ACCOUNT', $Fixture, 'Process')
        $arguments = @('--headless', '--path', '.', '-s', $Script, '--', '--group', 'main')
        $process = Start-Process -FilePath $GodotPath -ArgumentList $arguments -WorkingDirectory $sceneRoot -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput ($prefix + '.stdout.log') -RedirectStandardError ($prefix + '.stderr.log')
    } finally {
        [Environment]::SetEnvironmentVariable('VERIFY_SCENE_ACCOUNT', $environmentBefore, 'Process')
    }
    [IO.File]::WriteAllText(($prefix + '.exit'), [string]$process.ExitCode, $utf8)
    $defaultAfter = Get-AccountState $defaultAccount
    $defaultComparison = Compare-AccountState $defaultBefore $defaultAfter
    $fixtureAfter = if ($Fixture) { Get-AccountState $Fixture } else { $null }
    $fixtureComparison = if ($Fixture) { Compare-AccountState $fixtureBefore $fixtureAfter } else { $defaultComparison }
    $stdout = [IO.File]::ReadAllText($prefix + '.stdout.log')
    $stderr = [IO.File]::ReadAllText($prefix + '.stderr.log')
    $pathMatches = $true
    if ($Fixture) {
        $pathMatch = [regex]::Match($stdout, '(?m)^DEFAULT_ACCOUNT_PATH=(.+)\r?$')
        $pathMatches = $pathMatch.Success -and [IO.Path]::GetFullPath($pathMatch.Groups[1].Value.Trim()) -eq [IO.Path]::GetFullPath($defaultAccount)
    }
    $passed = $process.ExitCode -eq 0 -and $stdout -match '(?m)^SCENES=3 ERRORS=0\r?$' -and $stdout -notmatch '(?m)^ERROR ' -and $stderr -notmatch 'SCRIPT ERROR|(?m)^ERROR' -and $pathMatches
    foreach ($comparison in @($defaultComparison, $fixtureComparison)) {
        $passed = $passed -and $comparison.exists_unchanged -and $comparison.bytes_unchanged -and $comparison.utc_ticks_unchanged
    }
    $entry = @{ name = $Name; child_exit = $process.ExitCode; passed = [bool]$passed; path_matches = $pathMatches; default_before = $defaultBefore; default_after = $defaultAfter; default_comparison = $defaultComparison; fixture_before = $fixtureBefore; fixture_after = $fixtureAfter; fixture_comparison = $fixtureComparison; log_prefix = $prefix }
    Write-Output ('SCENE_ACCOUNT case={0} exists_unchanged={1} bytes_unchanged={2} utc_ticks_unchanged={3} default_unchanged={4} RESULT={5}' -f $Name, $fixtureComparison.exists_unchanged, $fixtureComparison.bytes_unchanged, $fixtureComparison.utc_ticks_unchanged, ($defaultComparison.exists_unchanged -and $defaultComparison.bytes_unchanged -and $defaultComparison.utc_ticks_unchanged), $(if ($passed) { 'PASS' } else { 'FAIL' }))
    return $entry
}

$existingFixture = Join-Path $sceneOutput 'existing_account.json'
$missingFixture = Join-Path $sceneOutput 'absent_account.json'
$accountVersion = 1
$boxerCharacterId = 6
$aikaCharacterId = 15
$fixtureRecord = @{ version = $accountVersion; unlocked = @($boxerCharacterId); preferred_character = $aikaCharacterId } | ConvertTo-Json -Depth 4
[IO.File]::WriteAllText($existingFixture, $fixtureRecord, $utf8)
[IO.File]::SetLastWriteTimeUtc($existingFixture, [DateTime]::Parse('2024-01-02T03:04:05.1234567Z').ToUniversalTime())
if ([IO.File]::Exists($missingFixture)) { Remove-Item -LiteralPath $missingFixture -Force }
foreach ($fixtureCase in @(@{ name = 'existing'; path = $existingFixture }, @{ name = 'absent'; path = $missingFixture })) {
    $result = Invoke-SceneCheck $fixtureCase.name 'res://dev_res/verify/verify_scene_accounts.gd' $fixtureCase.path
    $entry = $result[-1]
    $result | Select-Object -SkipLast 1 | Write-Output
    $sceneChecks += $entry
    $sceneErrors += [int](-not $entry.passed)
    $sceneChecks | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $sceneOutput 'account_checks.json') -Encoding UTF8
}
if ($sceneErrors -eq 0) {
    $result = Invoke-SceneCheck 'default' 'res://dev_res/verify/verify_scenes.gd' ''
    $entry = $result[-1]
    $result | Select-Object -SkipLast 1 | Write-Output
    $sceneChecks += $entry
    $sceneErrors += [int](-not $entry.passed)
}
$sceneChecks | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $sceneOutput 'account_checks.json') -Encoding UTF8
Write-Output ('SCENE_ACCOUNT_CHECKS={0} ERRORS={1}' -f $sceneChecks.Count, $sceneErrors)
exit ([int]($sceneErrors -gt 0))
