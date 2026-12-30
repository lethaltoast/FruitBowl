<#
.SYNOPSIS
  1-Click Uninstaller for FruitBowl v1.3.0 + iFruit Companion (Vodka, LMB, VIctory-Bogdy, PengVIn).
.DESCRIPTION
  Cleanly removes all FruitBowl files while preserving VISE and any other installed mods:
  - plugins\ifruit-companion.asi
  - scripts\fruitbowl.luau
  - scripts\lib\fruitbowl_dedsec.luau
  - scripts\fruitbowl_icons\
  - mods\FruitBowl\
#>
param(
    [string]$VodkaDir = "",
    [string[]]$TargetDirs = @()
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host ""
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "  FruitBowl v1.3.0 + iFruit Companion — Uninstaller" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host ""

$rawCandidates = @()
if ($TargetDirs -and $TargetDirs.Count -gt 0) {
    $rawCandidates += $TargetDirs
} elseif (-not [string]::IsNullOrWhiteSpace($VodkaDir)) {
    $rawCandidates += $VodkaDir
} else {
    $parentMods = Split-Path -Parent $scriptDir
    $maybeRelease = Split-Path -Parent $parentMods
    if ((Split-Path -Leaf $scriptDir) -eq "FruitBowl" -and (Split-Path -Leaf $parentMods) -eq "mods" -and (Test-Path (Join-Path $maybeRelease "plugins"))) {
        $rawCandidates += $maybeRelease
    }
    $rawCandidates += @(
        "$env:LOCALAPPDATA\AmericasLauncher\sources\vodka\target\release",
        "$env:LOCALAPPDATA\vodka\target\release",
        "$env:LOCALAPPDATA\larp-more-better\bin",
        "$env:LOCALAPPDATA\larp-more-better",
        "$env:LOCALAPPDATA\VIctoryBogdy",
        "$env:LOCALAPPDATA\AmericasLauncher\sources\victory-bogdy\target\release",
        "$env:LOCALAPPDATA\PengVIn"
    )
    Get-ChildItem -Path $env:LOCALAPPDATA -Directory -Filter "PengVIn*" -ErrorAction SilentlyContinue | ForEach-Object {
        $rawCandidates += $_.FullName
    }
}

$seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
$runnerDirs = @()
foreach ($c in $rawCandidates) {
    if ([string]::IsNullOrWhiteSpace($c) -or -not (Test-Path $c)) { continue }
    $p = [System.IO.Path]::GetFullPath($c).TrimEnd('\')
    if (Test-Path (Join-Path $p "target\release")) { $p = Join-Path $p "target\release" }
    if (Test-Path (Join-Path $p "bin\vise_core.dll")) { $p = Join-Path $p "bin" }
    if ($seen.Add($p)) { $runnerDirs += $p }
}

if ($runnerDirs.Count -eq 0) {
    throw "Could not auto-detect any runner directory. Re-run with -VodkaDir <path> or -TargetDirs <path1>,<path2>."
}

foreach ($dir in $runnerDirs) {
    Write-Host "[FruitBowl] Removing FruitBowl from: $dir" -ForegroundColor Yellow
    $targets = @(
        (Join-Path $dir "plugins\ifruit-companion.asi"),
        (Join-Path $dir "scripts\fruitbowl.luau"),
        (Join-Path $dir "scripts\lib\fruitbowl_dedsec.luau"),
        (Join-Path $dir "scripts\fruitbowl_icons"),
        (Join-Path $dir "mods\FruitBowl")
    )
    foreach ($t in $targets) {
        if (Test-Path $t) {
            Remove-Item -Path $t -Recurse -Force
            Write-Host "  [REMOVED] $t" -ForegroundColor Green
        } else {
            Write-Host "  [SKIPPED] Not present: $t" -ForegroundColor DarkGray
        }
    }
}

Write-Host ""
Write-Host "[FruitBowl] Uninstall complete! VISE and all other mods were preserved." -ForegroundColor Green
Write-Host ""
