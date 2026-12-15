<#
.SYNOPSIS
  1-Click Uninstaller for FruitBowl v1.1.0 + iFruit Companion (GTA VI / Vodka / VISE).
.DESCRIPTION
  Cleanly removes all FruitBowl files while preserving VISE and any other installed mods:
  - plugins\ifruit-companion.asi
  - scripts\fruitbowl.luau
  - scripts\fruitbowl_icons\
  - mods\FruitBowl\
#>
param(
    [string]$VodkaDir = ""
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host ""
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "  FruitBowl v1.1.0 + iFruit Companion — Uninstaller" -ForegroundColor Cyan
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
    $resolved = (Resolve-Path $VodkaDir).Path
    if (Test-Path (Join-Path $resolved "target\release")) {
        $VodkaReleaseDir = Join-Path $resolved "target\release"
    } else {
        $VodkaReleaseDir = $resolved
    }
}

Write-Host "[FruitBowl] Removing FruitBowl from: $VodkaReleaseDir" -ForegroundColor Yellow

$targets = @(
    (Join-Path $VodkaReleaseDir "plugins\ifruit-companion.asi"),
    (Join-Path $VodkaReleaseDir "scripts\fruitbowl.luau"),
    (Join-Path $VodkaReleaseDir "scripts\fruitbowl_icons"),
    (Join-Path $VodkaReleaseDir "mods\FruitBowl")
)

foreach ($t in $targets) {
    if (Test-Path $t) {
        Remove-Item -Path $t -Recurse -Force
        Write-Host "  [REMOVED] $t" -ForegroundColor Green
    } else {
        Write-Host "  [SKIPPED] Not present: $t" -ForegroundColor DarkGray
    }
}

Write-Host ""
Write-Host "[FruitBowl] Uninstall complete! VISE and all other mods were preserved." -ForegroundColor Green
Write-Host ""
