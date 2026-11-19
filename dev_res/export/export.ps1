param(
    [string]$GodotPath = 'D:\dev\godot\Godot_v4.7-stable_win64.exe',
    [Parameter(Mandatory = $true)][string]$TemplateArchive,
    [string]$OutDir = 'dev_res/verify/out/export-package'
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$projectRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$outputBase = if ([IO.Path]::IsPathRooted($OutDir)) { [IO.Path]::GetFullPath($OutDir) } else { [IO.Path]::GetFullPath((Join-Path $projectRoot $OutDir)) }
$allowed = [IO.Path]::GetFullPath((Join-Path $projectRoot 'dev_res/verify/out')) + [IO.Path]::DirectorySeparatorChar
if (-not $outputBase.StartsWith($allowed, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Export output must stay inside dev_res/verify/out.'
}
if (-not (Test-Path -LiteralPath $TemplateArchive -PathType Leaf)) {
    throw "Export template archive not found: $TemplateArchive"
}
if (-not (Test-Path -LiteralPath $GodotPath -PathType Leaf)) {
    throw "Godot executable not found: $GodotPath"
}

$output = Join-Path $outputBase (Get-Date -Format 'yyyyMMddTHHmmssfff')
$stage = Join-Path $output 'project'
$isolatedAppData = Join-Path $output 'appdata'
$resultsPath = Join-Path $output 'results.txt'
[void][IO.Directory]::CreateDirectory($stage)
[void][IO.Directory]::CreateDirectory($isolatedAppData)
Set-Content -LiteralPath (Join-Path $outputBase '.gdignore') -Value '' -Encoding ascii
Set-Content -LiteralPath $resultsPath -Value @() -Encoding utf8

Add-Type -AssemblyName System.IO.Compression.FileSystem
$templateRoot = Join-Path $isolatedAppData 'Godot/export_templates/4.7.stable'
[void][IO.Directory]::CreateDirectory($templateRoot)
$archive = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $TemplateArchive).Path)
try {
    foreach ($entry in $archive.Entries) {
        if (-not $entry.Name) { continue }
        if ($entry.Name -notmatch '^(windows_|android_|d3d|D3D|dxil|dxgi|PIX|version\.txt)') { continue }
        $destination = Join-Path $templateRoot $entry.Name
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $destination, $true)
    }
}
finally {
    $archive.Dispose()
}
if (-not (Get-ChildItem -LiteralPath $templateRoot -File | Where-Object Name -like 'windows_*')) {
    throw 'The template archive has no Windows export template.'
}

$tracked = @(& git -C $projectRoot -c core.quotepath=false ls-files --cached --others --exclude-standard)
if ($LASTEXITCODE -ne 0) { throw 'git ls-files failed.' }
$copied = 0
foreach ($relative in $tracked) {
    $parts = $relative -split '/'
    if ($parts.Count -gt 1 -and $parts[0] -in @('todo', 'dev_res', 'test')) { continue }
    $source = Join-Path $projectRoot $relative
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { continue }
    $target = Join-Path $stage $relative
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $target))
    [IO.File]::Copy($source, $target, $true)
    $copied++
}
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'export_presets.cfg') -Destination (Join-Path $stage 'export_presets.cfg')
"PROJECT_COPY_FILES=$copied" | Add-Content -LiteralPath $resultsPath -Encoding utf8

$previousAppData = $env:APPDATA
$env:APPDATA = $isolatedAppData
try {
    function Invoke-ExportStep([string]$Name, [string]$Executable, [string[]]$Arguments, [string]$WorkingDirectory) {
        $process = Start-Process -FilePath $Executable -ArgumentList $Arguments -WorkingDirectory $WorkingDirectory -Wait -PassThru -WindowStyle Hidden `
            -RedirectStandardOutput (Join-Path $output "$Name.log") `
            -RedirectStandardError (Join-Path $output "$Name.err")
        "$Name exit=$($process.ExitCode)" | Add-Content -LiteralPath $resultsPath -Encoding utf8
        return $process.ExitCode
    }

    $windowsDir = Join-Path $output 'windows'
    $androidDir = Join-Path $output 'android'
    [void][IO.Directory]::CreateDirectory($windowsDir)
    [void][IO.Directory]::CreateDirectory($androidDir)

    $exitCode = Invoke-ExportStep 'stage-import' $GodotPath @('--headless', '--path', '.', '--import') $stage
    $desktopResult = $exitCode
    if ($exitCode -eq 0) {
        $windowsExe = Join-Path $windowsDir 'minidayz.exe'
        $desktopResult = Invoke-ExportStep 'windows-export' $GodotPath @('--headless', '--path', '.', '--export-release', '"Windows Desktop"', ('"' + $windowsExe + '"')) $stage
        if ($desktopResult -eq 0) {
            $desktopResult = Invoke-ExportStep 'windows-run' $windowsExe @('--quit-after', '120') $windowsDir
        }
        [void](Invoke-ExportStep 'android-export' $GodotPath @('--headless', '--path', '.', '--export-debug', 'Android', ('"' + (Join-Path $androidDir 'minidayz.apk') + '"')) $stage)
    }
}
finally {
    $env:APPDATA = $previousAppData
}

'EXPORT_BATCH_DONE' | Add-Content -LiteralPath $resultsPath -Encoding utf8
exit $desktopResult
