<#
.SYNOPSIS
  1-Click Smart Installer for FruitBowl + iFruit Companion (GTA VI / Vodka / VISE).
.DESCRIPTION
  - Auto-detects your Vodka release directory (or accepts -VodkaDir).
  - Auto-detects an existing VISE installation and preserves it cleanly
    (or installs VISE automatically if a bundled .\vise\ folder is present).
  - Installs FruitBowl's managed package into <VodkaDir>\mods\FruitBowl\
    (install/uninstall scripts, Vodka patcher, bridge source, manifest, README).
  - Deploys VISE runtime hooks into <VodkaDir>\plugins\ifruit-companion.asi,
    <VodkaDir>\scripts\fruitbowl.luau, and <VodkaDir>\scripts\fruitbowl_icons\*.png.
  - Detects optional third-party mods (SumoNoir Achievements, Modmee, GTA-VI-Spotify-Radio).
  - Optionally runs patch-vodka-phone.ps1 for live flat-portrait Smartphone Companion streaming.
#>
param(
    [string]$VodkaDir = "",
    [switch]$PatchVodka,
    [switch]$SkipPatch
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host ""
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "  FruitBowl v1.0.0 + iFruit Companion — Smart Installer" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Resolve Vodka release directory and source root
$defaultSourceRoot = Join-Path $env:LOCALAPPDATA "AmericasLauncher\sources\vodka"
$defaultReleaseDir = Join-Path $defaultSourceRoot "target\release"

if ([string]::IsNullOrWhiteSpace($VodkaDir)) {
    $parentMods = Split-Path -Parent $scriptDir
    $maybeRelease = Split-Path -Parent $parentMods
    if ((Split-Path -Leaf $scriptDir) -eq "FruitBowl" -and (Split-Path -Leaf $parentMods) -eq "mods" -and (Test-Path (Join-Path $maybeRelease "plugins"))) {
        $VodkaReleaseDir = $maybeRelease
        $VodkaSourceRoot = $defaultSourceRoot
    } elseif (Test-Path $defaultReleaseDir) {
        $VodkaReleaseDir = $defaultReleaseDir
        $VodkaSourceRoot = $defaultSourceRoot
    } elseif (Test-Path (Join-Path $scriptDir "vodka.exe")) {
        $VodkaReleaseDir = $scriptDir
        $VodkaSourceRoot = $defaultSourceRoot
    } else {
        throw "Could not auto-detect Vodka release directory at '$defaultReleaseDir'. Re-run with -VodkaDir <path-to-vodka-release>."
    }
} else {
    $resolved = (Resolve-Path $VodkaDir).Path
    if (Test-Path (Join-Path $resolved "target\release")) {
        $VodkaSourceRoot = $resolved
        $VodkaReleaseDir = Join-Path $resolved "target\release"
    } else {
        $VodkaReleaseDir = $resolved
        $parentTarget = Split-Path -Parent $resolved
        $maybeRoot = Split-Path -Parent $parentTarget
        if (Test-Path (Join-Path $maybeRoot "crates\larp-gpu\src")) {
            $VodkaSourceRoot = $maybeRoot
        } else {
            $VodkaSourceRoot = $defaultSourceRoot
        }
    }
}

Write-Host "[FruitBowl] Vodka release dir : $VodkaReleaseDir" -ForegroundColor Green

$pluginsDir = Join-Path $VodkaReleaseDir "plugins"
$scriptsDir = Join-Path $VodkaReleaseDir "scripts"
$iconsDir   = Join-Path $scriptsDir "fruitbowl_icons"
$modDir     = Join-Path $VodkaReleaseDir "mods\FruitBowl"
$modBridge  = Join-Path $modDir "vodka-bridge"
New-Item -ItemType Directory -Force -Path $pluginsDir, $scriptsDir, $iconsDir, $modDir, $modBridge | Out-Null

# 2. Detect or install VISE (required)
$hasViseLuau    = Test-Path (Join-Path $pluginsDir "vise-luau.asi")
$hasViseVfs     = Test-Path (Join-Path $pluginsDir "vise-vfs.asi")
$hasViseHelpers = Test-Path (Join-Path $scriptsDir "lib\vise_helpers.luau")
$bundledViseDir = Join-Path $scriptDir "vise"

if ($hasViseLuau -or $hasViseVfs -or $hasViseHelpers) {
    Write-Host "[FruitBowl] Existing VISE installation detected — preserving VISE files." -ForegroundColor Green
    if (-not $hasViseLuau)    { Write-Host "  [!] Note: plugins\vise-luau.asi not found — make sure VISE Luau runtime is enabled." -ForegroundColor Yellow }
    if (-not $hasViseHelpers) { Write-Host "  [!] Note: scripts\lib\vise_helpers.luau not found — make sure VISE helper libraries are installed." -ForegroundColor Yellow }
} elseif (Test-Path $bundledViseDir) {
    Write-Host "[FruitBowl] Bundled .\vise\ folder detected — installing VISE automatically..." -ForegroundColor Yellow
    Copy-Item -Path (Join-Path $bundledViseDir "*") -Destination $VodkaReleaseDir -Recurse -Force
    Write-Host "[FruitBowl] VISE installed." -ForegroundColor Green
} else {
    Write-Host "[FruitBowl] WARNING: VISE was not detected in '$VodkaReleaseDir'!" -ForegroundColor Yellow
    Write-Host "  FruitBowl requires VISE (VI Script Engine) for Luau native execution." -ForegroundColor Yellow
    Write-Host "  Install VISE via Americas Launcher / PortWatch (1-click) before launching GTA VI," -ForegroundColor Yellow
    Write-Host "  or place a VISE release inside a 'vise\' folder next to this script and re-run." -ForegroundColor Yellow
}

# 3. Copy FruitBowl VISE runtime files (required by VISE in plugins/ & scripts/)
$srcPlugin = Join-Path $scriptDir "plugins\ifruit-companion.asi"
$srcScript = Join-Path $scriptDir "scripts\fruitbowl.luau"
$srcIcons  = Join-Path $scriptDir "scripts\fruitbowl_icons"
$dstPlugin = Join-Path $pluginsDir "ifruit-companion.asi"
$dstScript = Join-Path $scriptsDir "fruitbowl.luau"

if (Test-Path $srcPlugin) {
    if ((Test-Path $dstPlugin) -and ((Get-FileHash $srcPlugin).Hash -eq (Get-FileHash $dstPlugin).Hash)) {
        Write-Host "[FruitBowl] plugins\ifruit-companion.asi is already up to date" -ForegroundColor Green
    } else {
        try {
            Copy-Item -Path $srcPlugin -Destination $dstPlugin -Force
            Write-Host "[FruitBowl] Installed plugins\ifruit-companion.asi" -ForegroundColor Green
        } catch {
            throw "Could not update '$dstPlugin' (file is in use). Close GTA VI / Vodka and re-run install-fruitbowl.ps1."
        }
    }
} elseif (Test-Path $dstPlugin) {
    Write-Host "[FruitBowl] Verified existing plugins\ifruit-companion.asi" -ForegroundColor Green
} else {
    throw "Missing required file: $srcPlugin"
}

if (Test-Path $srcScript) {
    Copy-Item -Path $srcScript -Destination $dstScript -Force
    Write-Host "[FruitBowl] Installed scripts\fruitbowl.luau" -ForegroundColor Green
} elseif (Test-Path $dstScript) {
    Write-Host "[FruitBowl] Verified existing scripts\fruitbowl.luau" -ForegroundColor Green
} else {
    throw "Missing required file: $srcScript"
}

if (Test-Path $srcIcons) {
    Remove-Item -Path (Join-Path $iconsDir "*") -Force -ErrorAction SilentlyContinue
    Copy-Item -Path (Join-Path $srcIcons "*.png") -Destination $iconsDir -Force
    $iconCount = (Get-ChildItem -Path $iconsDir -Filter "*.png").Count
    Write-Host "[FruitBowl] Installed $iconCount PNG icons into scripts\fruitbowl_icons\" -ForegroundColor Green
} elseif (Test-Path $iconsDir) {
    $iconCount = (Get-ChildItem -Path $iconsDir -Filter "*.png").Count
    Write-Host "[FruitBowl] Verified $iconCount existing PNG icons in scripts\fruitbowl_icons\" -ForegroundColor Green
} else {
    throw "Missing required directory: $srcIcons"
}

# 4. Install FruitBowl managed mod folder (<VodkaDir>\mods\FruitBowl\)
$managedFiles = @(
    "install-fruitbowl.ps1",
    "uninstall-fruitbowl.ps1",
    "patch-vodka-phone.ps1",
    "portwatch.json",
    "README.md"
)
foreach ($f in $managedFiles) {
    $srcPath = Join-Path $scriptDir $f
    $dstPath = Join-Path $modDir $f
    if ((Test-Path $srcPath) -and ($srcPath -ne $dstPath)) {
        Copy-Item -Path $srcPath -Destination $dstPath -Force
    }
}
$srcBridge = Join-Path $scriptDir "vodka-bridge\phone_companion.rs"
$dstBridge = Join-Path $modBridge "phone_companion.rs"
if ((Test-Path $srcBridge) -and ($srcBridge -ne $dstBridge)) {
    Copy-Item -Path $srcBridge -Destination $dstBridge -Force
}
Write-Host "[FruitBowl] Installed managed mod package in mods\FruitBowl\" -ForegroundColor Green
Write-Host "  (Run mods\FruitBowl\uninstall-fruitbowl.ps1 anytime to cleanly remove FruitBowl.)" -ForegroundColor DarkGray

# 5. Detect optional third-party mod integrations
Write-Host ""
Write-Host "[FruitBowl] Checking optional third-party mod integrations:" -ForegroundColor Cyan

$hasAchievements = (Test-Path (Join-Path $pluginsDir "Achievements.dll")) -or
                   (Test-Path (Join-Path $pluginsDir "Achievements.asi")) -or
                   (Test-Path (Join-Path $env:LOCALAPPDATA "larp\achievements\progress.txt"))
$hasModmee       = (Test-Path (Join-Path $pluginsDir "modmee.asi")) -or
                   (Test-Path (Join-Path $pluginsDir "modmee_core"))
$hasSpotifyRadio = (Test-Path (Join-Path $pluginsDir "vi_radio.asi")) -or
                   (Test-Path (Join-Path $pluginsDir "vi_radio.dll")) -or
                   (Test-Path (Join-Path $pluginsDir "gta6-custom-radio"))

if ($hasAchievements) {
    Write-Host "  [READY] Gaymo   <- SumoNoir Achievements detected" -ForegroundColor Green
} else {
    Write-Host "  [OPTIONAL] Gaymo   <- Install SumoNoir Achievements: https://github.com/Sumo1433/SumoNoir-Achievements" -ForegroundColor DarkGray
}

if ($hasModmee) {
    Write-Host "  [READY] Catfish <- Modmee Character Editor detected" -ForegroundColor Green
} else {
    Write-Host "  [OPTIONAL] Catfish <- Install Modmee Character Editor: https://github.com/Modmee/modmee-character-editor" -ForegroundColor DarkGray
}

if ($hasSpotifyRadio) {
    Write-Host "  [READY] Botfly  <- GTA-VI-Spotify-Radio / Custom Radio detected" -ForegroundColor Green
} else {
    Write-Host "  [OPTIONAL] Botfly  <- Install GTA-VI-Spotify-Radio: https://github.com/c4k3ss/GTA-VI-Spotify-Radio" -ForegroundColor DarkGray
}

# 6. Optional Vodka larp-gpu patcher for live flat-portrait Companion streaming
$patcherPath = Join-Path $modDir "patch-vodka-phone.ps1"
if (-not (Test-Path $patcherPath)) { $patcherPath = Join-Path $scriptDir "patch-vodka-phone.ps1" }
if (Test-Path $patcherPath) {
    $runPatch = $false
    if ($PatchVodka) {
        $runPatch = $true
    } elseif (-not $SkipPatch) {
        Write-Host ""
        $ans = Read-Host "[FruitBowl] Patch Vodka (larp-gpu) for live flat-portrait Smartphone Companion streaming? (Y/n)"
        if ([string]::IsNullOrWhiteSpace($ans) -or $ans -match "^[Yy]") {
            $runPatch = $true
        }
    }

    if ($runPatch) {
        if (Test-Path (Join-Path $VodkaSourceRoot "crates\larp-gpu\src")) {
            Write-Host "[FruitBowl] Running patch-vodka-phone.ps1 against '$VodkaSourceRoot'..." -ForegroundColor Cyan
            & $patcherPath -VodkaDir $VodkaSourceRoot
        } else {
            Write-Host "[FruitBowl] Vodka source tree not found at '$VodkaSourceRoot' — skipping automatic patch." -ForegroundColor Yellow
            Write-Host "  You can run it later with: .\mods\FruitBowl\patch-vodka-phone.ps1 -VodkaDir <path-to-vodka-source>" -ForegroundColor Yellow
        }
    }
}

Write-Host ""
Write-Host "[FruitBowl] Installation complete! Launch GTA VI via Americas Launcher / Vodka and open your in-game phone." -ForegroundColor Green
Write-Host ""
