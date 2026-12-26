# Run the actual gameplay scripts in VISE's temporary offline host.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RunnerDir,
    [Parameter(Mandatory)][string]$TestExe,
    [string]$VcOSDir,
    [switch]$Validate
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$entry = Join-Path $repo 'FruitBowl\payload\scripts'
$runner = (Resolve-Path -LiteralPath $RunnerDir).ProviderPath
$hostExe = (Resolve-Path -LiteralPath $TestExe).ProviderPath

# Resolve bundled requires in a staging tree, leaving the runner untouched.
# Check just this mod's sources, with the SDK's own helper files alongside.
if ($Validate) {
    $validator = Join-Path $runner 'tools\validate-luau-scripts.py'
    if (-not (Test-Path -LiteralPath $validator -PathType Leaf)) {
        throw 'Use the VISE 0.9.10 Runner Bundle for -Validate.'
    }
    $stage = Join-Path ([IO.Path]::GetTempPath()) ('check-fruitbowl-' + [guid]::NewGuid().ToString('N'))
    $sources = Join-Path $stage 'scripts'
    $lib = Join-Path $sources 'lib'
    [IO.Directory]::CreateDirectory($lib) | Out-Null
    foreach ($module in @('game_ui', 'phone_app', 'vise_helpers', 'world_nav')) {
        Copy-Item -LiteralPath (Join-Path $runner "scripts\lib\$module.luau") -Destination $lib
    }
    $paths = @(Join-Path $sources 'fruitbowl.luau')
    Copy-Item -LiteralPath (Join-Path $entry 'fruitbowl.luau') -Destination $sources
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $entry 'lib') -File -Filter 'fruitbowl_*.luau') {
        $paths += Join-Path $lib $file.Name
        Copy-Item -LiteralPath $file.FullName -Destination $lib
    }
    & python $validator --strict --check @paths
    if ($LASTEXITCODE -ne 0) { throw "VISE validation failed. Check the staged scripts under $stage." }
}

function Test-PlayScripts([string]$Scripts, [string]$Tests) {
    & $hostExe $Scripts --lib (Join-Path $runner 'scripts\lib') --tests $Tests --plugin (Join-Path $runner 'plugins\vise-luau.asi') --natives (Join-Path $runner 'profiles\natives.1.0.2.1.json') --verbose
    if ($LASTEXITCODE -ne 0) { throw "VISE tests failed in $Tests." }
}
Test-PlayScripts $entry $PSScriptRoot

if ($VcOSDir) {
    $vc = Join-Path (Resolve-Path -LiteralPath $VcOSDir).ProviderPath 'payload\scripts'
    $fixture = Join-Path ([IO.Path]::GetTempPath()) ("play-vcos-" + [guid]::NewGuid().ToString('N'))
    $lib = Join-Path $fixture 'lib'
    $icons = Join-Path $fixture 'fruitbowl_icons'
    [IO.Directory]::CreateDirectory($lib) | Out-Null
    [IO.Directory]::CreateDirectory($icons) | Out-Null
    Copy-Item -LiteralPath (Join-Path $entry 'fruitbowl.luau') -Destination $fixture
    Copy-Item -LiteralPath (Join-Path $entry 'lib\fruitbowl_pace.luau') -Destination $lib
    Copy-Item -LiteralPath (Join-Path $entry 'lib\fruitbowl_routes.luau') -Destination $lib
    Copy-Item -LiteralPath (Join-Path $entry 'lib\fruitbowl_arcade.luau') -Destination $lib
    Copy-Item -LiteralPath (Join-Path $entry 'lib\fruitbowl_play.luau') -Destination $lib
    Copy-Item -LiteralPath (Join-Path $entry 'fruitbowl_icons\ricer_icon.png') -Destination $icons
    Copy-Item -LiteralPath (Join-Path $vc 'vcos.luau') -Destination $fixture
    Copy-Item -LiteralPath (Join-Path $vc 'lib\vcos_network.luau') -Destination $lib
    Copy-Item -LiteralPath (Join-Path $vc 'lib\vcos_operations.luau') -Destination $lib
    Copy-Item -LiteralPath (Join-Path $vc 'lib\vcos_switchboard.luau') -Destination $lib
    Test-PlayScripts $fixture (Join-Path $repo 'integration')
}
