<#
.SYNOPSIS
  1-Click Uninstaller for FruitBowl v1.3.0 + iFruit Companion (GTA VI / Vodka / VISE).
.DESCRIPTION
  Cleanly removes all FruitBowl files while preserving VISE and any other installed mods:
  - plugins\ifruit-companion.asi
  - scripts\fruitbowl.luau
  - scripts\fruitbowl_icons\
  - mods\FruitBowl\
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$VodkaDir = ""
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host ""
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "  FruitBowl v1.3.0 + iFruit Companion — Uninstaller" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host ""

# Resolve Vodka release directory
$defaultReleaseDir = Join-Path $env:LOCALAPPDATA "AmericasLauncher\sources\vodka\target\release"

if ([string]::IsNullOrWhiteSpace($VodkaDir)) {
    # Check if we are being run from <VodkaReleaseDir>\mods\FruitBowl
    $parentMods = Split-Path -Parent $scriptDir
    $maybeRelease = Split-Path -Parent $parentMods
    if ((Split-Path -Leaf $scriptDir) -eq "FruitBowl" -and (Split-Path -Leaf $parentMods) -eq "mods" -and (Test-Path (Join-Path $maybeRelease "plugins"))) {
        $VodkaReleaseDir = $maybeRelease
    } elseif (Test-Path $defaultReleaseDir) {
        $VodkaReleaseDir = $defaultReleaseDir
    } elseif (Test-Path (Join-Path $scriptDir "plugins")) {
        $VodkaReleaseDir = $scriptDir
    } else {
        throw "Could not auto-detect Vodka release directory. Re-run with -VodkaDir <path-to-vodka-release>."
    }
} else {
    $resolved = (Resolve-Path -LiteralPath $VodkaDir).ProviderPath
    if (Test-Path -LiteralPath (Join-Path $resolved "target\release")) {
        $VodkaReleaseDir = Join-Path $resolved "target\release"
    } else {
        $VodkaReleaseDir = $resolved
    }
}

Write-Host "[FruitBowl] Removing FruitBowl from: $VodkaReleaseDir" -ForegroundColor Yellow

# Use the installed package inventory. Never remove an entire icon or mod
# directory, even when the uninstaller is running from that directory.
$runtime = @('plugins\ifruit-companion.asi','scripts\fruitbowl.luau','scripts\lib\fruitbowl_pace.luau', 'scripts\lib\fruitbowl_routes.luau', 'scripts\lib\fruitbowl_arcade.luau', 'scripts\lib\fruitbowl_play.luau')
foreach ($icon in 'ammu','appstore','botfly','companion','enki','fleeca','fruitbowl','gaymo','matcha','ricer') {
    $runtime += "scripts\fruitbowl_icons\${icon}_icon.png"
}
$managed = @('install-fruitbowl.ps1','install-play.ps1','PLAY.md','uninstall-fruitbowl.ps1',
    'patch-vodka-phone.ps1','patch-lmb-phone.ps1','patch-bogdy-phone.ps1',
    'Publish-iFruitScreen.ps1','Verify-iFruitFrame.ps1','fruitbowl-logo.png',
    'portwatch.json','README.md','vodka-bridge\phone_companion.rs')
$files = [ordered]@{}
foreach ($file in $runtime) {
    $files[$file] = "payload\$file"
    $files["mods\FruitBowl\payload\$file"] = "payload\$file"
}
foreach ($file in $managed) { $files["mods\FruitBowl\$file"] = $file }

$verified = @()
foreach ($relative in $files.Keys) {
    $target = $VodkaReleaseDir
    foreach ($part in ($relative -split '\\')) {
        $target = Join-Path $target $part
        $entry = Get-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue
        if ($entry -and ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing linked path $target."
        }
    }
    if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { continue }
    $reference = Join-Path $scriptDir $files[$relative]
    if ((Test-Path -LiteralPath $reference -PathType Leaf) -and
        (Get-FileHash -LiteralPath $target).Hash -eq (Get-FileHash -LiteralPath $reference).Hash) {
        $verified += $target
    } else {
        Write-Warning "Keeping modified or unrecognized file $target."
    }
}
if ($PSCmdlet.ShouldProcess($VodkaReleaseDir,'Remove verified FruitBowl runtime and package files')) {
    foreach ($target in $verified) { Remove-Item -LiteralPath $target -Force }
    Write-Host "[FruitBowl] Removed $($verified.Count) files. Unrelated files are preserved." -ForegroundColor Green
}
