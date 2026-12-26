# Run the actual gameplay scripts in VISE's temporary offline host.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RunnerDir,
    [Parameter(Mandatory)][string]$TestExe,
    [string]$VcOSDir
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$entry = Join-Path $repo 'FruitBowl\payload\scripts'
$runner = (Resolve-Path -LiteralPath $RunnerDir).ProviderPath
$hostExe = (Resolve-Path -LiteralPath $TestExe).ProviderPath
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
