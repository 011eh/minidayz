param([string]$ProjectPath = (Join-Path $PSScriptRoot '../..'))

$ErrorActionPreference = 'Stop'
$repoPath = [System.IO.Path]::GetFullPath($ProjectPath)
$script:failures = 0
$uidFields = 0
$nodeIds = 0
$removedReferences = 0
$movedNodes = 0
$deletedResources = 0

function Assert-Artifact([bool]$Condition, [string]$Message) {
    if (-not $Condition) {
        $script:failures++
        Write-Output ('FAIL ' + $Message)
    }
}

function Get-Identity([string]$Text) {
    $identity = @{ root = ''; root_node = @{ name = ''; uid = '' }; external = @{}; nodes = @{} }
    $header = [regex]::Match($Text, '^\[gd_(scene|resource)[^\r\n]*uid="([^"]+)"')
    if ($header.Success) { $identity.root = $header.Groups[2].Value }
    foreach ($match in [regex]::Matches($Text, '(?m)^\[ext_resource[^\r\n]+\]')) {
        $path = [regex]::Match($match.Value, 'path="([^"]+)"').Groups[1].Value
        $uid = [regex]::Match($match.Value, 'uid="([^"]+)"').Groups[1].Value
        $identity.external[$path] = $uid
    }
    foreach ($match in [regex]::Matches($Text, '(?m)^\[node [^\r\n]+\]')) {
        $name = [regex]::Match($match.Value, 'name="([^"]+)"').Groups[1].Value
        $parent = [regex]::Match($match.Value, 'parent="([^"]+)"').Groups[1].Value
        $uid = [regex]::Match($match.Value, 'unique_id=([0-9]+)').Groups[1].Value
        if ($uid -and $parent) {
            $identity.nodes[$parent + '/' + $name] = $uid
        } elseif ($uid) {
            $identity.root_node = @{ name = $name; uid = $uid }
        }
    }
    return $identity
}

function Get-ReferenceUid([string]$ReferencePath) {
    $absolutePath = Join-Path $repoPath $ReferencePath
    if ($ReferencePath.EndsWith('.gd')) {
        $uidPath = $absolutePath + '.uid'
        if (Test-Path -LiteralPath $uidPath) {
            return [System.IO.File]::ReadAllText($uidPath).Trim()
        }
        $storedUid = @(git -C $repoPath show ('HEAD:' + $ReferencePath + '.uid')) -join "`n"
        return $storedUid.Trim()
    }
    if ($ReferencePath.EndsWith('.tscn') -or $ReferencePath.EndsWith('.tres')) {
        $text = if (Test-Path -LiteralPath $absolutePath) {
            [System.IO.File]::ReadAllText($absolutePath)
        } else {
            @(git -C $repoPath show ('HEAD:' + $ReferencePath)) -join "`n"
        }
        return (Get-Identity $text).root
    }
    $importPath = $absolutePath + '.import'
    $importText = if (Test-Path -LiteralPath $importPath) {
        [System.IO.File]::ReadAllText($importPath)
    } else {
        @(git -C $repoPath show ('HEAD:' + $ReferencePath + '.import')) -join "`n"
    }
    return [regex]::Match($importText, 'uid="([^"]+)"').Groups[1].Value
}

$changeRecords = @(git -C $repoPath diff HEAD --name-status --find-renames -- '*.tscn' '*.tres')
$changed = @()
$added = @(git -C $repoPath ls-files --others --exclude-standard -- '*.tscn' '*.tres')
$renameSources = @{}
foreach ($record in $changeRecords) {
    $parts = $record -split "`t"
    $status = $parts[0]
    if ($status -match '^R[0-9]*$') {
        $renameSources[$parts[2]] = $parts[1]
        $changed += $parts[2]
        $added += $parts[2]
    } elseif ($status -eq 'A') {
        $added += $parts[1]
    } else {
        $changed += $parts[1]
    }
}
$paths = @(@($changed) + @($added) | Sort-Object -Unique)
foreach ($path in $paths) {
    $currentPath = Join-Path $repoPath $path
    if (-not (Test-Path -LiteralPath $currentPath)) {
        $previousText = (git -C $repoPath show ('HEAD:' + $path)) -join [Environment]::NewLine
        Assert-Artifact ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrEmpty($previousText)) ('Deleted resource has no baseline: ' + $path)
        $previous = Get-Identity $previousText
        Assert-Artifact (-not [string]::IsNullOrEmpty($previous.root)) ('Deleted resource had no UID: ' + $path)
        $deletedResources++
        continue
    }
    $current = Get-Identity ([System.IO.File]::ReadAllText($currentPath))
    Assert-Artifact (-not [string]::IsNullOrEmpty($current.root)) ('Missing resource UID: ' + $path)
    if ($path -in $changed) {
        $previousPath = if ($renameSources.ContainsKey($path)) { $renameSources[$path] } else { $path }
        $previousText = (git -C $repoPath show ('HEAD:' + $previousPath)) -join "`n"
        $previous = Get-Identity $previousText
        if ($previous.root) {
            Assert-Artifact ($previous.root -eq $current.root) ('Resource UID changed: ' + $path)
            $uidFields++
        }
        if ($previous.root_node.uid) {
            Assert-Artifact ($previous.root_node.uid -eq $current.root_node.uid) ('Root node unique_id changed: ' + $path)
            $nodeIds++
        }
        foreach ($reference in $previous.external.Keys) {
            if ($current.external.ContainsKey($reference)) {
                if (-not [string]::IsNullOrEmpty($previous.external[$reference])) {
                    Assert-Artifact ($previous.external[$reference] -eq $current.external[$reference]) ('Existing reference UID changed: ' + $path + ' -> ' + $reference)
                }
            } else {
                $targetUid = Get-ReferenceUid $reference.Substring(6)
                Assert-Artifact (-not [string]::IsNullOrEmpty($targetUid)) ('Removed reference has no baseline UID: ' + $reference)
                Assert-Artifact ($targetUid -eq $previous.external[$reference]) ('Removed reference target UID changed: ' + $reference)
                $removedReferences++
            }
            if (-not [string]::IsNullOrEmpty($previous.external[$reference])) { $uidFields++ }
        }
        foreach ($node in $previous.nodes.Keys) {
            if ($current.nodes.ContainsKey($node)) {
                Assert-Artifact ($previous.nodes[$node] -eq $current.nodes[$node]) ('Existing node unique_id changed: ' + $path + ' -> ' + $node)
            } else {
                $matches = @($current.nodes.Keys | Where-Object { $current.nodes[$_] -eq $previous.nodes[$node] })
                Assert-Artifact ($matches.Count -eq 1) ('Moved node unique_id missing or duplicated: ' + $path + ' -> ' + $node)
                $movedNodes++
            }
            $nodeIds++
        }
    }
    foreach ($reference in $current.external.Keys) {
        Assert-Artifact (-not [string]::IsNullOrEmpty($current.external[$reference])) ('Missing reference UID: ' + $path + ' -> ' + $reference)
        $referencePath = Join-Path $repoPath $reference.Substring(6)
        Assert-Artifact (Test-Path -LiteralPath $referencePath) ('Missing reference file: ' + $reference)
        $expected = ''
        if ($reference.EndsWith('.gd')) {
            $expected = [System.IO.File]::ReadAllText($referencePath + '.uid').Trim()
        } elseif ($reference.EndsWith('.tscn') -or $reference.EndsWith('.tres')) {
            $expected = (Get-Identity ([System.IO.File]::ReadAllText($referencePath))).root
        } elseif (Test-Path -LiteralPath ($referencePath + '.import')) {
            $expected = [regex]::Match([System.IO.File]::ReadAllText($referencePath + '.import'), 'uid="([^"]+)"').Groups[1].Value
        }
        if ($expected) {
            Assert-Artifact ($expected -eq $current.external[$reference]) ('Reference UID mismatch: ' + $path + ' -> ' + $reference)
        }
    }
}

$scripts = @(@(git -C $repoPath ls-files --others --exclude-standard -- '*.gd') + @(git -C $repoPath diff HEAD --name-only --diff-filter=A -- '*.gd') | Sort-Object -Unique)
foreach ($path in $scripts) {
    $uidPath = Join-Path $repoPath ($path + '.uid')
    Assert-Artifact (Test-Path -LiteralPath $uidPath) ('Missing script .uid: ' + $path)
    if (Test-Path -LiteralPath $uidPath) {
        Assert-Artifact ([System.IO.File]::ReadAllText($uidPath).Trim().StartsWith('uid://')) ('Invalid script UID: ' + $path)
    }
}

$baselinePath = 'dev_res/verify/baseline/world_digest.json'
$currentBaseline = git -C $repoPath hash-object $baselinePath
$previousBaseline = git -C $repoPath rev-parse ('HEAD:' + $baselinePath)
Assert-Artifact ($currentBaseline -eq $previousBaseline) 'World baseline changed'
$baselineHash = (Get-FileHash -LiteralPath (Join-Path $repoPath $baselinePath) -Algorithm SHA256).Hash
Write-Output ('ARTIFACTS resources={0} deleted_resources={1} preserved_uid_fields={2} preserved_node_ids={3} scripts_with_uid={4} baseline_unchanged={5} errors={6}' -f $paths.Count, $deletedResources, $uidFields, $nodeIds, $scripts.Count, ($currentBaseline -eq $previousBaseline), $script:failures)
Write-Output ('REMOVED_REFERENCES_WITH_UNCHANGED_TARGET_UID=' + $removedReferences)
Write-Output ('MOVED_NODES_WITH_UNCHANGED_ID=' + $movedNodes)
Write-Output ('BASELINE_SHA256=' + $baselineHash)
exit $(if ($script:failures -gt 0) { 1 } else { 0 })
