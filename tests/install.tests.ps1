# Isolated fixtures only. No companion plugin is loaded.
[CmdletBinding()]
param([string]$Package = '')
$ErrorActionPreference = 'Stop'
if (-not $Package) { $Package = Join-Path (Split-Path -Parent $PSScriptRoot) 'FruitBowl' }
$install = Join-Path $Package 'install-play.ps1'
$fixture = Join-Path ([IO.Path]::GetTempPath()) ("fruitbowl-test-" + [guid]::NewGuid().ToString('N'))
function Write-FixtureFile([string]$Name, [string]$Value) {
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Name)) | Out-Null
    [IO.File]::WriteAllText($Name, $Value)
}
function Assert-Refusal([scriptblock]$Command, [string]$Expected) {
    try { & $Command } catch {
        if ($_.Exception.Message -like "*$Expected*") { return }
        throw
    }
    throw "Expected rejection for $Expected."
}
$root = Join-Path $fixture 'Runner [A]'
$release = Join-Path $root 'target\release'
$scriptFile = Join-Path $release 'scripts\fruitbowl.luau'
$module = Join-Path $release 'scripts\lib\fruitbowl_play.luau'
$foreign = Join-Path $release 'scripts\fruitbowl_icons\personal.png'
$plugin = Join-Path $release 'plugins\ifruit-companion.asi'
$backup = Join-Path $release 'mods\FruitBowl-Play-backup\scripts\fruitbowl.luau'
$manifest = Join-Path $release 'vise-bundle.json'
Write-FixtureFile $scriptFile 'previous'
Write-FixtureFile $plugin 'unchanged'
Write-FixtureFile $foreign 'personal'
Write-FixtureFile (Join-Path $release 'plugins\vise-luau.asi') 'fixture'
Assert-Refusal { & $install -RunnerDir $root } 'Missing'
foreach ($lib in 'game_ui','game_ui_native','prompt_helpers','list_menu_helpers','vise_helpers','phone_app') {
    Write-FixtureFile (Join-Path $release "scripts\lib\$lib.luau") 'fixture'
}
Write-FixtureFile $manifest '{"version":"0.9.9"}'
Assert-Refusal { & $install -RunnerDir $root } 'too old'
Write-FixtureFile $manifest '{"version":"0.9.10"}'
& $install -RunnerDir $root -WhatIf
if ([IO.File]::ReadAllText($scriptFile) -ne 'previous' -or (Test-Path -LiteralPath $backup)) { throw 'Preview wrote files.' }
& $install -RunnerDir $root
& $install -RunnerDir $root
if ([IO.File]::ReadAllText($plugin) -ne 'unchanged') { throw 'Companion changed.' }
Write-FixtureFile $scriptFile 'edited'
Assert-Refusal { & $install -RunnerDir $root -Undo } 'local changes'
Assert-Refusal { & $install -RunnerDir $root } 'local changes'
Copy-Item -LiteralPath (Join-Path $Package 'payload\scripts\fruitbowl.luau') -Destination $scriptFile -Force
Write-FixtureFile $backup 'damaged'
Assert-Refusal { & $install -RunnerDir $root -Undo } 'checksum'
Write-FixtureFile $backup 'previous'
& $install -RunnerDir $root -Undo -WhatIf
if (-not (Test-Path -LiteralPath $module)) { throw 'Preview removed a file.' }
& $install -RunnerDir $root -Undo
if ((Test-Path -LiteralPath $module) -or [IO.File]::ReadAllText($scriptFile) -ne 'previous') { throw 'Restore failed.' }
if ([IO.File]::ReadAllText($foreign) -ne 'personal') { throw 'Foreign icon changed.' }

# A full checkout also ships the legacy installer. Verify file scoping only.
$remove = Join-Path $Package 'uninstall-fruitbowl.ps1'
if (Test-Path -LiteralPath $remove -PathType Leaf) {
    $personal = Join-Path $release 'mods\FruitBowl\my-data.txt'
    Write-FixtureFile $personal 'preserve'
    Copy-Item -LiteralPath (Join-Path $Package 'payload\scripts\lib\fruitbowl_play.luau') -Destination $module
    & $remove -VodkaDir $release
    if (Test-Path -LiteralPath $module) { throw 'Matched file not removed.' }
    if ([IO.File]::ReadAllText($foreign) -ne 'personal' -or [IO.File]::ReadAllText($personal) -ne 'preserve') {
        throw 'Legacy uninstall deleted unrelated files.'
    }
}
Write-Host "PASS FruitBowl gameplay install and rollback in $fixture"
