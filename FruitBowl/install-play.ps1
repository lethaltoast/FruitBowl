# Game-only install. No launcher patches, extra plugins, profile changes or network access.
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$RunnerDir,
    [switch]$Undo
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RunnerDir).ProviderPath
if (Test-Path -LiteralPath (Join-Path $root 'target\release\plugins\vise-luau.asi')) {
    $root = Join-Path $root 'target\release'
}
if (-not (Test-Path -LiteralPath $root -PathType Container)) { throw 'Select a VISE runner folder.' }
$source = Join-Path $PSScriptRoot 'payload'
$backup = Join-Path $root 'mods\FruitBowl-Play-backup'
$files = @('scripts\lib\fruitbowl_play.luau', 'scripts\fruitbowl_icons\ricer_icon.png', 'scripts\fruitbowl.luau')
$record = Join-Path $backup 'original.json'

function Assert-PlayPath([string]$RelativePath) {
    $node = $root
    foreach ($part in ($RelativePath -split '\\')) {
        $node = Join-Path $node $part
        $entry = Get-Item -LiteralPath $node -Force -ErrorAction SilentlyContinue
        if ($entry -and ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Link detected at $node. Select a runner with regular mod and script directories."
        }
        if ($entry -and -not $entry.PSIsContainer -and $node -ne (Join-Path $root $RelativePath)) {
            throw "Expected a directory at $node."
        }
    }
    if (Test-Path -LiteralPath $node -PathType Container) { throw "Expected a file at $node." }
}
foreach ($name in $files) {
    Assert-PlayPath $name
    Assert-PlayPath "mods\FruitBowl-Play-backup\$name"
}
Assert-PlayPath 'mods\FruitBowl-Play-backup\original.json'

$hasBackup = Test-Path -LiteralPath $record -PathType Leaf
if ($Undo -and -not $hasBackup) { throw 'No Play backup exists in this runner.' }
# Reinstallation must be as careful as rollback about edits and damaged backups.
if ($hasBackup) {
    $original = Get-Content -LiteralPath $record -Raw | ConvertFrom-Json
    foreach ($name in $files) {
        $dest = Join-Path $root $name
        $src = Join-Path $source $name
        $saved = $original.$name
        if (-not $saved) { throw 'Invalid backup manifest.' }
        if ($saved -ne 'absent' -and (Get-FileHash -LiteralPath (Join-Path $backup $name)).Hash -ne $saved) {
            throw "Backup checksum failed for $name."
        }
        if (Test-Path -LiteralPath $dest) {
            $current = (Get-FileHash -LiteralPath $dest).Hash
            if ($current -ne $saved -and $current -ne (Get-FileHash -LiteralPath $src).Hash) {
                throw "Save local changes to $name first. Use the original package for rollback."
            }
        }
    }
}
if ($Undo) {
    if (-not $PSCmdlet.ShouldProcess($root,'Restore original gameplay files')) { return }
    foreach ($name in $files) {
        $dest = Join-Path $root $name
        if ($original.$name -ne 'absent') {
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)) | Out-Null
            Copy-Item -LiteralPath (Join-Path $backup $name) -Destination $dest -Force
            if ((Get-FileHash -LiteralPath $dest).Hash -ne $original.$name) { throw "Restore verification failed for $name." }
        } elseif (Test-Path -LiteralPath $dest -PathType Leaf) {
            Remove-Item -LiteralPath $dest -Force
        }
    }
    Remove-Item -LiteralPath $record -Force
    Write-Host "Restored original gameplay files at $root"
    return
}

foreach ($file in @('plugins\vise-luau.asi','scripts\lib\game_ui.luau','scripts\lib\game_ui_native.luau',
        'scripts\lib\prompt_helpers.luau','scripts\lib\list_menu_helpers.luau',
        'scripts\lib\phone_app.luau','scripts\lib\vise_helpers.luau')) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $file) -PathType Leaf)) {
        throw "Install VISE 0.9.10 first. Missing $file."
    }
}
$manifest = Join-Path $root 'vise-bundle.json'
if (Test-Path -LiteralPath $manifest) {
    $version = (Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json).version
    if ([version]$version -lt [version]'0.9.10') { throw "VISE $version is too old. Install VISE 0.9.10 first." }
} else { Write-Warning 'VISE version metadata unavailable. This build targets 0.9.10.' }
foreach ($name in $files) {
    if (-not (Test-Path -LiteralPath (Join-Path $source $name) -PathType Leaf)) { throw "Missing payload file $name." }
    if (Test-Path -LiteralPath (Join-Path $root $name) -PathType Container) { throw "$name is a directory." }
}
if (-not $PSCmdlet.ShouldProcess($root,'Install FruitBowl Play gameplay files')) { return }
if (-not $hasBackup) {
    $original = [ordered]@{}
    foreach ($name in $files) {
        $dest = Join-Path $root $name
        $copy = Join-Path $backup $name
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($copy)) | Out-Null
        if (Test-Path -LiteralPath $dest -PathType Leaf) {
            Copy-Item -LiteralPath $dest -Destination $copy -Force
            $original[$name] = (Get-FileHash -LiteralPath $dest).Hash
            if ((Get-FileHash -LiteralPath $copy).Hash -ne $original[$name]) { throw "Backup verification failed for $name." }
        } else { $original[$name] = 'absent' }
    }
    $original | ConvertTo-Json | Set-Content -LiteralPath $record -Encoding UTF8
}
foreach ($name in $files) {
    $dest = Join-Path $root $name
    $src = Join-Path $source $name
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)) | Out-Null
    if ((Test-Path -LiteralPath $dest -PathType Leaf) -and
        (Get-FileHash -LiteralPath $src).Hash -eq (Get-FileHash -LiteralPath $dest).Hash) { continue }
    Copy-Item -LiteralPath $src -Destination $dest -Force
    if ((Get-FileHash -LiteralPath $src).Hash -ne (Get-FileHash -LiteralPath $dest).Hash) {
        throw "Copy check failed for $name. Use -Undo to restore the original files."
    }
}
Write-Host "FruitBowl Play installed at $root. Re-run with -Undo to roll back."
